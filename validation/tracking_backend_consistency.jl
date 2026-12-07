if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus

#=
Validate that a tracking line produces consistent coordinates on different
execution backends.

Run from the project root:

    julia --project=. validation/tracking_backend_consistency.jl

The script always runs CPU/CPU checks. It also runs CPU/GPU checks when CUDA is
visible to Julia, or when explicitly requested:

    OCTOPUS_RUN_GPU_CONTRACT=1 julia --project=. validation/tracking_backend_consistency.jl

Useful environment variables (the defaults in brackets; N and the seed are read
from Octopus, the point's `_CROSS_BACKEND_POINT_PARTICLES` and the element
contract's default `seed`):

    OCTOPUS_CONTRACT_N         [point] a count, or the NAME of a default reader of
                               the rounding classes (`point` = 10000, `gate`,
                               `contract`, `suite`), resolved in Octopus by
                               `_cross_backend_particles`
    OCTOPUS_CONTRACT_TURNS     [2]
    OCTOPUS_CONTRACT_ATOL      [1e-10]
    OCTOPUS_CONTRACT_RTOL      [1e-10]
    OCTOPUS_CONTRACT_SEED      [123456789]
    OCTOPUS_REQUIRE_GPU_CONTRACT=1

If `OCTOPUS_REQUIRE_GPU_CONTRACT=1`, a skipped CPU/GPU check is treated as an
error. Otherwise, lack of a visible CUDA device is reported as skipped.

The gate's CUDA arm runs this script with the GPU legs required, at a reduced
particle count it names by its reader, `gate`, which the script reads from
Octopus (`_CROSS_BACKEND_GATE_ARM_PARTICLES`; the owner's answer of 2026-12-07
to plan step 6's question 9b: no copy of the count here). The testset
"CUDA-requiring validation scripts run in the gate's CUDA arm" in the suite
reads the line below; validation/README.md:

GATE-CUDA-ARM: env OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate ; verdict "instances within their declared classes on CPU/CPU and CPU/GPU"

The CPU/CPU check runs the same CPU backend twice in the same Julia process.
For elementwise fused tracking it is expected to be bitwise identical, even with
multiple Julia threads, because particles are independent and the Octopus
counter RNG is keyed by particle index rather than thread scheduling order.

The multi-turn line carries each cavity kind twice: bare, and with
turn-by-turn modulation rules (a white rule and a turn table), so the
`TurnModulated` wrap, its device conversion and the per-turn host update are on
the path of both arms; a wrap tripwire after the coverage tripwire fails the run
if a kind that admits a rule compiles to no wrapper (2026-10-16 neighbour audit,
S2-1).

PER KIND, AGAINST THE DECLARED CROSS-BACKEND ROUNDING CLASS (fix I of the
2026-10-16 crab-noise neighbour audit, 2026-10-17). After the composed-line
contracts, the script tracks every instance of the lines, and every row of the
regime table `_cross_backend_regime_instances()` (src/contracts/Contracts.jl),
ALONE on the CPU twice (bitwise, the determinism check) and on the CPU against
CUDA, for exactly the number of turns its class states (the measurement point,
plan step 6; `OCTOPUS_CONTRACT_TURNS` sets the composed-line contracts and, where
it differs, a DIAGNOSTIC arm that is printed and never the verdict), the CUDA leg
through `ElementTrackingBackendConsistencyContract`, which judges the class at
its point, and checks the result against the kind's declaration, `_cross_backend_rounding(op)` returning a
`CrossBackendRounding` (src/track/Track.jl, where the rule is stated; the
declarations sit beside the runtime structs in src/elements/). The rule: both
backends round the IEEE operations alike -- add, multiply, divide, square root,
fma -- but the device fuses `a * b + c` into one FMA where the host rounds twice
(and which multiply it fuses is the compiler's choice: the straight drift's
`x + px/ps0 L` is bitwise at L = 0.5 only because scaling by a power of two is
exact), and its libm differs from the host's by one to three ulp on a few
percent of transcendental arguments (`sin`, `cos`, `exp`, `log`, `atan`). So a
coordinate the class declares bitwise -- never written, or written through
single IEEE operations or arithmetic exact under any fusion -- must agree to the
bit, and a coordinate of the ulp class must agree within the class's bound in
ulps of the coordinate's scale over the beam (`_cross_backend_violations`). The
composed-line contracts above keep their one tolerance, because a line mixes
every kind; the per-kind table is where the declaration meets the measurement,
and a violation fails the run by name. Measured 2026-10-17 (N = 10000, 2
turns, RTX 4500 Ada): every instance within its class; since plan step 6 each
instance is measured at its class's turns; the figures are printed.

THE POINT AND THE ONE RULE (plan step 6, unit FX1; the review's leads R1-1,
R1-2, R1-8, R1-11). The class is read by `_tracked_rounding_class`, the class
of the line the task tracks (compiled and survey-bound), and judged by
`_cross_backend_judgement`, the rule the suite and the contract call: at or
below the class's point -- no more turns than the class states, and a beam
that is the point's at a count the classes were measured at (the first N
particles of `_contract_default_initial_rep` for N in
`_cross_backend_measured_particles()`, which this script's default N, the
point's 10000, and the gate's 2000 are) -- the class is judged, so the
composed-line contracts at `OCTOPUS_CONTRACT_TURNS` = 2 judge their line's
class too; at any other N nothing is passed: the verdict line is withheld and
the run prints NOT JUDGED. A contract's `status` is its `atol`/`rtol` verdict,
which a NOT JUDGED class leaves standing, so every CPU/GPU arm that tracks at
its class's point requires the class JUDGED (`metrics[:rounding_class_judged]`;
plan step 6, the review's lead S1-1) and an arm outside it says it checked the
stated tolerance only. A regime row built beyond a guard's last measured range
(its class `measured = false`; only the table's outside edge rows may be,
`_cross_backend_may_be_unmeasured`) is reported NOT JUDGED, outside the
measured regime, and never counted as within its class; any other instance
there fails the run.
=#

function _bool_env(name, default)
    value = lowercase(get(ENV, name, default ? "1" : "0"))
    return value in ("1", "true", "yes", "on")
end

function _cuda_visible()
    try
        isdefined(Octopus, :_HAS_CUDA) && getfield(Octopus, :_HAS_CUDA) || return false
        cuda = getfield(Octopus, :CUDA)
        return Base.invokelatest(getproperty(cuda, :functional), false)
    catch
        return false
    end
end

function _print_result(label, result)
    println(label)
    println("  status = ", result.status)
    println("  message = ", result.message)
    for key in sort!(collect(keys(result.metrics)); by=string)
        println("  ", key, " = ", result.metrics[key])
    end
    println()
end

N = Octopus._cross_backend_particles(get(ENV, "OCTOPUS_CONTRACT_N", "point"))
turns = parse(Int, get(ENV, "OCTOPUS_CONTRACT_TURNS", "2"))
atol = parse(Float64, get(ENV, "OCTOPUS_CONTRACT_ATOL", "1e-10"))
rtol = parse(Float64, get(ENV, "OCTOPUS_CONTRACT_RTOL", "1e-10"))
seed = parse(UInt64, get(ENV, "OCTOPUS_CONTRACT_SEED", string(Octopus._cross_backend_point_rng().seed)))
# The method every arm draws with: the point's (the element contract's default), read from Octopus.
rng_method = Octopus._cross_backend_point_rng().method
# Whether this run draws at the measurement point's RNG state (plan step 7: the seed is part of the
# point; a run at another seed judges nothing and says so).
rng_at_point = (seed=seed, method=rng_method) == Octopus._cross_backend_point_rng()
run_gpu = get(ENV, "OCTOPUS_RUN_GPU_CONTRACT", "auto")
require_gpu = Octopus._require_gpu_contract()   # U25-10: one parser, in Octopus

table_turns = max(turns, 16)

# The CPU/GPU line arms and the rounding class (plan step 6, the review's lead
# S1-1): a contract's `status` is its `atol`/`rtol` verdict, which a NOT JUDGED
# class leaves standing, so an arm that tracks at its line's class point (this
# run's N a measured count, no more turns than the class's) requires the class
# JUDGED, and an arm outside the point checks the stated tolerance only and
# says so. `judged` is the contract's `metrics[:rounding_class_judged]`.
function _line_arm_class(label, judged::Bool, line, nturns)
    class = Octopus._tracked_rounding_class(line)
    at_point = nturns <= class.turns && rng_at_point &&
               Octopus._within_cross_backend_point_beam(Octopus._contract_default_initial_rep(N, Float64))
    at_point && !judged && error("$(label): tracked at its rounding class's point ($(N) particles, $(nturns) " *
                                 "turn(s), the class measured at $(class.turns)) but the class was NOT JUDGED " *
                                 "(the regime: $(class.regime)); the status is the tolerance verdict alone")
    println("  ", label, judged ? ": the rounding class JUDGED (within it at its point)" :
                                  ": the stated tolerance only; the rounding class NOT JUDGED (this run lies outside its point)")
    return nothing
end
line = (
    Linear6DSpec{Float64}(;
        beta1=(0.8, 0.072, 90.0),
        beta2=(0.82, 0.075, 91.0),
        alpha1=(0.0, 0.0, 0.0),
        alpha2=(0.01, -0.02, 0.0),
        dmu=(0.08, 0.12, 0.02),
    ),
    # Same registered kind, distinct indexed runtime: a kind-only census
    # cannot prove that this variant reaches the CPU/CUDA consumer.
    Linear6DSpec{Float64}(;
        beta1=(0.82, 0.075, 91.0), beta2=(0.8, 0.072, 90.0),
        alpha1=(0.01, -0.02, 0.0), alpha2=(0.0, 0.0, 0.0),
        dmu=(0.08, 0.12, 0.02), particle_tunes=(nux=0.0127, nuz=-0.0031),
    ),
    CrabDispersionSpec{Float64}(zeta1=0.02, zeta2=-0.01, zeta3=0.004, zeta4=0.002),
    MomentumDispersionSpec{Float64}(eta1=0.03, eta2=-0.006, eta3=0.002, eta4=0.01),
    XYCouplingSpec{Float64}(r1=0.01, r2=-0.003, r3=0.002, r4=0.004),
    LorentzBoostSpec(0.01),
    ThinCrabCavitySpec{2}(197.0e6;
        strengthX=(1.0e-5, -2.0e-6),
        strengthY=(3.0e-6, 0.0),
        phase=(0.0, 0.2),
    ),
    RevLorentzBoostSpec(0.01),
    ChromaticityKickSpec{Float64}(;
        xi=(1.2, -0.8),
        beta=(0.82, 0.075),
        alpha=(0.01, -0.02),
        zeta=(0.002, -0.001, 0.0, 0.0),
        eta=(0.001, 0.0, -0.001, 0.0),
        R=(0.001, -0.0005, 0.0003, 0.0007),
    ),
    # The one-slice strong beam: until the API cleanup (owner decision 6 and the
    # ruling of 2026-12-05) the bare thin kind, built through its internal
    # builder; the kind is now only the Gaussian element's stored kernel and a
    # standalone one in a line is refused by name, so the one-slice case is the
    # Gaussian with ns = 1, bit for bit the one-slice kernel (its CPU route and
    # its wrapped CUDA route below are the kernel's, measured here).
    GaussianStrongBeamSpec{Float64}(;
        kbb=1.0e-8,
        klum=1.0,
        beta=(0.82, 0.075),
        alpha=(0.01, -0.02),
        sigma=(110.0e-6, 12.0e-6),
        center=(2.0e-6, -1.0e-6, 0.0),
        angle=(0.0, 0.0, 0.0),
        ns=1,
    ),
    GaussianStrongBeamSpec{Float64}(;
        kbb=8.0e-9,
        klum=1.0,
        beta=(0.82, 0.075),
        alpha=(0.01, -0.02),
        sigma=(115.0e-6, 13.0e-6),
        center=(-1.0e-6, 1.5e-6, 0.0),
        angle=(0.0, 0.0, 0.0),
        ns=3,
        sigz=7.0e-3,
        slice_method=:equal_area,
    ),
    # The misaligned thin strong beam (fix M, 2026-10-18): a strong beam behind
    # a `MisalignedElement` reached the fused CUDA launch as a kernel argument
    # and failed it (`KernelError: passing non-bitstype argument`); it is now
    # lifted out through the wrapper and tracked by the wrapped-strong-beam
    # kernel (`_track_cuda_wrapped_strong_beam!`, src/track/strong_beam_track.jl),
    # which this instance exercises in the line and alone (the per-kind arm
    # below, tagged "(misaligned)"). The one-slice instance above, translated.
    GaussianStrongBeamSpec{Float64}(;
        kbb=1.0e-8,
        klum=1.0,
        beta=(0.82, 0.075),
        alpha=(0.01, -0.02),
        sigma=(110.0e-6, 12.0e-6),
        center=(2.0e-6, -1.0e-6, 0.0),
        angle=(0.0, 0.0, 0.0),
        ns=1,
        x_offset=1.0e-4,
    ),
    LumpedRadSpec{Float64}(;
        damping_turns=(4000.0, 4000.0, 2000.0),
        beta=(0.8, 0.072, 90.0),
        alpha=(0.0, 0.0, 0.0),
        emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0),
        rng_id=101,
    ),
    # Every kind that declares ElementTrackingBackendConsistencyContract in
    # its metadata tracks here. The line used to carry 11 hand-picked kinds
    # while 18 declaring kinds — the whole thick-magnet family and every thin
    # element — were covered by neither this script nor the suite's
    # composed-cell testset; the tripwire after the contract definitions
    # fails the run when a newly declaring kind is not added (2026-08-05
    # audit, U21-5). Strengths are mild and the aperture generous: this is a
    # parity check, and a lost or wildly nonlinear particle tests less of the
    # map, not more.
    DriftSpec(L=0.35, h=0.02),
    QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                   x_offset=1.0e-4),
    SextupoleSpec(L=0.25, k2=6.0, nst=2, tilt=0.01),
    OctupoleSpec(L=0.15, k3=80.0, nst=2),
    MultipoleSpec(L=0.3, k1=0.5, k2=4.0, nst=2, y_offset=1.0e-4),
    SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02, e2=0.015, fringe=:all,
              nst=2, ref_tilt=0.05),
    SolenoidSpec(L=0.8, ks=0.3, kn=(0.0, 0.2), nst=2),
    # Derived pair, not hand-picked: the U14-4 reference-pair invariant rejected
    # (0.99, 100.0) from 2026-08-07 -- this script was un-runnable for three
    # days because the invariant's blast radius was not re-walked over the
    # validations that construct cavities. Since the API cleanup (owner
    # decisions 4 and 6, 2026-12-05) the cavity takes gamma0 alone and derives
    # beta0 at compile, bit for bit the reference_beta this call typed.
    ThinRFCavitySpec(197.0e6; strength=1.0e-4,
                     gamma0=reference_gamma(51.1e6, 0.511e6)),
    # The two cavities WITH turn-modulation rules (2026-10-16 neighbour audit,
    # S2-1). The bare cavities above cover the kernels; these cover what a
    # rule adds -- the `TurnModulated` wrap, its device conversion
    # (`adapt_structure` drops to the realised element at the launch) and the
    # per-turn `update_line` on the host -- which the Verification Matrix names
    # this script for and which no case here exercised. A white rule on a
    # fixed stream id (realised on the host, identically for both backends,
    # from the seed in force, the id, the turn and the slot) beside a table of
    # `table_turns` entries (the task refuses a shorter window, by name: the
    # line contracts run `turns` and the per-kind arm each instance's class
    # turns, 3 for both cavities since plan step 6, so the table covers the
    # larger, 16 at least), so a
    # stream rule and a table rule each ride both cavity kinds; mild
    # strengths, as for every element here. The wrap tripwire after the
    # coverage tripwire fails the run if a cavity kind compiles to no wrapper.
    ThinCrabCavitySpec{2}(197.0e6;
        strengthX=(1.0e-5, -2.0e-6),
        strengthY=(3.0e-6, 0.0),
        phase=(0.0, 0.2),
        phase_noise=(WhiteNoise(2.0e-3; rng_id=7001), nothing),
        strength_noise=(nothing, TurnTable([0.05 * sin(2pi * k / 7) for k in 1:table_turns];
                                           name="contract_crab_amp")),
    ),
    ThinRFCavitySpec(197.0e6; strength=1.0e-4,
                     gamma0=reference_gamma(51.1e6, 0.511e6),
                     phase_noise=TurnTable([0.02 * cos(2pi * k / 5) for k in 1:table_turns];
                                           name="contract_rf_phase"),
                     strength_noise=WhiteNoise(5.0e-3; rng_id=7002)),
    # The accelerating cavity is NOT here: it is single-pass by contract and
    # rides its own one-turn line below.
    PatchSpec(dx=1.0e-5, dz=2.0e-5, angle_x=1.0e-4, angle_s=0.01),
    MarkerSpec(),
    ThinMultipoleSpec(knl=(0.0, 0.05, 1.2)),
    ThinDipoleSpec(k0l=1.0e-3),
    ThinQuadrupoleSpec(k1l=0.05),
    ThinSextupoleSpec(k2l=1.2),
    HKickerSpec(hkick=1.0e-4),
    VKickerSpec(vkick=1.0e-4),
    KickerSpec(hkick=1.0e-4, vkick=-5.0e-5),
    # Distributed field maps: finite length and active fields make their
    # integration stages and the coupled crab longitudinal kick observable.
    CorrectorSpec(L=0.23, hkick=1.0e-4, vkick=-5.0e-5, nst=2),
    # The PTC cavities declare the line's ONE reference, the thin cavities'
    # gamma0 above: since plan step 6 (unit QE, owner answer 7) a PTC
    # cavity's gamma0 is a link of the line's reference chain, and the 22.4
    # these carried until then beside the thin ring cavities' 100 was refused
    # by name at the first `validate` (the review's leads R1-7 and R2-3).
    RFCavitySpec(L=0.31, frequency=197.0e6, strength=1.0e-4,
                 gamma0=reference_gamma(51.1e6, 0.511e6), phase=0.17, nst=2),
    CrabCavitySpec(L=0.29, frequency=197.0e6, strengthX=1.0e-5,
                   strengthY=-3.0e-6, gamma0=reference_gamma(51.1e6, 0.511e6), phase=-0.13, nst=2),
    ApertureSpec(shape=:ellipse, x_limit=1.0, y_limit=1.0),
)

