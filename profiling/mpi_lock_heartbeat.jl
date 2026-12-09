#=
Opt-in harness: the run artifact lock's heartbeat watcher under MPI, measured on
the production fabric (plan step 9 (c), the owner's answer 1 of 2026-12-09).

Why. The run artifact's sidecar lock is refreshed by a small `sh` watcher the
lock's holder forks (`_ra_start_heartbeat`, src/tasks/RunArtifact.jl), so a
writer on another host can tell a live holder from a stale one. Under
`MultiProcessExecutionPolicy` no watcher is started (`heartbeat=0` on the line;
plan step 9, fix unit FX2, review lead R2-6): rank 0 would fork it from a
process whose memory the fabric may have registered, and fork safety on
Slingshot/CXI (libfabric's copy-on-write of registered pages) is untested.
This harness runs one fixed point with the watcher OFF and ON, interleaved, and
records what the owner needs to decide whether to enable it. THE DECISION TO
ENABLE IS THE OWNER'S, at a later interview; nothing here changes a default.

The switch. `Octopus._RA_MPI_HEARTBEAT[]`, an internal measurement probe (not
an option, no schema, not exported, default `false`, pinned by the suite). An
ON arm sets it, so rank 0 -- the only rank that takes the lock -- starts the
watcher exactly as a single-process run does (the same period rule, the same
`uv_unref`) with the period `OCTOPUS_HB_PERIOD`; an OFF arm is today's MPI run.

The fixed point (copied here, per the fixed-measurement-point convention of
benchmark_collide_cpu.jl and benchmark_track_cpu.jl, so a demo default cannot
move it): the weak proton beam of benchmark_track_cpu.jl (EIC, 275 GeV) through
its one-turn linear map, chromaticity, a 7-slice Gaussian strong beam at the IP
and the radiation excitation, with a run artifact attached (the lock needs one;
the strong beam's luminosity channel is recorded). Global particle count
`OCTOPUS_HB_N_MACRO` (default 262144), divided over the ranks.

Launch on Perlmutter (CPU nodes; one Julia environment that carries Octopus and
MPI.jl bound to Cray MPICH through MPIPreferences, `system` binary; the output
directory on a file system every node sees, e.g. $SCRATCH):

    salloc -N 2 -C cpu -q interactive -t 00:30:00
    export OCTOPUS_HB_OUT=$SCRATCH/octopus_hb_$SLURM_JOB_ID
    srun -N 2 -n 8 -c 32 --cpu-bind=cores \
        julia --project=<env with Octopus and MPI> --startup-file=no --threads=8 \
        profiling/mpi_lock_heartbeat.jl

(At least two nodes: the point is the fabric between them.) Locally, the same
script under the suite's launcher (MPICH_jll):

    mpiexec -n 2 julia --project=<env> --startup-file=no --threads=2 profiling/mpi_lock_heartbeat.jl

Env (all optional): OCTOPUS_HB_OUT (output directory; default
./mpi_lock_heartbeat_<job id or time>), OCTOPUS_HB_N_MACRO (262144),
OCTOPUS_HB_TURNS (turns per arm, 200), OCTOPUS_HB_PAIRS (OFF/ON pairs, 3,
ordered OFF ON, ON OFF, OFF ON, ... so neither arm always runs first),
OCTOPUS_HB_PERIOD (the watcher's period in seconds in an ON arm, 2; read as a
number of seconds, `2` or `2.0`, and refused by name unless positive, finite
and whole: the lock's period, `_RA_HEARTBEAT_PERIOD`, counts whole seconds; an
arm should last several periods: the verdict says when one was too short).

What it records. Every rank, to its own files in OCTOPUS_HB_OUT (never through
the launcher's merged stdout, which drops bytes under load:
docs/experiences.md): `rank<r>.txt` (host, pid, per arm the mode, wall time and
coordinate digest) and `rank<r>.stderr` (the process's own standard error,
redirected at the file-descriptor level before MPI starts, so libfabric's and
MPICH's warnings land there). Rank 0, per arm: the lock line's `heartbeat`, the
watcher's pid, how many times the lock's modification time advanced while the
run turned (sampled every turn by an observer on rank 0), whether the watcher
process and the lock are gone after the release; the slowest rank's wall time
per turn; whether every rank's digest equals the first arm's (the arms are the
same run: same seed, same particles, so the watcher must not move a bit). Then
`summary.txt` and the same text on stdout: one `HB-ARM` line per arm, the MPI
library version, `FI_PROVIDER` and every `FI_*`/`MPICH_*` variable, the node
list, every stderr line that names libfabric, CXI, MPICH, fork, an error or a
warning, and one `HB-VERDICT` line.

The verdict judges five criteria, each printed: (1) every ON arm
`watcher=started` with `refreshes >= 1` (about turns x turn time / period),
`watcher_after=gone lock_after=released`; (2) every OFF arm `heartbeat=0
watcher=none lock_after=released`; (3) `digests=identical` across all arms;
(4) the ON/OFF ratio of the median turn times within the run-to-run noise of
the OFF arms, |ratio - 1| <= the OFF arms' spread (max - min) / median, which
needs at least two OFF arms (OCTOPUS_HB_PAIRS >= 2); (5) no libfabric/MPICH
warning or error line in any rank's stderr. `HB-VERDICT CLEAN` when all five
hold; `NOT CLEAN` when any of them fails; `NOT JUDGED` when (1), (2), (3) and
(5) hold but (4) cannot be judged (fewer than two OFF arms, or a spread that
is not a finite number). Paste the `summary.txt` back to the owner's session.
=#
using Octopus
using MPI
using Printf

env_int(name, default) = parse(Int, get(ENV, name, string(default)))
# The watcher's period, in seconds as the header says: a number (`2`, `2.0`), refused by name unless it is
# positive, finite and whole, because the lock's period (`_RA_HEARTBEAT_PERIOD`, the `sleep` the watcher runs)
# counts whole seconds. Until review lead R1-5 it was parsed as an `Int`, so `0.5` died in `parse` on every rank.
function env_period(name, default)
    text = get(ENV, name, string(default))
    v = tryparse(Float64, text)
    (v !== nothing && isfinite(v) && v > 0 && isinteger(v)) || throw(ArgumentError(
        "$(name) = $(repr(text)): the heartbeat period must be a positive, finite, whole number of seconds " *
        "(the lock's period _RA_HEARTBEAT_PERIOD counts whole seconds); set, e.g., $(name)=2"))
    return v
end
const N_MACRO = env_int("OCTOPUS_HB_N_MACRO", 262_144)
const TURNS = env_int("OCTOPUS_HB_TURNS", 200)
const PAIRS = env_int("OCTOPUS_HB_PAIRS", 3)
const PERIOD = env_period("OCTOPUS_HB_PERIOD", 2)
const OUT = get(ENV, "OCTOPUS_HB_OUT",
                joinpath(pwd(), "mpi_lock_heartbeat_" * get(ENV, "SLURM_JOB_ID", string(round(Int, time())))))

# Each rank's standard error into a file of its own, at the descriptor level and
# BEFORE MPI starts, so the fabric's warnings at initialisation are kept too. The
# rank is read from the launcher's environment (Slurm, PMI, PMIx); a launcher
# that sets none gives a pid-named file, mapped to the rank in rank<r>.txt.
const PRE_RANK = something((get(ENV, k, nothing) for k in ("SLURM_PROCID", "PMI_RANK", "PMIX_RANK",
                                                         "OMPI_COMM_WORLD_RANK"))..., "pid" * string(getpid()))
mkpath(OUT)
const STDERR_FILE = joinpath(OUT, "rank" * PRE_RANK * ".stderr")
const STDERR_IO = open(STDERR_FILE, "w")
redirect_stderr(STDERR_IO)

MPI.Initialized() || MPI.Init(threadlevel=:funneled)
const COMM = MPI.COMM_WORLD
const RANK = MPI.Comm_rank(COMM)
const NRANKS = MPI.Comm_size(COMM)

# The fixed point (benchmark_track_cpu.jl's weak beam and strong beam).
const policy = MultiProcessExecutionPolicy()
wb = (charge = 1.0, mass = PMASS_EV, energy = 275.0e9, n_particle = 0.6881e11, cutoff = 5.0,
      sigx = 95.0e-6, sigy = 8.5e-6, sigz = 6.0e-2, sigd = 6.6e-4, beta_x = 0.8, beta_y = 0.072)
const beta_z = wb.sigz / wb.sigd
const emit = (wb.sigx^2 / wb.beta_x, wb.sigy^2 / wb.beta_y, wb.sigz * wb.sigd)
const zero4 = (0.0, 0.0, 0.0, 0.0)
make_beam() = (set_global_rng!(seed = 123456789, method = :philox);
               Beam(N_MACRO, policy, Float64; beta = (wb.beta_x, wb.beta_y, beta_z), alpha = (0.0, 0.0, 0.0),
                    emit = emit, cutoff = wb.cutoff, rng_id = 1, charge = wb.charge, mc2 = wb.mass,
                    E0 = wb.energy, npart = wb.n_particle))
one_turn = Linear6DSpec{Float64}(; beta1 = (wb.beta_x, wb.beta_y, beta_z), beta2 = (wb.beta_x, wb.beta_y, beta_z),
    alpha1 = (0.0, 0.0, 0.0), alpha2 = (0.0, 0.0, 0.0), dmu = 2pi .* (0.228, 0.210, -0.01),
    zeta1 = zero4, eta1 = zero4, R1 = zero4, zeta2 = zero4, eta2 = zero4, R2 = zero4)
chrom = ChromaticityKickSpec{Float64}(; xi = (2.0, 2.0), beta = (wb.beta_x, wb.beta_y, beta_z),
    alpha = (0.0, 0.0, 0.0), zeta = zero4, eta = zero4, R = zero4)
gsb = GaussianStrongBeamSpec{Float64}(; charge = -1.0, npart = 1.7203e11, beta = (0.55, 0.056),
    alpha = (0.0, 0.0), sigma = (95.0e-6, 8.5e-6), center = (0.0, 0.0, 0.0), angle = (0.0, 0.0, 0.0),
    curvature = (0.0, 0.0, 0.0), virtual_drift = :hirata, ns = 7, sigz = 0.7e-2, slice_method = :equal_area)
radiation = LumpedRadSpec{Float64}(; damping_turns = (1.0e100, 1.0e100, 1.0e100),
    beta = (wb.beta_x, wb.beta_y, beta_z), alpha = (0.0, 0.0, 0.0),
    emit = (wb.sigx, wb.sigy, wb.sigz) .^ 2 ./ (wb.beta_x, wb.beta_y, beta_z), zeta = zero4, eta = zero4,
    R = zero4, is_damping = false, is_excitation = true, rng_id = 2)

# Rank 0's view of the lock while the run turns: an observer, so the sample is
# taken inside the run on the rank that holds the lock, by no extra process.
struct LockSampler <: Octopus.AbstractBeamObserver
    art::RunArtifact
    line::Base.RefValue{String}
    watcher_pid::Base.RefValue{Int}
    mtimes::Vector{Float64}
end
function Octopus.observe!(o::LockSampler, ctx::Octopus.TrackingContext, rep)
    o.art.lock_line === nothing && return nothing          # every rank but 0
    if isempty(o.mtimes)
        o.line[] = o.art.lock_line
        e = Octopus._ra_held_entry(o.art.path, o.art.lock_line)
        o.watcher_pid[] = (e === nothing || e.watcher === nothing) ? 0 : Int(e.watcher_pid)
    end
    lockfile = o.art.path * ".lock"
    push!(o.mtimes, isfile(lockfile) ? mtime(lockfile) : NaN)
    return nothing
end

"""Order-sensitive bitwise digest of every coordinate of this rank's shard."""
function coordinate_digest(beam)
    h = UInt64(0)
    for a in coordinate_arrays(beam), v in a
        h = (h << 1) | (h >> 63)
        h ⊻= reinterpret(UInt64, Float64(v))
    end
    return h
end

proc_alive(pid) = pid > 0 && isdir("/proc/$(pid)")
function wait_gone(pid; within = 5.0)
    t0 = time()
    while proc_alive(pid) && time() - t0 < within
        sleep(0.05)
    end
    return !proc_alive(pid)
end

function run_arm(index, on::Bool, turns)
    Octopus._RA_MPI_HEARTBEAT[] = on
    Octopus._RA_HEARTBEAT_PERIOD[] = Int(PERIOD)
    path = joinpath(OUT, @sprintf("arm%02d_%s.h5", index, on ? "on" : "off"))
    RANK == 0 && (rm(path; force = true); rm(path * ".lock"; force = true))
    MPI.Barrier(COMM)
    beam = make_beam()
    art = RunArtifact(path)
    sampler = LockSampler(art, Ref(""), Ref(0), Float64[])
    task = TrackingTask((one_turn, chrom, gsb, radiation, ScheduledObserver(sampler)); policy = policy, artifact = art)
    MPI.Barrier(COMM)
    t0 = time()
    execute!(task, beam; turns = turns)
    wall = time() - t0
    Octopus._RA_MPI_HEARTBEAT[] = false
    digest = coordinate_digest(beam)
    pid = sampler.watcher_pid[]
    gone = pid == 0 ? true : wait_gone(pid)
    released = RANK != 0 || !isfile(path * ".lock")
    m = filter(!isnan, sampler.mtimes)
    refreshes = isempty(m) ? 0 : count(i -> m[i] > m[i - 1], 2:length(m))
    hb = something(match(r" heartbeat=(\d+)", sampler.line[]), (captures = ["?"],)).captures[1]
    wall_max = MPI.Allreduce(wall, MPI.MAX, COMM)
    digests = MPI.Allgather(digest, COMM)
    open(joinpath(OUT, "rank$(RANK).txt"), "a") do io
        @printf(io, "arm=%d mode=%s turns=%d wall_s=%.6f digest=0x%016x\n", index, on ? "on" : "off", turns, wall, digest)
    end
    return (index = index, on = on, turns = turns, hb = hb, pid = pid, refreshes = refreshes,
            samples = length(m), gone = gone, released = released, wall = wall_max, digests = digests)
end

open(joinpath(OUT, "rank$(RANK).txt"), "w") do io
    println(io, "rank=$(RANK) of $(NRANKS) host=$(gethostname()) pid=$(getpid()) pre_rank=$(PRE_RANK) " *
                "julia_threads=$(Threads.nthreads()) stderr=$(STDERR_FILE)")
end
println(stdout, "HB rank=$(RANK) of $(NRANKS) host=$(gethostname()) local_n=$(length(make_beam().rep))")

run_arm(0, false, 2)                                   # compilation, not recorded
arms = Any[]
let k = 0
    for pair in 1:PAIRS
        for on in (isodd(pair) ? (false, true) : (true, false))
            k += 1
            push!(arms, run_arm(k, on, TURNS))
        end
    end
end
Octopus._RA_MPI_HEARTBEAT[] = false
hosts = MPI.gather(gethostname(), COMM; root = 0)
flush(STDERR_IO)
MPI.Barrier(COMM)

if RANK == 0
    lines = String[]
    say(s) = (push!(lines, s); println(stdout, s))
    say("HB-HARNESS profiling/mpi_lock_heartbeat.jl  ranks=$(NRANKS) nodes=$(length(unique(hosts))) " *
        "n_macro=$(N_MACRO) turns/arm=$(TURNS) pairs=$(PAIRS) period=$(Int(PERIOD)) s out=$(OUT)")
    say("HB-ENV mpi_library: " * first(split(MPI.Get_library_version(), '\n')))
    say("HB-ENV implementation: " * string(MPI.identify_implementation()))
    say("HB-ENV FI_PROVIDER=" * get(ENV, "FI_PROVIDER", "<unset>"))
    for k in sort!([k for k in keys(ENV) if startswith(k, "FI_") || startswith(k, "MPICH_")])
        say("HB-ENV $(k)=$(ENV[k])")
    end
    say("HB-ENV SLURM_JOB_ID=" * get(ENV, "SLURM_JOB_ID", "<unset>") * " SLURM_JOB_NODELIST=" *
        get(ENV, "SLURM_JOB_NODELIST", "<unset>") * " hosts=" * join(unique(hosts), ","))
    reference = arms[1].digests
    # Criteria (1) and (2) of the header, per arm: the one predicate the HB-ARM lines and the verdict read.
    arm_ok(a) = a.on ? (a.hb == string(Int(PERIOD)) && a.pid > 0 && a.refreshes >= 1 && a.gone && a.released) :
                       (a.hb == "0" && a.pid == 0 && a.released)
    for a in arms
        per_turn = a.wall / a.turns
        expected = a.wall / PERIOD
        ok = arm_ok(a)
        note = a.on && a.refreshes == 0 && expected < 2 ? " (arm shorter than two periods: raise OCTOPUS_HB_TURNS)" : ""
        say(@sprintf("HB-ARM %2d %-3s heartbeat=%s watcher=%s refreshes=%d (about %.0f expected) watcher_after=%s lock_after=%s turn_time=%.6f s (slowest rank) digests=%s verdict=%s%s",
                     a.index, a.on ? "on" : "off", a.hb, a.pid > 0 ? "started(pid $(a.pid))" : "none", a.refreshes,
                     a.on ? expected : 0.0, a.pid > 0 ? (a.gone ? "gone" : "RUNNING") : "-",
                     a.released ? "released" : "LEFT", per_turn,
                     a.digests == reference ? "identical" : "DIFFER", ok ? "ok" : "NOT OK", note))
    end
    t_on = [a.wall / a.turns for a in arms if a.on]
    t_off = [a.wall / a.turns for a in arms if !a.on]
    median(v) = (s = sort(v); n = length(s); isodd(n) ? s[(n + 1) ÷ 2] : (s[n ÷ 2] + s[n ÷ 2 + 1]) / 2)
    ratio = median(t_on) / median(t_off)
    spread = length(t_off) > 1 ? (maximum(t_off) - minimum(t_off)) / median(t_off) : NaN
    # Criterion (4): judged only with a finite spread from at least two OFF arms; `nothing` when it cannot be.
    timing_ok = isfinite(spread) && isfinite(ratio) ? abs(ratio - 1) <= spread : nothing
    say(@sprintf("HB-TIME median turn time on=%.6f s off=%.6f s ratio on/off=%.4f; OFF arms' spread %.2f %% (%d OFF arm(s)); ",
                 median(t_on), median(t_off), ratio, 100 * spread, length(t_off)) *
        (timing_ok === nothing ? "timing NOT JUDGED: the spread needs at least two OFF arms (OCTOPUS_HB_PAIRS >= 2) " *
                                 "and a finite value" :
         timing_ok ? "|ratio - 1| within the spread" : "|ratio - 1| OUTSIDE the spread"))
    pattern = r"(?i)libfabric|\bfi_|cxi|mpich|fork|error|warn"
    flagged = String[]
    for f in sort!(filter(f -> endswith(f, ".stderr"), readdir(OUT)))
        for l in eachline(joinpath(OUT, f))
            occursin(pattern, l) && push!(flagged, "$(f): $(l)")
        end
    end
    say("HB-STDERR $(length(flagged)) flagged line(s) across the ranks' stderr files" *
        (isempty(flagged) ? "" : " (the first 20 follow)"))
    foreach(l -> say("HB-STDERR " * l), first(flagged, 20))
    # The verdict over the header's five criteria: (1)+(2) per arm, (3) digests, (4) timing, (5) stderr.
    others = all(arm_ok, arms) && all(a -> a.digests == reference, arms) && isempty(flagged)
    verdict = !others || timing_ok === false ? "NOT CLEAN" : timing_ok === nothing ? "NOT JUDGED" : "CLEAN"
    say("HB-VERDICT " * verdict * ": the watcher " *
        (all(a -> !a.on || (a.refreshes >= 1 && a.gone), arms) ? "started, refreshed and stopped in every ON arm" :
                                                                 "misbehaved in an ON arm (see HB-ARM)") *
        "; results " * (all(a -> a.digests == reference, arms) ? "bitwise identical ON and OFF" : "DIFFER") *
        @sprintf("; turn time ON/OFF %.4f", ratio) *
        (timing_ok === nothing ? " (not judged: fewer than two OFF arms, or a spread that is not finite)" :
         @sprintf(" (%s the OFF arms' spread %.2f %%)", timing_ok ? "within" : "OUTSIDE", 100 * spread)) *
        "; " * (isempty(flagged) ? "no fabric warning" : "$(length(flagged)) stderr line(s) to read") *
        ". Whether to enable the heartbeat under MPI is the owner's decision.")
    write(joinpath(OUT, "summary.txt"), join(lines, "\n") * "\n")
end
MPI.Barrier(COMM)
