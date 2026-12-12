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
from Octopus, the script's named default count and the element contract's
default `seed`):

    OCTOPUS_CONTRACT_N         [point] a count, or the NAME of a CPU/CUDA reader
                               (`point` = 10000, `gate`, `contract`, `suite`),
                               resolved in Octopus by `_cross_backend_particles`
    OCTOPUS_CONTRACT_TURNS     [2]
    OCTOPUS_CONTRACT_ATOL      [1e-10]
    OCTOPUS_CONTRACT_RTOL      [1e-10]
    OCTOPUS_CONTRACT_SEED      [123456789]
    OCTOPUS_REQUIRE_GPU_CONTRACT=1

If `OCTOPUS_REQUIRE_GPU_CONTRACT=1`, a skipped CPU/GPU check is treated as an
error. Otherwise, lack of a visible CUDA device is reported as skipped.

The gate's CUDA arm runs this script with the GPU legs required, at a reduced
particle count it names by its reader, `gate`, which the script reads from
Octopus (`_CROSS_BACKEND_GATE_ARM_PARTICLES`, 2000; the owner's answer of
2026-12-07 to plan step 6's question 9b: no copy of the count here). The
testset "CUDA-requiring validation scripts run in the gate's CUDA arm" in the
suite reads the line below; validation/README.md:

GATE-CUDA-ARM: env OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate ; verdict "instances within G on CPU/CPU and CPU/GPU"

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

THE ROUNDING RULE (the rounding simplification batch, 2026-12-12;
docs/design/rounding_simplification.md, section 1; the rounding policy,
docs/design/rounding_policy.md). Every CPU/GPU arm is judged by G, the generic
rule, through `ElementTrackingBackendConsistencyContract` on its own runs: per
coordinate the CPU-CUDA difference over the particles finite on both within
32 x max(envT, 1) ulps of the coordinate's scale in the beam's precision (the
larger of the input's and the last turn's largest |c|), envT the largest
distance from the CPU arm of eight CPU runs of the same line, turns and RNG
state from inputs moved one ulp, run only where a difference exceeds 32; a
particle lost on one backend only is a violation. The contract records
`metrics[:rounding_judged]`, `:rounding_violations` (or `:rounding_diagnostic`),
`:rounding_note`, `:rounding_summary` and `:rounding_turns`; this script indexes
them with no default, so a missed rename throws. The CPU/GPU line arms (the
composed line, the single-pass cavity, the reset, the aperture) are judged
directly: each must come back JUDGED and within G, unless the line holds a
member whose declared class (`DeclaredClass`) bounds CPU against CUDA in its
precision, which G names NOT JUDGED with the member and its docs/todo.md row
(the owner's answer 15 of 2026-12-11). The exact check against a 256-bit
reference (X) and the untouched check are the suite's (test/suite/
rounding_float64.jl and rounding_float32.jl, `_rounding_read`), not this
script's.

PER INSTANCE. After the line arms, the script tracks every instance of the
rounding set, `_rounding_instances(T)` (src/contracts/rounding_reader.jl), in
both precisions, every row but the `:cpu` ones (case L, judged by X on the CPU
arm alone in the suite: its CUDA compile is minutes), ALONE for its row's turns
from the first N particles of `_contract_default_initial_rep` at the contract's
RNG state: on the CPU twice (bitwise, the determinism check) and CPU against
CUDA through the contract (a runtime row and the phase-space reset, which a
contract cannot be handed or which measures by mutate and restore, by the same G
on the script's own runs, `Octopus._rounding_g`). A violation fails the run by
name; a NOT JUDGED instance is printed with its reason and counted, never
passed, and only for the one reason an instance of the set can give, a line
holding a declared member; any other NOT JUDGED reason fails the run by name
(lead RV-16 of the batch's first review; before unit F3 of its third session
the arm counted every reason). Until the rounding simplification batch this arm judged each instance's
per-kind cross-backend rounding class at its measurement point, at every turn
count up to the class's.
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
# The method every arm draws with: the element contract's default, read from Octopus.
rng_method = Octopus._cross_backend_point_rng().method
run_gpu = get(ENV, "OCTOPUS_RUN_GPU_CONTRACT", "auto")
require_gpu = Octopus._require_gpu_contract()   # U25-10: one parser, in Octopus

table_turns = max(turns, 16)

# The one NOT JUDGED reason this script accepts, on a line arm and on an instance of the rounding set
# alike: the line holds a member whose declared class bounds CPU against CUDA in its precision (the
# owner's answer 15 of 2026-12-11), by the phrase G writes (`_rounding_g`, src/contracts/rounding_reader.jl,
# read below so that a reworded reason fails here by name rather than everywhere it is met). Every other
# reason `_rounding_g` or the element contract can give is one no instance of the set and no line arm here
# should (lead RV-16 of the rounding simplification batch's first review; unit F3 of its third session):
#   - "a <T> beam; G holds in Float64 and Float32": every arm here is built in `_CROSS_BACKEND_POINT_PRECISIONS`;
#   - "no particle is finite on both arms": a beam lost whole compares nothing (each row's turns keep its
#     lattice magnets' survivors, `_rounding_survival_turns`), so it is a defect of the row, as the aperture
#     arm's "killed every particle" is;
#   - "above its declared class's <n> turns": this script reads each instance at its row's turns only, so an
#     instance NOT JUDGED there is judged nowhere here (the suite's reader reads every turn up to them): a row
#     whose turns exceed its declaration's is a defect of the row or of the declaration;
#   - "both arms ran on <backend>" (the contract's): every arm here is CPU against CUDA.
# Until unit F3 the per-instance arm printed and counted a NOT JUDGED instance of any reason and passed it.
const _ACCEPTED_NOT_JUDGED = "the line holds a member whose declared class bounds CPU against CUDA"
# (the script's own tree: run as a script, Octopus is included from src/ and `pkgdir` names no package)
occursin(_ACCEPTED_NOT_JUDGED, read(joinpath(@__DIR__, "..", "src", "contracts", "rounding_reader.jl"), String)) ||
    error("the accepted NOT JUDGED reason \"$(_ACCEPTED_NOT_JUDGED)\" is no longer a phrase of _rounding_g " *
          "(src/contracts/rounding_reader.jl): re-read G's reasons and this script's acceptance together")
_not_judged_accepted(note) = occursin(_ACCEPTED_NOT_JUDGED, note)

# The CPU/GPU line arms judge G (the rounding policy's generic rule) through the contract on their own
# runs (the header states the rule): each arm must come back JUDGED and within G, the contract's metrics
# indexed with no default. The one exception the rule names: a line holding a member whose declared
# class bounds CPU against CUDA in its precision is NOT JUDGED, named with the member and its row (the
# owner's answer 15 of 2026-12-11); the arm says so and returns `false`.
function _line_arm_g(label, result)
    m = result.metrics
    if m[:rounding_judged] === true
        isempty(m[:rounding_violations]) || error("$(label): G is violated: " * join(m[:rounding_violations], "; "))
        println("  ", label, ": G JUDGED, within it: ", m[:rounding_summary])
        return true
    end
    _not_judged_accepted(m[:rounding_note]) ||
        error("$(label): G NOT JUDGED, and not for a declared member: " * m[:rounding_note])
    println("  ", label, ": G NOT JUDGED (a declared member): ", m[:rounding_note])
    return false
end
# The composed line, built in ONE place (`Octopus._cross_backend_composed_line`), a row of the instance set.
line = Octopus._cross_backend_composed_line(Float64; table_turns=table_turns)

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
    # G JUDGED and within it, read by `_line_arm_g` (metrics[:rounding_judged], no default): the composed line holds
    # no member whose declared class bounds CPU against CUDA (its elliptic strong beams did in Float64 until one w(z)
    # served both backends, the rounding simplification batch's unit U3), so NOT JUDGED fails the arm here
    cpu_gpu_result.status == :skipped || _line_arm_g("CPU/GPU tracking backend consistency", cpu_gpu_result) ||
        error("CPU/GPU tracking backend consistency: the composed line's G was NOT JUDGED")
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
    backend_b === CUDABackend && _line_arm_g("$(label) accelerating-cavity single-pass consistency", result)   # metrics[:rounding_judged]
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
    backend_b === CUDABackend && _line_arm_g("$(label) phase-space reset consistency", result)   # metrics[:rounding_judged]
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
    backend_b === CUDABackend && _line_arm_g("$(label) aperture loss consistency", result)   # metrics[:rounding_judged]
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

# --- per instance: G through the element contract on the rounding instance set --
#
# Every instance of `_rounding_instances(T)` (the header states the rule) but the `:cpu` rows, in each
# precision of `_CROSS_BACKEND_POINT_PRECISIONS`, tracked ALONE for its row's turns: the CPU twice
# (bitwise) and CPU against CUDA through `ElementTrackingBackendConsistencyContract`, which judges G on
# its own runs; a runtime row and the phase-space reset by the same G on this script's runs
# (`Octopus._rounding_g`). The stated atol/rtol is a Float64 tolerance (1e-10 is below a Float32 ulp
# of most coordinates): it is read in Float64 only, G in both.
println("\nPer instance of the rounding set (`_rounding_instances`), G CPU against CUDA, each at its row's turns")
gpu_arm = should_run_gpu || require_gpu
gpu_arm && !_cuda_visible() && require_gpu &&
    error("the rounding set's instances were required on CUDA but no device is visible")
per_instance_counts = Dict{DataType,NTuple{3,Int}}()
per_instance_t0 = time()
for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS
    println("  -- in ", T)
    violations = String[]
    not_judged = String[]
    all_instances = Octopus._rounding_instances(T)
    instances = [r for r in all_instances if r.arms === :both]
    cpu_only = count(r -> r.arms === :cpu, all_instances)
    old_seed = global_rng_seed()
    old_method = global_rng_method()
    base = Octopus._contract_default_initial_rep(N, T)
    try
        for inst in instances
            label, element, t = inst.label, inst.element, inst.turns
            t >= 1 || (push!(violations, "$(label) [$(T)]: no lattice magnet of the row survives one pass"); continue)
            run_on(backend) = begin
                rep = Octopus._contract_rep_for_backend(base, backend)
                set_global_rng!(seed=seed, method=rng_method)
                Octopus._cross_backend_track!(rep, element, Octopus._contract_policy(backend), t)
                backend === CUDABackend && Octopus.CUDA.synchronize()
                rep
            end
            cpu_a = run_on(CPUThreadsBackend)
            cpu_b = run_on(CPUThreadsBackend)
            cpu_pair = Octopus._cross_backend_agreement(cpu_a, cpu_b)  # not `cpu_cpu`: the global of the line arm
            for k in Octopus._COORDINATE_NAMES
                getfield(cpu_pair, k).bitwise || push!(violations,
                    "$(label) [$(T)]: CPU/CPU $(k) not bitwise (max |a - b| = $(getfield(cpu_pair, k).max_abs))")
            end
            if gpu_arm && _cuda_visible()
                through_contract = !(element isa Octopus.AbstractTrackOp) && !(element isa ElementSpec{:phase_space_reset})
                if through_contract
                    result = validate(ElementTrackingBackendConsistencyContract(;
                        line=element isa Tuple ? element : (element,), initial_rep=base, n_particles=N, turns=t,
                        backend_a=CPUThreadsBackend, backend_b=CUDABackend,
                        seed=seed, rng_method=rng_method, atol=atol, rtol=rtol))
                    judged = result.metrics[:rounding_judged] === true
                    note, summary = result.metrics[:rounding_note], result.metrics[:rounding_summary]
                    judged && append!(violations, result.metrics[:rounding_violations])
                    T === Float64 && result.metrics[:passed_tolerance] != true &&
                        push!(violations, "$(label) [$(T)] at $(t) turn(s): beyond the stated tolerance: " * result.message)
                else
                    member(rep) = (set_global_rng!(seed=seed, method=rng_method);
                                   Octopus._cross_backend_track!(rep, element, Octopus._contract_policy(CPUThreadsBackend), t); rep)
                    ops = element isa Octopus.AbstractTrackOp ? (element,) :
                          Octopus._element_boundary_plan(Octopus._physics_line(Octopus._runtime_entries(TrackingTask((element,)))))
                    g = Octopus._rounding_g(ops, base, cpu_a, run_on(CUDABackend), member; turns=t, label=label)
                    judged, note, summary = g.judged, g.note, g.summary
                    judged && append!(violations, g.violations)
                end
                println("  ", rpad(label, 60), " t=", t, " ", judged ? summary : note)
                # a NOT JUDGED instance is named and counted only for the one reason a set instance can give
                # (`_ACCEPTED_NOT_JUDGED`, above); any other fails the run here, by name
                judged || _not_judged_accepted(note) || error(
                    "$(label) [$(T)] at $(t) turn(s): G NOT JUDGED for a reason no instance of the rounding set " *
                    "should give (the one accepted is a declared member: \"$(_ACCEPTED_NOT_JUDGED)\"): " * note)
                judged || push!(not_judged, "$(label) [$(T)]: " * note)
            else
                println("  ", rpad(label, 60), " t=", t, " CPU/CPU bitwise; CPU/GPU not run")
            end
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
    if !isempty(not_judged)
        println("  G NOT JUDGED in $(T) (a line holding a member whose declared class bounds CPU against CUDA, the ",
                "one reason accepted; never a pass):")
        foreach(d -> println("    ", d), not_judged)
    end
    isempty(violations) || error("the rounding set's instances violate G in $(T) (the kernel or a declaration is wrong; the measurement wins):\n  " *
                                 join(violations, "\n  "))
    per_instance_counts[T] = (length(instances) - length(not_judged), length(not_judged), cpu_only)
end
println("  per-instance arm: ", round(time() - per_instance_t0; digits=1), " s")
println("  ", join(("$(per_instance_counts[T][1]) in $(T)" for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS), " and "),
        gpu_arm && _cuda_visible() ? " instances within G on CPU/CPU and CPU/GPU" : " instances bitwise on CPU/CPU (CPU/GPU not run)",
        ", each at its row's turns; ",
        join(("$(per_instance_counts[T][2]) in $(T)" for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS), " and "),
        " NOT JUDGED (named above); ",
        join(("$(per_instance_counts[T][3]) in $(T)" for T in Octopus._CROSS_BACKEND_POINT_PRECISIONS), " and "),
        " row(s) on the CPU arm alone (the suite's X)")

println("tracking backend consistency validation complete")