# `execute!` refuses a window that re-traverses an accelerating cavity (the
# second pass would track against a stale reference energy; single-pass
# refusal, 2026-08-14), and this script's default window is two turns. The
# cavity joined the multi-turn line the same day, so the script's default run
# threw at the first `validate` from then until 2026-09-04, when the
# multi-process step-1 neighbour audit ran it as that change's targeted check
# (docs/history/weak_strong_allocation_2026_09_04.md). Same shape as the
# aperture arm below: the cavity tracks on its own one-turn line, and the
# coverage tripwire counts both lines.
single_pass_line = (
    ThinAcceleratingCavitySpec(1.3e9; strength=2.0e-2, phase=0.1,
                               gamma0=reference_gamma(51.1e6, 0.511e6)),
)

# Task-managed reset has to lead its own trial line. Leaving it in the
# composed lattice's interior is invalid; testing it alone without changing
# coordinates would only exercise an identity. The kick supplies a visible
# difference between an evolving trajectory and repeated fixed-input trials.
reset_line = (PhaseSpaceResetSpec(), HKickerSpec(hkick=2.0e-5))
reset_turns = max(turns, 2)
let task_only = Set(Octopus.kind(T) for T in Octopus.registered_element_specs()
                    if Octopus._requires_tracking_task(T)),
    witnessed = Set([Octopus.kind(first(reset_line))])
    task_only == witnessed || error(
        "task-managed element kinds and executable capture/restore witnesses differ: " *
        "declared=$(task_only), witnessed=$(witnessed)")
