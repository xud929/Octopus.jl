# FX2, review lead R2-4: the fixed cost of a one-turn window with a file artifact, before (A: a07158e's release,
# which polls for the watcher's exit in sleep(0.002) steps, and its window /beam_recipes write, which flushes on its
# own) and after (B: this tree, the release waiting on the watcher's exit notification raced with a timer; the window's
# recipe rows flushed by the commit's flush). One process, the arms switched by @eval-redefining the two Octopus
# methods (docs: the GPU kernel probe technique), interleaved A B A B ..., ROUNDS pairs; per arm and round: WINDOWS
# one-turn windows of a TrackingTask (a Beam, 64 particles) and of a StrongStrongTask (Gaussian), medians; and 20
# start/stop pairs of the real watcher. Then the bitwise check: 6 windows of each kind under each arm from the same
# seeds and beams, the beams' coordinates and the artifacts' data compared.
# usage: c3_window_cost_ab.jl <rounds> <windows>
using Octopus, Statistics
const O = Octopus
const HDF5 = O.HDF5
rounds, nwin = parse(Int, ARGS[1]), parse(Int, ARGS[2])
pol = CPUThreadsExecutionPolicy(threads=2)
mkb(id) = Beam(64, pol; rng_id=id, emit=(1.0e-8, 1.0e-8, 1.0e-6), reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
sl = LongitudinalSlicing(; method=:normal_quantile, nslices=3, center_position=:centroid)
ss() = (StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(; slicing=sl)), DriftSpec(L=1.0))
trk() = (DriftSpec(L=1.0), DriftSpec(L=0.5))
dir = mktempdir()
# Arm A's bodies, a07158e's, verbatim.
@eval O function _ra_stop_watcher_A(proc::Base.Process; limit::Real=10.0)
    process_running(proc) || return true
    kill(proc)
    t0 = time()
    while process_running(proc) && time() - t0 < limit
        sleep(0.002)
    end
    process_running(proc) || return true
    kill(proc, Base.SIGKILL)
    t1 = time()
    while process_running(proc) && time() - t1 < 1.0
        sleep(0.002)
    end
    process_running(proc) || return true
    return false
end
# Arm B's stop, this tree's, kept under a name of its own before the switch redefines `_ra_stop_watcher`.
@eval O function _ra_stop_watcher_B(proc::Base.Process; limit::Real=10.0)
    process_running(proc) || return true
    kill(proc)
    _ra_await_watcher(proc, limit) && return true
    kill(proc, Base.SIGKILL)
    _ra_await_watcher(proc, 1.0) && return true
    return false
end
function setarm(arm)
    if arm === :A
        @eval O _ra_stop_watcher(proc::Base.Process; limit::Real=10.0) = _ra_stop_watcher_A(proc; limit=limit)
        @eval O _ra_write_window_beam_recipes!(art::RunArtifact, entries, first_turn::Integer) =
            _ra_write_beam_recipes!(art, entries, first_turn, "window"; flush=true)
    else
        @eval O _ra_stop_watcher(proc::Base.Process; limit::Real=10.0) = _ra_stop_watcher_B(proc; limit=limit)
        @eval O _ra_write_window_beam_recipes!(art::RunArtifact, entries, first_turn::Integer) =
            _ra_write_beam_recipes!(art, entries, first_turn, "window"; flush=false)
    end
end
function windows(kind, tag, n, b1, b2)
    p = joinpath(dir, "$(tag).h5")
    task = kind === :trk ? TrackingTask(trk(); policy=pol, artifact=RunArtifact(p; append=true)) :
                           StrongStrongTask(ss(), ss(); policy=pol, artifact=RunArtifact(p; append=true))
    ts = Float64[]
    for t in 0:(n - 1)
        GC.gc(false)
        push!(ts, 1e3 * @elapsed(kind === :trk ? execute!(task, b1; turns=1, start_turn=t) :
                                                 execute!(task, b1, b2; turns=1, start_turn=t)))
    end
    return ts, p
end
function stops()
    lockfile = joinpath(dir, "x.lock")
    write(lockfile, "line\n")
    ts = Float64[]
    for i in 1:20
        pr = O._ra_start_heartbeat(lockfile, "line", 60)
        sleep(0.03)
        push!(ts, 1e3 * @elapsed O._ra_stop_watcher(pr))
        process_running(pr) && error("watcher left running")
    end
    return ts
end
b1, b2 = mkb(1), mkb(2)
for arm in (:A, :B)
    setarm(arm)
    Base.invokelatest(windows, :trk, "warm_trk_$(arm)", 8, b1, b2)
    Base.invokelatest(windows, :ss, "warm_ss_$(arm)", 8, b1, b2)
    Base.invokelatest(stops)
end
res = Dict((arm, k) => Float64[] for arm in (:A, :B), k in (:trk, :ss, :stop))
println("C3 load before: ", read("/proc/loadavg", String))
for r in 1:rounds, arm in (:A, :B)
    setarm(arm)
    for k in (:trk, :ss)
        ts, _ = Base.invokelatest(windows, k, "r$(r)_$(k)_$(arm)", nwin, b1, b2)
        push!(res[(arm, k)], median(ts[3:end]))
    end
    push!(res[(arm, :stop)], median(Base.invokelatest(stops)))
end
println("C3 load after: ", read("/proc/loadavg", String))
for k in (:trk, :ss, :stop), arm in (:A, :B)
    v = res[(arm, k)]
    println("C3 $(k) arm $(arm): per-round medians ms ", round.(v; digits=2), " -> median $(round(median(v); digits=2)), min ",
            round(minimum(v); digits=2), ", max ", round(maximum(v); digits=2))
end
for k in (:trk, :ss, :stop)
    d = res[(:A, k)] .- res[(:B, k)]
    println("C3 $(k): paired A - B per round ms ", round.(d; digits=2), " -> median $(round(median(d); digits=2))")
end
# The bitwise check: the same windows under each arm from the same beams.
function digest(kind, arm)
    setarm(arm)
    set_global_rng!(seed=11, method=:philox)
    c1, c2 = mkb(101), mkb(102)
    _, p = Base.invokelatest(windows, kind, "bit_$(kind)_$(arm)", 6, c1, c2)
    coords = [[copy(getfield(c.rep, k)) for k in fieldnames(typeof(c.rep)) if getfield(c.rep, k) isa AbstractArray] for c in (c1, c2)]
    data = HDF5.h5open(p, "r") do f
        lum = haskey(f["luminosity"], "ip") ? (read(f["luminosity/ip/turns"]), read(f["luminosity/ip/values"])) : nothing
        (lum, read(f["execution/start_turn"]), read(f["execution/turns"]), read(f["beam_recipes/recipe_sha256"]),
         read(f["beam_recipes/turn"]), read(f["beam_references/slot"]))
    end
    return coords, data
end
for kind in (:trk, :ss)
    a, b = digest(kind, :A), digest(kind, :B)
    println("C3 bitwise $(kind): coordinates identical ", a[1] == b[1], ", artifact data identical ", a[2] == b[2])
end
