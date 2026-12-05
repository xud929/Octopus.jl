#=
Strong-strong tracking example: a crab-crossing electron-proton collision with
two live beams colliding through a Poisson solver, the two rings declared as
the lattices of one machine.

This is the clean, production-shaped example meant as a precedent for writing
your own strong-strong simulations. Edit the small `config` block below, then run
from the project root:

    julia --project=. examples/strong_strong_tracking.jl

For a configurable development/testing harness of the *same* case with
environment-variable toggles (solver A/B selection, CUDA launch tuning,
per-phase timing, and diagnostic/output switches used while developing the
solvers), see test/examples/strong_strong_tracking.jl.

The pattern this example follows:

1. Define one `input` named tuple: beams, optics, crab cavities, slicing, solver.
2. Build an execution policy (CPU threads or CUDA) from `config`.
3. Build each beam's `LinearOptics` points (the IP and its crab cavities), its
   species and energy as one `ReferenceParticle`, and both live `Beam`s from
   them.
4. Build a Poisson solver. PIC is used here; the soft-Gaussian, spectral, and
   Gaussian-subtracted-PIC alternatives are shown commented below and share the
   same interface (see `?AbstractPoissonSolver`).
5. Declare each ring as a `BeamLine` holding the same `StrongStrongCollision`
   marker, give each its `Lattice`, and gather the two lattices in one
   `Machine` (the machine description, docs/design/machine_description.md)
   with each ring's design `ReferenceParticle` as saved data
   (`data[:design_references]`); write the machine's TOML snapshot
   beside the artifact.
6. Build a `StrongStrongTask` from the machine's two lattices selected by
   name (the machine kept as the task's provenance), attach each beam to its
   ring's lattice and `execute!` the task, which tracks the attached beams.

Output is ONE run artifact under `result/<seed>/` (docs/design/run_artifact.md),
with the machine's snapshot beside it:

- `<case_name>.h5` : `/luminosity/ip` (turn and per-collision luminosity),
  `/moments/electron` and `/moments/proton`, and the `/execution` ledger,
  whose row embeds the machine's snapshot text (`read(out, :machine)`,
  `read_machine(out)`).
  Read with one handle: `out = TaskOutput(path)`, then
  `read(out, :luminosity; name = "ip")`, `read(out, :moments;
  name = "electron")` (or `MomentOutput(path; name = "electron")` for
  Moment-aware selection), `read(out, :execution)`.
- `<case_name>.machine.toml` : the machine description as data
  (`write_machine`; design D13), the same text the artifact embeds;
  `read_machine(path)` rebuilds the machine from it.
=#

if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus

# ---------------------------------------------------------------------------
# Run configuration. Edit these; the physics `input` below is separate.
# ---------------------------------------------------------------------------
config = (
    # WHICH DEVICE THIS RUN USES -- the one line to edit.
    #
    #   :auto          CUDA when a device is functional, CPU threads otherwise.
    #                  The default, so this file runs unmodified on a GPU box
    #                  and on one without (CI has no GPU).
    #   :cuda          one CUDA device, and an ERROR if none is functional.
    #   :threads       CPU logical workers, one process.
    #   :multiprocess  MPI ranks x CPU threads. Read the note in the execution
    #                  policy block below first: this file must then be run in
    #                  PACKAGE mode under a launcher.
    execution = :auto,
    gpu_device = nothing,  # CUDA device index, or nothing for the current one
    threads = :auto,       # CPU logical workers per process
    ranks = :auto,         # :multiprocess only; an integer asserts the count
    turns = 2,             # small for an interactive check; raise for a real run
    n_macro_ele = 200,     # ~2_560_000 for a production electron beam
    n_macro_pro = 200,     # ~1_024_000 for a production proton beam
)