end

# Declaration↔coverage tripwire (2026-08-05 audit, U21-5), the same rule
# SymplecticityContract applies to its case list: a kind that declares the
# contract and is missing from these lines is a silent coverage gap.
let covered = Set(Octopus.kind(spec) for spec in (line..., single_pass_line..., reset_line...))
    # A stored kernel (`ElementMeta.stored_kernel_of`; `:thin_strong_beam` since
    # the API cleanup) is no line element: it is covered through its owner's
    # instances, derived from the declaration, never listed.
    for T in Octopus.registered_element_specs()
        meta = Octopus._element_meta_or_nothing(T)
        meta !== nothing && meta.stored_kernel_of in covered && push!(covered, meta.kind)
    end
    declaring = Symbol[]
    for T in Octopus.registered_element_specs()
        meta = Octopus._element_meta_or_nothing(T)
        meta === nothing && continue
        any(C -> C === ElementTrackingBackendConsistencyContract, meta.contracts) &&
            push!(declaring, meta.kind)
    end
    uncovered = sort!(setdiff(declaring, covered))
    isempty(uncovered) || error(
        "kinds declare ElementTrackingBackendConsistencyContract but are " *
        "missing from these lines: " * join(uncovered, ", "))
end

# Rule↔wrap tripwire (2026-10-16 neighbour audit, S2-1): every kind whose
# parameters admit a turn-modulation rule (a `phase_noise` parameter, derived
# from the schemas, never listed) must reach the line through a `TurnModulated`
# wrap at least once, or the wrap, its device conversion and the per-turn
# update are covered by name only -- the gap this script had until the
# modulated cases above joined it.
let wrapped = Set(Octopus.kind(spec) for spec in line
                  if compile_runtime(spec) isa Octopus.TurnModulated),
    modulatable = Symbol[meta.kind for T in Octopus.registered_element_specs()
                         for meta in (Octopus._element_meta_or_nothing(T),)
                         if meta !== nothing && haskey(Octopus.parameter_schema(T), :phase_noise)]
    isempty(modulatable) && error("no element kind declares a phase_noise parameter; the wrap tripwire has nothing to check")
    unwrapped = sort!(setdiff(modulatable, wrapped))
    isempty(unwrapped) || error(
        "the backend-consistency line carries no modulated instance of " *
        join(unwrapped, ", ") * ": the TurnModulated wrap, its device conversion and the " *
        "per-turn update_line would be covered by name only")
