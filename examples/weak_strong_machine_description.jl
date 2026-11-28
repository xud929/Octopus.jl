#=
Weak-strong tracking from a machine description: the crab-crossing case of
examples/weak_strong_tracking.jl with its beam line and its reference particle
read from a TOML snapshot, a module that derives the run's lattice from the
file (RF phase and amplitude noise on both proton crab cavities, the strong
beam's luminosity scale for the run's macroparticle count), and the
weak-strong simulation on the derived lattice.

PURPOSE. The weak-strong example declares its line in Julia, and the
crab-noise example adds the noise where the cavities are constructed. Here the
line's DEFINITION OF RECORD is a file -- the machine description's data form
(docs/design/machine_description.md, D13; R10 of
docs/design/machine_description_followups.md: the multi-file description is a
Julia module reading one-lattice snapshots) -- and everything a run changes
about it goes through the derived-lattice route, `with_overrides` (D11), so
the file never carries a run's choices and the run never retypes the file's
physics. This is the precedent for three things: reading a lattice from its
snapshot and taking the beam's optics and reference from what the file holds
(no number typed twice); deriving a variant in a module -- a rule added to an
element, a kernel parameter rescaled -- without touching the source; and
checking that the run artifact embeds exactly the lattice that ran
(`read_machine(out)`).

STRUCTURE.

1. `config`: the run (device, turns, macroparticles, seed, output), the weak
   beam's sizes and population, the strong bunch, the crab noise. Every field
   is consumed; a field nothing reads is the defect class AGENTS.md names.
2. `module HSRMachine`: `read_lattice` of the snapshot beside this file; the IP
   optics read off the one-turn map's stored point; the derived lattice through
   `with_overrides`: a `WhiteNoise` rule on every active harmonic of `TCCB`
   and `TCCA` (phase and strength, each slot its own stream) and the strong
   beam `GSB`'s per-slice kernel rebuilt with the luminosity scale of THIS
   run's macroparticle count.
3. The weak `Beam` from the lattice's `ReferenceParticle` and the IP point.
4. `TrackingTask(HSRMachine.lattice)` with a `RunArtifact`, `execute!` inside
   an execution audit; the derived lattice's own snapshot written beside the
   artifact.
5. Read back from the artifact: the turn-modulation receipt and provenance,
   the recorded offsets' realised rms per slot against the requested rms, the
   luminosity, the weak beam's emittances, and the machine the artifact
   embeds, compared with the derived lattice.

INPUTS. `weak_strong_machine_description.toml` beside this file: one lattice,
`HSR`, with the entrance `ReferenceParticle` (the 275 GeV proton) and the line
in tracking order -- the crab-cavity transfer maps, the two three-harmonic crab
cavities `TCCB` and `TCCA` (`ThinCrabCavitySpec`, no noise in the file), the
Lorentz boosts, the sliced Gaussian strong beam `GSB`
(`GaussianStrongBeamSpec`), the one-turn map `ONE_TURN`, the chromaticity
kick, the lumped radiation element and the scheduled moment observer --
written once by `write_machine` from the weak-strong example's objects (the
file's header says how) and the versioned definition since. Edit the file to
change the machine; edit `config` to change the run.