# ---------------------------------------------------------------------------
# Physics input (the collision case). Independent of the run configuration.
# ---------------------------------------------------------------------------
# Derived once, read everywhere (comprehensive audit 2026-10-18, F-206): the
# half crossing angle was typed four times in the `input` block, each beam's
# longitudinal beta sigma_z/sigma_delta twice and the crab kick
# tan(theta)/sqrt(beta_cc beta*) three times, so editing `crossing_angle`
# left the crab kicks at 12.5 mrad and editing sigma_z left beta_z behind --
# the drift the knob_control.jl example exists to prevent for exactly this
# quantity. The same literals, read from one place: the arithmetic is
# unchanged bit for bit.
#
# HALF the full crossing angle, which is what LorentzBoostSpec takes and what
# the crab strength tan(theta)/sqrt(beta_cc*beta*) assumes. Named
# `half_crossing_angle` in knob_control.jl, Knobs.jl and
# validation/crossing_luminosity_anchor.jl -- same quantity, and the factor
# of two is the classic beam-beam error (2026-08-05_b audit, U16-10).
half_crossing_angle = 12.5e-3
electron_sigma = (106.0e-6, 9.5e-6, 0.7e-2)
electron_sigma_delta = 5.5e-4
electron_beta_star = (0.55, 0.056)
electron_crab_beta_x = 150.0
proton_sigma = (95.0e-6, 8.5e-6, 6.0e-2)
proton_sigma_delta = 6.6e-4
proton_beta_star = (0.8, 0.072)
proton_crab_beta_x = 1300.0
electron_beta_z = electron_sigma[3] / electron_sigma_delta
proton_beta_z = proton_sigma[3] / proton_sigma_delta
crab_kick(beta_cc, beta_star) = tan(half_crossing_angle) / sqrt(beta_cc * beta_star)

input = (
    # `case_name` and `seed` name the output directory and files below.
    case_name = "pic_hcc",
    result_dir = joinpath(@__DIR__, "..", "result"),
    seed = 123456789,
    crossing_angle = half_crossing_angle,

    electron = (
        charge = -1.0,
        mass = EMASS_EV,
        energy = 10.0e9,
        n_particle = 1.7203e11,
        cutoff = 5.0,
        # The rms emittances of the decoupled modes at the IP (m rad, m rad, m; API
        # migration stage 3): the design sizes as emit = sigma^2 / beta, which give
        # the sizes back bit for bit through sqrt(beta * emit).
        emit = electron_sigma .^ 2 ./ (electron_beta_star..., electron_beta_z),
        beta = (electron_beta_star..., electron_beta_z),
        alpha = (0.0, 0.0, 0.0),
        crab_beta = (electron_crab_beta_x, 30.0, electron_beta_z),
        tune = (0.08, 0.14, -0.069),
        chromaticity = (1.0, 1.0),
        crab_frequency = 394.0e6,
        crab_strength_x = (crab_kick(electron_crab_beta_x, electron_beta_star[1]), 0.0, 0.0),
        crab_strength_y = (0.0, 0.0, 0.0),
        crab_phase = (0.0, 0.0, 0.0),
        radiation_damping_turns = (4000.0, 4000.0, 2000.0),
    ),

    proton = (
        charge = 1.0,
        mass = PMASS_EV,
        energy = 275.0e9,
        n_particle = 0.6881e11,
        cutoff = 5.0,
        emit = proton_sigma .^ 2 ./ (proton_beta_star..., proton_beta_z),
        beta = (proton_beta_star..., proton_beta_z),
        alpha = (0.0, 0.0, 0.0),
        crab_beta = (proton_crab_beta_x, 30.0, proton_beta_z),
        tune = (0.228, 0.210, -0.01),
        chromaticity = (2.0, 2.0),
        crab_frequency = 197.0e6,
        # The two-harmonic compensation scheme, weights (4/3, -1/3, 0) on the
        # one derived kick.
        crab_strength_x = (
            crab_kick(proton_crab_beta_x, proton_beta_star[1]) * 4.0 / 3.0,
            -crab_kick(proton_crab_beta_x, proton_beta_star[1]) / 3.0,
            0.0,
        ),
        crab_strength_y = (0.0, 0.0, 0.0),
        crab_phase = (0.0, 0.0, 0.0),
    ),

    slicing = (zslice = 15, center = :centroid),

    solver = (
        pic_grid = (128, 128),
        pic_deposit_method = :CIC,
        pic_green_type = :integrated,
        pic_slice_pair_green_min_ratio = 0.50,
        pic_slice_pair_green_growth = 0.25,
    ),

    output = (
        # The filename derives from `case_name` above — one authority, no
        # copies (the weak-strong pair's 2026-08-11 fix, same class).
        # `capacity` is the ARTIFACT'S: the one knob for how many rows every
        # producer batches between appends (the per-observer capacities
        # retired 2026-08-18); networked filesystems punish less
        # (docs/history/weak_strong_cuda_luminosity_2026_08_11.md). The
        # artifact holds one file handle open across execute!.
        moment_start = 0,
        moment_step = 1,
        capacity = 1024,
    ),
)