end

cpu_cpu = ElementTrackingBackendConsistencyContract(;
    line=line,
    n_particles=N,
    turns=turns,
    backend_a=CPUThreadsBackend,
    backend_b=CPUThreadsBackend,
    seed=seed,
    rng_method=rng_method,
    atol=atol,
    rtol=rtol,
)
cpu_cpu_result = validate(cpu_cpu)
_print_result("CPU/CPU tracking backend consistency", cpu_cpu_result)
cpu_cpu_result.passed || error("CPU/CPU tracking backend consistency failed")

should_run_gpu = run_gpu == "auto" ? _cuda_visible() : _bool_env("OCTOPUS_RUN_GPU_CONTRACT", false)
if should_run_gpu || require_gpu
    cpu_gpu = ElementTrackingBackendConsistencyContract(;
        line=line,
        n_particles=N,
        turns=turns,
        backend_a=CPUThreadsBackend,
        backend_b=CUDABackend,
        seed=seed,
        rng_method=rng_method,
        atol=atol,
        rtol=rtol,
    )
    cpu_gpu_result = validate(cpu_gpu)
    _print_result("CPU/GPU tracking backend consistency", cpu_gpu_result)
    if cpu_gpu_result.status == :skipped && require_gpu
        error("CPU/GPU tracking backend consistency was required but skipped")
    end
    cpu_gpu_result.status == :failed && error("CPU/GPU tracking backend consistency failed")
    cpu_gpu_result.status == :skipped ||
        _line_arm_class("CPU/GPU tracking backend consistency", cpu_gpu_result.metrics[:rounding_class_judged], line, turns)