`config.crab_noise`: `phase_rms` (rad, the rms of the RF phase offset per
active harmonic), `strength_rel_rms` (the relative rms of the kick strength,
one factor per cavity scaling both planes' strengths, `?ThinCrabCavitySpec`),
`tccb_ids` and `tcca_ids` (the first stream id of each cavity's slots; the beam
claims 1 and the file's radiation element 2). A zero rms leaves its slots
inactive, so with both at 0.0 the line is the weak-strong example's and the
run is the noise-free reference.

OUTPUTS. ONE run artifact, result/<seed>/<case_name>.h5
(docs/design/run_artifact.md): `/luminosity/strong_beam_1`,
`/moments/weak_beam`, the `/execution` ledger, `/turn_modulation` with the
recorded series per active slot (`output.record_turn_modulation = true`), and
the derived lattice's snapshot under `/machine_snapshots` (`read(out,
:machine)`, `read_machine(out)`); beside it result/<seed>/<case_name>.machine.toml,
the same text as a file. Read everything with `out = TaskOutput(path)`.

Run from the project root:

    julia --project=. examples/weak_strong_machine_description.jl

The defaults are the suite's size (2 turns, 10,000 macroparticles); raise
`config.turns` for a measurement. The noise response is the emittance growth
against the noise-free run (both rms at 0.0).
=#

if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus

config = (
    # `case_name` and `seed` name the output directory and files; `snapshot`
    # is the lattice's definition of record.
    case_name = "weak_strong_machine_description",
    result_dir = joinpath(@__DIR__, "..", "result"),
    seed = 123456789,
    snapshot = joinpath(@__DIR__, "weak_strong_machine_description.toml"),

    # WHICH DEVICE THIS RUN USES (the weak-strong example's rule, without the
    # launcher form: for `:multiprocess` see that example):
    #   :auto     CUDA when a device is functional, CPU threads otherwise;
    #   :cuda     one CUDA device, an ERROR if none is functional;
    #   :threads  CPU logical workers, one process.
    execution = :auto,
    gpu_device = nothing,  # CUDA device index, or nothing for the current one
    threads = :auto,       # CPU logical workers
    turns = 2,             # raise for a real run (production: 1_000_000)
    n_macro = 10_000,      # ~1_024_000 for a production weak beam

    # The weak beam: what the machine description does NOT hold (R1 of the
    # follow-ups note: a beam is a run object built on the lattice's
    # reference). Its optics come from the file (the IP point below), so only
    # its sizes, momentum spread, population, cutoff and stream are typed here.
    weak_beam = (
        n_particle = 0.6881e11,
        sigma = (95.0e-6, 8.5e-6, 6.0e-2),   # rms x, y, z at the IP
        sigd = 6.6e-4,                       # rms relative momentum spread
        cutoff = 5.0,
        rng_id = 1,
    ),
    # The strong bunch the file's strong beam was built from: its population
    # and charge enter the file's `kbb` (checked against it below) and the
    # luminosity scale of the run (derived below).
    strong_beam = (charge = -1.0, n_particle = 1.7203e11),

    crab_noise = (
        phase_rms = 1.0e-4,          # rad, per active harmonic
        strength_rel_rms = 1.0e-4,   # relative rms of the kick strength, per active harmonic
        tccb_ids = 10,               # tccb's slots take 10 + slot, tcca's 20 + slot
        tcca_ids = 20,
    ),

    output = (
        capacity = 1024,                 # the artifact's rows-per-flush batching
        record_turn_modulation = true,   # the per-turn offsets, 8 bytes per active slot per turn
    ),
)

# ---------------------------------------------------------------------------
# The machine, as a module (R10, R12): the file is the source, and the module
# is where the run's lattice is derived from it. Declarations only, so that
# including the module twice builds equal objects.
# ---------------------------------------------------------------------------
module HSRMachine
using ..Octopus                      # the parent module holds Octopus: Main in a run, the suite's sandbox in the test
const config = parentmodule(@__MODULE__).config

# 1. The source `Lattice` and its reference, read from the file. Nothing about
#    the machine is typed in this file: the reference below is the file's.
const source = read_lattice(config.snapshot)
const reference = source.reference

"The spec placed at `path` (`<line>/<name>`, the names the file gives its elements)."
spec_at(lattice, path) = line_entries(lattice)[only(find_entries(lattice, path))].spec

# 2. The IP optics, read off the one-turn map's stored point rather than typed
#    again: `ONE_TURN` is the weak-strong example's Linear6DSpec(ip, ip; dmu),
#    and a linear map built from LinearOptics points stores the flattened
#    quintuple of each point (beta1, alpha1, zeta1, eta1, R1, form1 for the
#    entrance), so the beam's optics and the map's are one set of numbers.
const one_turn = spec_at(source, "HSR/ONE_TURN")
const ip_beta = getparam(one_turn, :beta1)
const ip_point = LinearOptics(; beta = ip_beta, alpha = getparam(one_turn, :alpha1),
                              zeta = getparam(one_turn, :zeta1), eta = getparam(one_turn, :eta1),
                              R = getparam(one_turn, :R1), form = getparam(one_turn, :form1))

# 3. The crab cavities' noise. A rule per ACTIVE harmonic (a nonzero horizontal
#    strength in the file), `phase_noise[i]` with the phase rms and
#    `strength_noise[i]` with the relative strength rms, each slot on its own
#    stream (`id_base + i`, `id_base + N + i`); a zero rms leaves the slot
#    inactive (`nothing`), as the file has it. The rule objects go into the
#    placement's overrides: the file's cavity spec is never mutated.
function noise_rules(cavity, id_base)
    sx = getparam(cavity, :strengthX)
    n = length(sx)
    rule(sigma, id) = sigma > 0 ? WhiteNoise(sigma; rng_id = id) : nothing
    phase = ntuple(i -> iszero(sx[i]) ? nothing : rule(config.crab_noise.phase_rms, id_base + i), n)
    strength = ntuple(i -> iszero(sx[i]) ? nothing : rule(config.crab_noise.strength_rel_rms, id_base + n + i), n)
    return (phase_noise = phase, strength_noise = strength)
end

# 4. The strong beam's luminosity scale. `GSB`'s per-slice kernel stores
#    `klum = N_strong N_weak / n_macro`, the ONE number in the file that
#    belongs to a run (it divides by the weak beam's macroparticle count), so
#    the kernel is rebuilt for this run's count and handed to the placement as
#    its `thin` override; `kbb`, which folds the strong bunch's charge and
#    population with the weak reference, is checked against the config instead
#    of retyped, so the two cannot disagree silently.
const gsb = spec_at(source, "HSR/GSB")
const kernel = getparam(gsb, :thin)
const kbb_expected = reference.charge * config.strong_beam.charge * config.strong_beam.n_particle *
                     reference.r0 * reference.mc2 / reference.E0
isapprox(getparam(kernel, :kbb), kbb_expected; rtol = 1e-9) || error(
    "the file's strong beam has kbb = $(getparam(kernel, :kbb)) where config.strong_beam " *
    "(charge $(config.strong_beam.charge), $(config.strong_beam.n_particle) particles) against the file's " *
    "reference gives $(kbb_expected): the config and the file describe different strong bunches")
const klum_run = config.strong_beam.n_particle * config.weak_beam.n_particle / config.n_macro
const kernel_run = ElementSpec{:thin_strong_beam}(merge(params(kernel), Dict{Symbol,Any}(:klum => klum_run)))

# 5. The derived lattice: the source's placements copied, three of them with
#    overrides, under its own name. The source and this coexist; the run uses
#    this one, and the artifact embeds it.
const lattice = with_overrides(source,
    "HSR/TCCB" => noise_rules(spec_at(source, "HSR/TCCB"), config.crab_noise.tccb_ids),
    "HSR/TCCA" => noise_rules(spec_at(source, "HSR/TCCA"), config.crab_noise.tcca_ids),
    "HSR/GSB"  => (thin = kernel_run,);
    name = "HSR_RUN")
end # module HSRMachine

println("source lattice:  ", HSRMachine.source)
println("derived lattice: ", HSRMachine.lattice)
println("reference: ", HSRMachine.reference)

# ---------------------------------------------------------------------------
# Execution policy (the weak-strong example's rule: `:auto` prints what it
# chose, every other symbol outside the three is refused, and a field the
# chosen policy cannot read is refused by name).
# ---------------------------------------------------------------------------
cuda_ok = false
if config.execution === :auto || config.execution === :cuda
    import CUDA
    cuda_ok = CUDA.functional(false)
    config.execution === :cuda && !cuda_ok && error(
        "config.execution = :cuda, but CUDA.functional(false) is false: no usable device. " *
        "Use :auto to fall back to CPU threads, or :threads.")
elseif config.execution !== :threads
    error("config.execution = $(repr(config.execution)) is not one of :auto, :cuda, :threads " *
          "(for :multiprocess see examples/weak_strong_tracking.jl)")
end
policy = cuda_ok ? CUDAExecutionPolicy(device = config.gpu_device) :
                   CPUThreadsExecutionPolicy(threads = config.threads)
println("execution policy = ", nameof(typeof(policy)),
        config.execution === :auto ?
            (cuda_ok ? "  (auto: a CUDA device is available)" :
                       "  (auto: no CUDA device, running on CPU threads)") : "")
policy isa CUDAExecutionPolicy || config.gpu_device === nothing || error(
    "config.gpu_device = $(repr(config.gpu_device)) is read only when the run executes on CUDA; " *
    "this run's policy is $(nameof(typeof(policy))), so the device index would go unread")
!(policy isa CUDAExecutionPolicy) || config.threads === :auto || error(
    "config.threads = $(repr(config.threads)) is read only by the CPU policy; this run executes on CUDA, " *
    "so the worker count would go unread")
set_global_rng!(seed = config.seed, method = :philox)

# ---------------------------------------------------------------------------
# The weak beam, from the file's reference and the file's IP point. The
# emittances come from the configured sizes over the file's betas; the
# longitudinal beta the file's point carries must be the configured sigz/sigd,
# or the beam built here would not have the configured bunch length.
# ---------------------------------------------------------------------------
wb = config.weak_beam
beta_z = wb.sigma[3] / wb.sigd
isapprox(HSRMachine.ip_beta[3], beta_z; rtol = 1e-9) || error(
    "the file's IP point has beta_z = $(HSRMachine.ip_beta[3]) where config.weak_beam gives " *
    "sigz / sigd = $(beta_z): the beam would not have the configured bunch length")
emit = (wb.sigma[1]^2 / HSRMachine.ip_beta[1], wb.sigma[2]^2 / HSRMachine.ip_beta[2], wb.sigma[3] * wb.sigd)
beam = Beam(config.n_macro, policy, Float64;
    optics = HSRMachine.ip_point,
    emit = emit,
    cutoff = wb.cutoff,
    rng_id = wb.rng_id,
    reference = HSRMachine.reference,
    npart = wb.n_particle,
)

# ---------------------------------------------------------------------------
# Output: result/<seed>/<case_name>.h5 and, beside it, the derived lattice's
# own snapshot -- the text the artifact embeds, as a file.
# ---------------------------------------------------------------------------
outdir = joinpath(config.result_dir, string(config.seed))
mkpath(outdir)
artifact_path = normpath(joinpath(outdir, config.case_name * ".h5"))
snapshot_path = normpath(joinpath(outdir, config.case_name * ".machine.toml"))
write_machine(snapshot_path, HSRMachine.lattice)

# `policy = policy` is load-bearing (the weak-strong example's note): without
# it `execute!` resolves a fresh default and the one built above reaches only
# `Beam(...)`.
task = TrackingTask(HSRMachine.lattice;
    policy = policy,
    artifact = RunArtifact(artifact_path; capacity = config.output.capacity,
                           record_turn_modulation = config.output.record_turn_modulation))
audit = with_execution_audit() do
    execute!(task, beam; turns = config.turns)
end

# ---------------------------------------------------------------------------
# Read back. Everything printed is read from the artifact or the receipts the
# run recorded, never from the objects built above.
# ---------------------------------------------------------------------------
println("turns = ", config.turns, ", n_macro = ", config.n_macro)
println("artifact = ", artifact_path)
println("snapshot = ", snapshot_path)

# The receipt: one per `execute!` whose line held a modulated element, naming
# the elements (line order: TCCB then TCCA) and the slots it realised.
labels = ("TCCB", "TCCA")
label(k) = k <= length(labels) ? labels[k] : "element $(k)"
tm_receipts = filter(r -> r.consumer === :turn_modulation, execution_receipts(audit))
isempty(tm_receipts) && println("turn_modulation receipt = none recorded (no active slot: both rms are 0.0)")
for r in tm_receipts
    println("turn_modulation receipt: first_turn = ", r.values.first_turn, ", turns = ", r.values.turns,
            ", backend = ", r.backend)
    for (k, e) in enumerate(r.values.elements)
        println("  [", label(k), "] ", e.element, ": ", join(("$(s.slot) $(s.kind)" for s in e.slots), ", "))
    end
end

# The provenance and the recorded series, per element and active slot: the
# stream id the slot drew from, and the realised rms of the offsets the rule
# produced against the requested rms (a white rule: 1 within one sigma
# 1/sqrt(2 turns) of the estimator).
cn = config.crab_noise
provenance = turn_modulation_provenance(artifact_path)
fmt(x) = string(round(x; sigdigits = 6))
one_sigma = 1 / sqrt(2 * config.turns)
for entry in provenance
    println("turn_modulation provenance, /execution row ", entry.execution,
            " (realised rms / requested rms: 1 +- ", fmt(one_sigma), " at one sigma)")
    for (k, e) in enumerate(entry.elements), s in e.slots
        requested = startswith(s.slot, "phase_noise") ? cn.phase_rms : cn.strength_rel_rms
        series = s.series
        series === nothing && error("output.record_turn_modulation = true, but $(label(k)) $(s.slot) recorded no series")
        realised = sqrt(sum(abs2, series) / length(series))
        println("  ", rpad("$(label(k)) $(s.slot)", 24), rpad(string(s.kind), 7), "rng_id = ", lpad(string(Int(s.rng_id)), 3),
                "  length = ", length(series), "  realised rms = ", fmt(realised),
                "  requested = ", fmt(requested), "  ratio = ", fmt(realised / requested))
    end
end

out = TaskOutput(artifact_path)
lum = read(out, :luminosity; name = "strong_beam_1")
println("luminosity mean over ", length(lum.value), " turns = ", sum(lum.value) / length(lum.value),
        " (per-turn values in /luminosity/strong_beam_1; the scale klum = ", HSRMachine.klum_run,
        " is this run's, N_strong N_weak / n_macro)")
mom = read(out, :moments; name = "weak_beam")
eps_x = sqrt.(mom.m200000 .* mom.m020000 .- mom.m110000 .^ 2)
eps_y = sqrt.(mom.m002000 .* mom.m000200 .- mom.m001100 .^ 2)
println("weak beam rms emittances from the central second moments of /moments/weak_beam")
println("  design: eps_x = ", emit[1], ", eps_y = ", emit[2])
println("  eps_x: first recorded (turn ", Int(mom.turn[1]), ") = ", eps_x[1],
        ", last recorded (turn ", Int(mom.turn[end]), ") = ", eps_x[end])
println("  eps_y: first recorded (turn ", Int(mom.turn[1]), ") = ", eps_y[1],
        ", last recorded (turn ", Int(mom.turn[end]), ") = ", eps_y[end])
println("  the first-to-last growth is a measurement only for long runs (raise config.turns)")

# The machine the artifact embeds is the derived lattice, and nothing else:
# read back from the file alone, compared structurally, and its strong beam's
# kernel carries this run's luminosity scale. The source file is untouched.
embedded = read_machine(out)
embedded_lattice = embedded[:HSR_RUN]
recorded_klum = getparam(getparam(HSRMachine.spec_at(embedded_lattice, "HSR/GSB"), :thin), :klum)
println("the artifact's embedded machine equals the derived lattice: ", embedded == Machine(HSRMachine.lattice),
        "; its strong beam's klum = ", recorded_klum)
embedded == Machine(HSRMachine.lattice) || error("the artifact embeds a machine other than the derived lattice")
recorded_klum == HSRMachine.klum_run || error("the recorded klum $(recorded_klum) is not this run's $(HSRMachine.klum_run)")
println("the source file still reads as the source lattice: ", read_lattice(config.snapshot) == HSRMachine.source,
        " (the derived lattice differs from it by the three overrides alone)")