# ---------------------------------------------------------------------------
# Execution policy and live beams.
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# Execution policy.
#
# `:auto` prefers CUDA and falls back to CPU threads, and the run PRINTS which
# it chose: a measurement whose device you have to guess at is one you cannot
# report. `:cuda` is the same choice made strict -- it errors rather than
# quietly running on the CPU, which is what you want when the device is the
# point of the run.
# ---------------------------------------------------------------------------
cuda_ok = false
if config.execution === :auto || config.execution === :cuda
    import CUDA
    cuda_ok = CUDA.functional(false)
    config.execution === :cuda && !cuda_ok && error(
        "config.execution = :cuda, but CUDA.functional(false) is false: no " *
        "usable device. Use :auto to fall back to CPU threads, or :threads.")
elseif !(config.execution in (:threads, :multiprocess))
    # Every other symbol used to fall through to CPU threads with exit 0 and
    # the "execution policy = CPUThreadsExecutionPolicy" line as the only
    # trace: `execution = :gpu` ran on the CPU (comprehensive audit
    # 2026-10-18, F-204). The crab-cavity example refused it first; this is
    # its rule.
    error("config.execution = $(repr(config.execution)) is not one of :auto, :cuda, :threads, :multiprocess")
end
# `ranks` is read by `:multiprocess` alone; set anywhere else it would be a
# configuration nothing read, which this repository counts as a defect.
config.execution === :multiprocess || config.ranks === :auto || error(
    "config.ranks = $(repr(config.ranks)) is read only under config.execution = :multiprocess; " *
    "under $(repr(config.execution)) it would go unread")

policy = if config.execution === :multiprocess
    # One Octopus process per MPI rank, each with its own CPU logical workers.
    #
    # This choice needs the file run in PACKAGE MODE under a launcher:
    #
    #   mpiexec -n 4 julia --project=. -e 'using Octopus, MPI; include("examples/strong_strong_tracking.jl")'
    #
    # because `MultiProcessExecutionPolicy` reaches a real communicator only
    # through the `OctopusMPIExt` package extension, and a package extension
    # attaches only to a PACKAGE -- which the `include` of src/Octopus.jl at the
    # top of this file is not. Without the extension every rank would be its own
    # communicator of one, `ranks = :auto` would accept that, and `mpiexec -n 4`
    # would run FOUR whole simulations racing on one artifact path: exit 0,
    # plausible timings, wrong answer. So it is refused instead.
    Base.get_extension(Main.Octopus, :OctopusMPIExt) === nothing && error(
        "config.execution = :multiprocess needs the OctopusMPIExt extension, " *
        "which attaches only when Octopus is loaded as a PACKAGE with MPI also " *
        "loaded. Run: mpiexec -n <P> julia --project=. -e 'using Octopus, MPI; " *
        "include(\"examples/strong_strong_tracking.jl\")'")
    MultiProcessExecutionPolicy(threads = config.threads, ranks = config.ranks)
elseif cuda_ok
    CUDAExecutionPolicy(device = config.gpu_device)
else
    CPUThreadsExecutionPolicy(threads = config.threads)
end
println("execution policy = ", nameof(typeof(policy)),
        config.execution === :auto ?
            (cuda_ok ? "  (auto: a CUDA device is available)" :
                       "  (auto: no CUDA device, running on CPU threads)") : "")
# `gpu_device` reaches `CUDAExecutionPolicy(device = ...)` alone and `threads`
# the two CPU policies alone, so a value set where the chosen policy cannot
# read it is a configuration nothing read (comprehensive audit 2026-10-18,
# F-204: none of the three examples guarded these two fields). Refused by
# name, like `ranks` above, instead of being dropped.
policy isa CUDAExecutionPolicy || config.gpu_device === nothing || error(
    "config.gpu_device = $(repr(config.gpu_device)) is read only when the run executes on CUDA; " *
    "this run's policy is $(nameof(typeof(policy))) (config.execution = $(repr(config.execution))), " *
    "so the device index would go unread")
!(policy isa CUDAExecutionPolicy) || config.threads === :auto || error(
    "config.threads = $(repr(config.threads)) is read only by the CPU policies (:threads, " *
    ":multiprocess, or :auto without a functional device); this run executes on CUDA, so the " *
    "worker count would go unread")