else
    println("CPU/GPU tracking backend consistency")
    println("  status = skipped")
    println("  message = CUDA check not requested and CUDA is not visible to Julia.")
end

# --- the accelerating cavity, single-pass by contract -------------------------
single_pass_backends = Tuple{DataType,String}[(CPUThreadsBackend, "CPU/CPU")]
(should_run_gpu || require_gpu) && push!(single_pass_backends, (CUDABackend, "CPU/GPU"))
for (backend_b, label) in single_pass_backends
    result = validate(ElementTrackingBackendConsistencyContract(;
        line=single_pass_line, n_particles=N, turns=1,
        backend_a=CPUThreadsBackend, backend_b=backend_b,
        seed=seed, rng_method=rng_method, atol=atol, rtol=rtol))
    _print_result("$(label) accelerating-cavity single-pass consistency", result)
    if result.status == :skipped
        require_gpu && error("$(label) accelerating-cavity single-pass consistency was required but skipped")
        continue
    end
    result.status == :failed && error("$(label) accelerating-cavity single-pass consistency failed")
    backend_b === CUDABackend &&
        _line_arm_class("$(label) accelerating-cavity single-pass consistency", result.metrics[:rounding_class_judged], single_pass_line, 1)
    # Not allowed to go vacuous: the arm exists to compare a map.
    result.metrics[:compared_coordinates] > 0 ||
        error("accelerating-cavity single-pass consistency compared nothing")
end

# --- reset, with a reference that does not call the reset implementation ------
for (backend_b, label) in single_pass_backends
    result = validate(ElementTrackingBackendConsistencyContract(;
        line=reset_line, n_particles=N, turns=reset_turns,
        backend_a=CPUThreadsBackend, backend_b=backend_b,
        seed=seed, rng_method=rng_method, atol=atol, rtol=rtol))
    _print_result("$(label) phase-space reset consistency", result)
    if result.status == :skipped
        require_gpu && error("$(label) phase-space reset consistency was required but skipped")
        continue
    end
    result.passed || error("$(label) phase-space reset consistency failed")
    backend_b === CUDABackend &&
        _line_arm_class("$(label) phase-space reset consistency", result.metrics[:rounding_class_judged], reset_line, reset_turns)
    base = Octopus._contract_default_initial_rep(N, Float64)
    trial_rep = Octopus._contract_rep_for_backend(base, backend_b)
    reference = Octopus._contract_rep_for_backend(base, backend_b)
    policy = Octopus._contract_policy(backend_b)
    execute!(TrackingTask(reset_line; policy=policy), trial_rep; turns=reset_turns)
    execute!(TrackingTask(Base.tail(reset_line); policy=policy), reference; turns=1)
    all(isequal(Array(a), Array(b)) for (a, b) in
        zip(coordinate_arrays(trial_rep), coordinate_arrays(reference))) || error(
        "phase-space reset did not reproduce the independently copied one-turn reference")
    !isequal(Array(reference.px), Array(base.px)) || error(
        "phase-space reset witness has no kick: a no-op reset could pass")
end

# --- the aperture, actually exercised -----------------------------------------
#
# `:aperture` is in the line above, and until now that was ALL it was: the
# committed limits are 1 m against a beam of ~1e-4 m, so no particle could ever
# reach the ellipse and the element was the identity map on both backends. The
# one behaviour an aperture has -- killing a particle -- was never executed
# (2026-08-05_b audit, U25-4).
#
# It could not be fixed in place, for two reasons, and both are now dealt with:
#
#   1. `_aperture_kill` writes NaN into all six coordinates, and the contract
#      comparator turned a single NaN into a NaN metric and a failed run even
#      when both backends killed exactly the same particles. The comparator now
#      counts identical losses as the agreement they are, and fails only when
#      the two backends DISAGREE about who died.
#   2. Tightening the in-line aperture is not stable. Every element upstream
#      shapes the beam by the time it reaches the aperture -- measured, a 1 mm
#      ellipse kills all 10000 particles there -- and the coverage tripwire
#      obliges future authors to ADD elements to that line, which moves the
#      distribution again. Any hand-tuned limit would drift to 0% or 100%.
#
# So the aperture gets its own arm, on the initial distribution, where the beam
# is known and fixed by `_contract_default_initial_rep`: |x| <= 1e-4,
# |y| <= 8e-5. The limits below cut well inside that, so the kill fraction is a
# property of two constants rather than of the whole line.
aperture_line = (ApertureSpec(shape=:ellipse, x_limit=7.0e-5, y_limit=5.6e-5),)
aperture_backends = Tuple{DataType,String}[(CPUThreadsBackend, "CPU/CPU")]
(should_run_gpu || require_gpu) && push!(aperture_backends, (CUDABackend, "CPU/GPU"))
for (backend_b, label) in aperture_backends
    result = validate(ElementTrackingBackendConsistencyContract(;
        line=aperture_line, n_particles=N, turns=1,
        backend_a=CPUThreadsBackend, backend_b=backend_b,
        seed=seed, rng_method=rng_method, atol=atol, rtol=rtol))
    _print_result("$(label) aperture loss consistency", result)
    if result.status == :skipped
        require_gpu && error("$(label) aperture loss consistency was required but skipped")
        continue
    end
    result.status == :failed && error("$(label) aperture loss consistency failed")
    backend_b === CUDABackend &&
        _line_arm_class("$(label) aperture loss consistency", result.metrics[:rounding_class_judged], aperture_line, 1)
    # The check must not be allowed to go quietly vacuous. If a future change to
    # the initial distribution or the limits stops the aperture killing anything,
    # this arm silently reverts to covering :aperture by name -- which is the
    # exact defect it was added to close. Survivors are equally required: with
    # every particle dead there is no map left to compare.
    lost = result.metrics[:lost_both_backends]
    compared = result.metrics[:compared_coordinates]
    lost > 0 || error("aperture loss consistency killed no particle: the aperture " *
                      "is being covered by name only again (limits vs distribution)")
    compared > 0 || error("aperture loss consistency killed every particle: nothing " *
                          "was compared, so the arm proves nothing")
    result.metrics[:lost_one_backend] == 0 ||
        error("backends disagree about which particles the aperture killed: " *
              "$(result.metrics[:lost_one_backend]) coordinate(s)")
    println("  killed ", lost, " of ", lost + compared,
            " coordinate slots, compared ", compared)
end