set_global_rng!(seed = input.seed, method = :philox)

ele = input.electron
pro = input.proton
# Each beam's species and energy as one ReferenceParticle
# (docs/design/machine_description.md, D12): the Beam takes it in place of
# the flat charge, mc2, E0 keywords, so the three cannot disagree. The
# classical radius r0 comes with it, derived once as RE * ME0 / mc2 (R3 of
# the follow-ups note, 2026-11-26; the value this script used to type).
ele_ref = ReferenceParticle(; charge = ele.charge, mc2 = ele.mass, E0 = ele.energy)
pro_ref = ReferenceParticle(; charge = pro.charge, mc2 = pro.mass, E0 = pro.energy)

# Each beam's linear optics as LinearOptics points (docs/design/linear_optics.md):
# the IP and the crab cavities, alpha from the input, no dispersion or coupling.
# A beam's Beam, transfer maps, chromaticity kick and radiation element flatten
# the same point, so beta and alpha are spelled once per place.
ele_ip = LinearOptics(; beta = ele.beta, alpha = ele.alpha)
ele_crab = LinearOptics(; beta = ele.crab_beta, alpha = ele.alpha)
pro_ip = LinearOptics(; beta = pro.beta, alpha = pro.alpha)
pro_crab = LinearOptics(; beta = pro.crab_beta, alpha = pro.alpha)
# The counter-RNG stream ids are explicit and distinct, one consumer class
# per id, by the shipped examples' one convention (the weak-strong and
# crab-noise examples: the beam claims 1, the radiation element 2): the
# electron beam 1, the electron ring's radiation element 2 (below), the
# proton beam 3. Until the API cleanup (owner decision 11 (4), 2026-12-05)
# the proton beam claimed 2, which the other examples' radiation element
# holds, and the run warned at construction whenever they shared a process.
beam_ele = Beam(config.n_macro_ele, policy, Float64;
    optics = ele_ip, emit = ele.emit, cutoff = ele.cutoff,
    rng_id = 1, reference = ele_ref, npart = ele.n_particle,
)
beam_pro = Beam(config.n_macro_pro, policy, Float64;
    optics = pro_ip, emit = pro.emit, cutoff = pro.cutoff,
    rng_id = 3, reference = pro_ref, npart = pro.n_particle,
)

slicing = LongitudinalSlicing(;
    method = :normal_quantile,
    nslices = input.slicing.zslice,
    center_position = input.slicing.center,
)

# ---------------------------------------------------------------------------
# Poisson solver. All strong-strong solvers share the common keywords where the
# role applies (`slicing`, `longitudinal_kick`, `kbb1`/`kbb2`, and `grid` for
# the mesh-based solvers; the soft-Gaussian solver is grid-free); see
# `?AbstractPoissonSolver`. PIC is used here; alternatives are commented below.
# ---------------------------------------------------------------------------
solver = PICPoissonSolver(;
    slicing = slicing,
    grid = input.solver.pic_grid,
    deposit_method = input.solver.pic_deposit_method,
    green_type = input.solver.pic_green_type,
    green_cache = :slice_pair,
    slice_pair_green_min_ratio = input.solver.pic_slice_pair_green_min_ratio,
    slice_pair_green_growth = input.solver.pic_slice_pair_green_growth,
    longitudinal_kick = true,
    # The luminosity schedule lives HERE, on the solver: e.g.
    # `luminosity_schedule = EveryNSteps(step = 10)` puts a luminosity row in
    # the artifact every 10th turn -- skipped turns still get their beam-beam
    # kicks and simply have no row in /luminosity/ip (each collision keeps
    # its own turn axis). Default: every turn. Every solver takes it; for
    # the grid solvers it also skips the evaluation cost, while for
    # GaussianPoissonSolver (whose luminosity is a free byproduct of the
    # kick) it gates reporting only.
)

# Sliced soft-Gaussian (Bassetti-Erskine) solver:
# solver = GaussianPoissonSolver(; slicing = slicing, longitudinal_kick = true)
#
# Spectral sine-series solver (recommended flat-beam setting shown):
# solver = SpectralPoissonSolver(; slicing = slicing, grid = (127, 383),
#                                domain_factor = 8.0, method = :grid,
#                                longitudinal_kick = true)
#
# Gaussian-subtracted PIC hybrid (grid=(64,64) matches PIC@128 systematic
# accuracy at lower cost; see docs/theory/gaussian_subtracted_pic_solver.md):
# solver = GaussianPICPoissonSolver(; slicing = slicing, grid = (64, 64),
#                                   longitudinal_kick = true)