# --- per kind, against the declared cross-backend rounding class -------------
#
# Every instance of the lines above, and every row of the regime table
# `_cross_backend_regime_instances()` (src/contracts/Contracts.jl, the table
# the suite's class testset and the element contract read), tracked ALONE (so
# one kind's class meets its own measurement, not the line's mixture), on the
# CPU twice and on the CPU against CUDA, at EVERY turn count up to its class's
# `turns` (`_cross_backend_measured_turns`: the point the declaration states,
# plan step 6, owner decision 2026-10-24, option 1a; every count below it,
# because the ulps of a coordinate's scale are not monotone in the turns and a
# reader below the point is judged). The CPU/CPU pair, at the class's turns,
# must be bitwise in every coordinate: the fused elementwise path has no shared
# reduction and the counter RNG is keyed by particle index. The CPU/CUDA pair
# runs through `ElementTrackingBackendConsistencyContract` at each turn count,
# which judges the declared class (`_cross_backend_judgement`; the header
# states the rule): a bitwise coordinate to the bit, a ulp-class coordinate
# within the declared bound in ulps of its scale over the beam. A runtime row
# (a surveyed or bare cavity, which a task cannot be handed) and the
# phase-space reset (mutate and restore) are measured by the same checker
# outside the contract. `OCTOPUS_CONTRACT_TURNS` sets the composed-line
# contracts above; where it exceeds a class's turns the instance is ALSO
# measured at it, printed as a diagnostic and never the verdict. A violation
# fails the run by name.
#
# EACH PRECISION of the measurement point (`_CROSS_BACKEND_POINT_PRECISIONS`,
# Float64 and Float32; the owner's answer of 2026-12-07 to plan step 6's
# question 9): the same instances built in Float32 (`_cross_backend_in_precision`,
# the regime table in Float32) tracked from the point's beam in Float32 and
# judged against each class's own Float32 bound (`ulp_bound_float32`), by the
# same rule; a declaration with no Float32 bound is NOT JUDGED there, which
# fails the run for any instance that is no outside edge row, as in Float64.
println("\nPer-kind cross-backend rounding classes (CrossBackendRounding, src/track/Track.jl), at each class's turns")
println("  per coordinate: measured B (bitwise) or ulps of the coordinate's scale / declared u (ulp), b (bitwise), - (untouched)")
per_kind_point = true
per_kind_counts = Dict{DataType,Tuple{Int,Int}}()
gpu_arm = should_run_gpu || require_gpu
gpu_arm && !_cuda_visible() && require_gpu &&
    error("per-kind cross-backend rounding classes were required on CUDA but no device is visible")
for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS
    println("  -- in ", T)
    violations = String[]
    diagnostics = String[]
    cases = Tuple{String,Any}[]
    in_T(spec) = Octopus._cross_backend_in_precision(spec, T)
    for spec in line
        runtime = compile_runtime(spec)
        tag = runtime isa Octopus.ParticleLinear6D ? " (particle tunes)" :
              runtime isa Octopus.TurnModulated ? " (modulated)" :
              runtime isa Octopus.MisalignedElement ? " (misaligned)" : ""
        # a modulated cavity's Float64 turn table is refused on a Float32 cavity (by name): the
        # Float32 arm reaches the wrap through the regime table's modulated rows, built in Float32
        T !== Float64 && runtime isa Octopus.TurnModulated && continue
        push!(cases, (string(Octopus.kind(spec)) * tag, in_T(spec)))
    end
    for spec in single_pass_line
        push!(cases, (string(Octopus.kind(spec)) * " (single pass)", in_T(spec)))
    end
    push!(cases, ("phase_space_reset (mutate/restore)", in_T(first(reset_line))))
    push!(cases, ("aperture (killing)", in_T(aperture_line[1])))
    may_be_unmeasured = Set{String}()
    for row in Octopus._cross_backend_regime_instances(T)
        push!(cases, ("regime: " * row.label, row.element))
        Octopus._cross_backend_may_be_unmeasured(row) && push!(may_be_unmeasured, "regime: " * row.label)
    end
    old_seed = global_rng_seed()
    old_method = global_rng_method()
    base = Octopus._contract_default_initial_rep(N, T)
    point_beam = Octopus._within_cross_backend_point_beam(base) && rng_at_point
    global per_kind_point = per_kind_point && point_beam
    not_judged = String[]
    try
        for (label, element) in cases
            # THE reader of the class (`_tracked_rounding_class`): the class of the line the task
            # tracks, compiled and survey-bound, as the suite and the contract read it.
            class = Octopus._tracked_rounding_class(element)
            run_on(backend, nturns) = begin
                rep = Octopus._contract_rep_for_backend(base, backend)
                set_global_rng!(seed=seed, method=rng_method)
                Octopus._cross_backend_track!(rep, element, Octopus._contract_policy(backend), nturns)
                backend === CUDABackend && Octopus.CUDA.synchronize()
                rep
            end
            cpu_a = run_on(CPUThreadsBackend, class.turns)
            cpu_b = run_on(CPUThreadsBackend, class.turns)
            cpu_cpu = Octopus._cross_backend_agreement(cpu_a, cpu_b)
            for k in Octopus._COORDINATE_NAMES
                getfield(cpu_cpu, k).bitwise || push!(violations,
                    "$(label) [$(T)]: CPU/CPU $(k) not bitwise (max |a - b| = $(getfield(cpu_cpu, k).max_abs))")
            end
            if gpu_arm && _cuda_visible()
                through_contract = !(element isa Octopus.AbstractTrackOp) && !(element isa ElementSpec{:phase_space_reset})
                # Every turn count up to the class's (`_cross_backend_measured_turns`): the ulps of a
                # coordinate's scale are not monotone in the turns, and the class is judged at each.
                judged = true
                note = ""
                summaries = String[]
                for t in Octopus._cross_backend_measured_turns(element, class)
                    if through_contract
                        result = validate(ElementTrackingBackendConsistencyContract(;
                            line=(element,), initial_rep=base, n_particles=N, turns=t,
                            backend_a=CPUThreadsBackend, backend_b=CUDABackend,
                            seed=seed, rng_method=rng_method, atol=atol, rtol=rtol))
                        t_judged = result.metrics[:rounding_class_judged] === true
                        t_note = result.metrics[:rounding_class_note]
                        push!(summaries, "t=$(t) " * result.metrics[:rounding_class_summary])
                        append!(violations, get(result.metrics, :rounding_class_violations, String[]))
                        # The stated atol/rtol is a Float64 tolerance (1e-10 is below a Float32 ulp of
                        # most coordinates): in Float32 the class is the verdict -- its violations above,
                        # and an instance at its point but not judged below -- never the tolerance.
                        T === Float64 && !result.passed && push!(violations, "$(label) [$(T)] at $(t) turn(s): " * result.message)
                    else
                        gpu = run_on(CUDABackend, t)
                        agreement = Octopus._cross_backend_agreement(run_on(CPUThreadsBackend, t), gpu)
                        j = Octopus._cross_backend_judgement(class, agreement; turns=t, beam=base,
                                                             rng=(seed=seed, method=rng_method), label="$(label) at $(t) turn(s)")
                        t_judged, t_note = j.judged, j.note
                        push!(summaries, "t=$(t) " * Octopus._cross_backend_summary(class, agreement))
                        t_judged && append!(violations, j.violations)
                    end
                    judged &= t_judged
                    t_judged || (note = t_note)
                end
                println("  ", rpad(label, 52), last(summaries), judged ? "" : "  NOT JUDGED")
                foreach(x -> println("  ", rpad("", 52), x), summaries[1:end-1])
                # A class the run cannot judge is said, never passed: an instance beyond its
                # declaration's last measured range (allowed only of the regime table's rows built
                # beyond a guard's edge, `_cross_backend_may_be_unmeasured`), or a beam outside the
                # measurement point.
                if !judged
                    push!(not_judged, "$(label) [$(T)]: " * note)
                    class.measured && point_beam && push!(violations,
                        "$(label) [$(T)]: measured at its point but not judged: " * note)
                    !class.measured && !(label in may_be_unmeasured) && push!(violations,
                        "$(label) [$(T)]: an instance that is no outside edge row lies outside every measured regime: " * note)
                end
                if turns > class.turns && !(element isa ElementSpec{:phase_space_reset})
                    diag = try
                        Octopus._cross_backend_agreement(run_on(CPUThreadsBackend, turns), run_on(CUDABackend, turns))
                    catch err
                        err isa ArgumentError || rethrow()
                        # a single-pass kind refuses a multi-turn window: said, not skipped silently
                        push!(diagnostics, "$(label) [$(T)] at $(turns) turns: not run, " * first(sprint(showerror, err), 160))
                        nothing
                    end
                    diag === nothing && continue
                    j = Octopus._cross_backend_judgement(class, diag; turns=turns, beam=base,
                                                         rng=(seed=seed, method=rng_method), label=label * " at $(turns) turns")
                    if j.judged
                        append!(violations, j.violations)
                    elseif !isempty(j.violations)
                        push!(diagnostics, "$(label) [$(T)] at $(turns) turns (DIAGNOSTIC, not the verdict): " *
                                           Octopus._cross_backend_summary(class, diag))
                    end
                end
            else
                println("  ", rpad(label, 52), "CPU/CPU bitwise at turns=", class.turns, "; CPU/GPU not run (declared ",
                        join((string(getfield(class, k))[1] for k in Octopus._COORDINATE_NAMES)), ")")
            end
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
    if !isempty(not_judged)
        println("  NOT JUDGED in $(T) (outside a class's measured regime or point; never a pass of the class):")
        foreach(d -> println("    ", d), not_judged)
    end
    if !isempty(diagnostics)
        println("  DIAGNOSTIC in $(T) (OCTOPUS_CONTRACT_TURNS = ", turns, ", not a class's measurement point; never the verdict):")
        foreach(d -> println("    ", d), diagnostics)
    end
    isempty(violations) || error("per-kind cross-backend rounding classes violated in $(T) (the declaration or the kernel is wrong; the measurement wins):\n  " *
                                 join(violations, "\n  "))
    per_kind_counts[T] = (length(cases) - length(not_judged), length(not_judged))
end
if gpu_arm && _cuda_visible() && !per_kind_point
    # Outside the point nothing was judged: the verdict line is withheld (the gate's CUDA arm
    # matches it), and the run says why.
    println("  per-kind cross-backend rounding classes NOT JUDGED: the run (N = ", N, ", seed ", seed, ") is not at the classes' ",
            "measurement point (the first N particles of `_contract_default_initial_rep` for N in ",
            Octopus._cross_backend_measured_particles(), ", drawn at seed ", Octopus._cross_backend_point_rng().seed,
            "); the measurements above are diagnostics")
else
    println("  per-kind cross-backend rounding classes: ",
            join(("$(per_kind_counts[T][1]) in $(T)" for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS), " and "),
            " instances within their declared classes",
            gpu_arm && _cuda_visible() ? " on CPU/CPU and CPU/GPU" : " on CPU/CPU (CPU/GPU not run)",
            ", each at its class's turns; ",
            join(("$(per_kind_counts[T][2]) in $(T)" for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS), " and "),
            " outside edge row(s) of the regime table (beyond a guard's last measured range) reported NOT JUDGED")
end

println("tracking backend consistency validation complete")