# ---------------------------------------------------------------------------
# Ring elements. Each ring carries the same collision marker at the IP, framed
# by crab-cavity transport, the Lorentz boost pair, and one-turn optics; the
# lines, lattices and machine that place them follow the output block below.
# ---------------------------------------------------------------------------
electron_tccb2ip = Linear6DSpec{Float64}(ele_crab, ele_ip; dmu = (pi / 2.0, 0.0, 0.0))
electron_tccb2ip_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(electron_tccb2ip))))
electron_ip2tcca = Linear6DSpec{Float64}(ele_ip, ele_crab; dmu = (pi / 2.0, 0.0, 0.0))
electron_ip2tcca_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(electron_ip2tcca))))
electron_tccb = ThinCrabCavitySpec{3}(ele.crab_frequency;
    strengthX = ele.crab_strength_x, strengthY = ele.crab_strength_y, phase = ele.crab_phase)
electron_tcca = ThinCrabCavitySpec{3}(ele.crab_frequency;
    strengthX = ele.crab_strength_x, strengthY = ele.crab_strength_y, phase = ele.crab_phase)
electron_one_turn = Linear6DSpec{Float64}(ele_ip, ele_ip; dmu = 2pi .* ele.tune)
electron_chrom = ChromaticityKickSpec{Float64}(; xi = ele.chromaticity, optics = ele_ip)
electron_rad = LumpedRadSpec{Float64}(;
    damping_turns = ele.radiation_damping_turns, optics = ele_ip,
    emit = ele.emit, is_damping = true, is_excitation = true, rng_id = 2)

proton_tccb2ip = Linear6DSpec{Float64}(pro_crab, pro_ip; dmu = (pi / 2.0, 0.0, 0.0))
proton_tccb2ip_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(proton_tccb2ip))))
proton_ip2tcca = Linear6DSpec{Float64}(pro_ip, pro_crab; dmu = (pi / 2.0, 0.0, 0.0))
proton_ip2tcca_inv = Linear6DSpec{Float64}(matrix = inv(Matrix(Linear6D(proton_ip2tcca))))
proton_tccb = ThinCrabCavitySpec{3}(pro.crab_frequency;
    strengthX = pro.crab_strength_x, strengthY = pro.crab_strength_y, phase = pro.crab_phase)
proton_tcca = ThinCrabCavitySpec{3}(pro.crab_frequency;
    strengthX = pro.crab_strength_x, strengthY = pro.crab_strength_y, phase = pro.crab_phase)
proton_one_turn = Linear6DSpec{Float64}(pro_ip, pro_ip; dmu = 2pi .* pro.tune)
proton_chrom = ChromaticityKickSpec{Float64}(; xi = pro.chromaticity, optics = pro_ip)

lb = LorentzBoostSpec(input.crossing_angle)
rlb = RevLorentzBoostSpec(input.crossing_angle)
ip = StrongStrongCollision(:ip; poisson_solver = solver)

# Output lands under result/<seed>/, named by the case — the same layout as
# the weak-strong example, so seed scans and multi-case studies never collide.
# One artifact per task: the moment probes are named VIEWS into it, placed in
# their lines; the luminosity channel comes from the collision itself.
outdir = joinpath(input.result_dir, string(input.seed))
mkpath(outdir)
artifact_path = joinpath(outdir, input.case_name * ".h5")
moment_schedule = EveryNSteps(;
    start = input.output.moment_start, step = input.output.moment_step)
electron_observer = ScheduledObserver(
    MomentObserver(; name = "electron"), moment_schedule)
proton_observer = ScheduledObserver(
    MomentObserver(; name = "proton"), moment_schedule)

# ---------------------------------------------------------------------------
# The machine description (docs/design/machine_description.md). Each ring is a
# `BeamLine` of the elements above in tracking order, its moment probe placed
# in-line where it reads; a `Lattice` adds the context the line does not carry
# (its name, its knob roots and its numeric type); the `Machine` is the
# facility's namespace of lattices by name, which the task pairs below, and
# keeps each ring's design `ReferenceParticle` as saved data (the beams carry
# the live ones). The task sees exactly the placements the bare tuples
# gave, so this layer changes neither the physics nor the runtime (the suite
# pins both).
# ---------------------------------------------------------------------------
line_ele = BeamLine("ESR",
    electron_tccb2ip_inv, electron_tccb, electron_tccb2ip, lb, ip, rlb,
    electron_ip2tcca, electron_tcca, electron_ip2tcca_inv,
    electron_one_turn, electron_chrom, electron_rad, electron_observer,
)
line_pro = BeamLine("HSR",
    proton_tccb2ip_inv, proton_tccb, proton_tccb2ip, lb, ip, rlb,
    proton_ip2tcca, proton_tcca, proton_ip2tcca_inv,
    proton_one_turn, proton_chrom, proton_observer,
)
esr = Lattice(line_ele)
hsr = Lattice(line_pro)
# Each ring's design reference, the one its beam is built on above, is saved
# data of the machine (API migration stage 4C: a lattice carries no reference;
# the beam does, and the snapshot keeps the physics context as data).
machine = Machine("EIC"; lattices = (esr, hsr),
                  data = Dict(:design_references => Dict{Symbol,Any}(:ESR => ele_ref, :HSR => pro_ref)))
println("Machine: ", machine)
# The machine's snapshot beside the artifact (docs/design/machine_description.md,
# D13): the description above as data, which `read_machine(snapshot_path)`
# rebuilds; the run artifact embeds the same text (D14, `read(out, :machine)`).
# Written once: under `:multiprocess` every rank holds the same machine and
# rank 0 writes it, as the library does for the artifact.
snapshot_path = joinpath(outdir, input.case_name * ".machine.toml")
if !(policy isa MultiProcessExecutionPolicy) || Main.MPI.Comm_rank(Main.MPI.COMM_WORLD) == 0
    write_machine(snapshot_path, machine)
end

# ---------------------------------------------------------------------------
# Build and run.
# ---------------------------------------------------------------------------
# `policy` is passed here as well as to `Beam(...)`: a task built without it
# resolves a fresh default at execute time, so any non-default execution choice
# would reach beam construction and be silently dropped for the tracking itself
# (2026-08-05_b audit, U21-17).
# The run artifact attaches at the TASK -- pair-level luminosity belongs to
# neither line -- and every product lands in the one file: the collision's
# luminosity channel, both moment views, the execution ledger.
# `RunArtifact(path; append = true)` would continue one file across
# executions and restarts instead of rewriting it per run; `capacity` is the
# one buffering knob for every producer (worthwhile on networked
# filesystems).
# The task selects its two lattices by name, in beam order: beam 1 (`beam_ele`)
# tracks :ESR and beam 2 (`beam_pro`) tracks :HSR; `machine = machine` keeps the
# machine as the task's provenance (the snapshot its run artifact embeds). The
# two bare lines spell the same tracking.
task = StrongStrongTask(machine[:ESR], machine[:HSR]; machine = machine, policy = policy,
                        artifact = RunArtifact(artifact_path;
                                               capacity = input.output.capacity))
# Each lattice carries its ring's beam as the run's default (API migration
# stage 5; `machine[:ESR] === esr`): `execute!(task)` tracks the two attached
# beams in place, slot 1 the ESR's and slot 2 the HSR's, and
# `execute!(task, beam_ele, beam_pro)` is the same call with the beams given.
esr.beam = beam_ele
hsr.beam = beam_pro
execute!(task; turns = config.turns)

stats_ele = beam_statistics(beam_ele)
stats_pro = beam_statistics(beam_pro)
println("turns = ", config.turns)
println("poisson_solver = ", nameof(typeof(solver)))
println("artifact = ", artifact_path)
println("  /luminosity/ip, /moments/electron, /moments/proton, /execution")
println("machine snapshot = ", snapshot_path)
# `beam_statistics` is a purely local reduction -- no collective, no shard
# argument -- so under `:multiprocess` it describes THIS RANK'S SHARD, not the
# beam. Labelled accordingly, because a reader comparing a divided run's rms
# against a single-process one would otherwise be comparing a shard with a beam
# and calling the difference physics.
_rms_label(name) = policy isa MultiProcessExecutionPolicy ?
    "$(name) (this rank's shard, not the whole beam)" : name
println(_rms_label("electron rms"), " = ", stats_ele.rms)
println(_rms_label("proton rms"), " = ", stats_pro.rms)
