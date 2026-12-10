# R2 probe c2 (CPU, a07158e): decompose the per-window cost increase c1 measured (one-turn windows with a file
# artifact, TrackingTask on a Beam): arms (A) as is; (B) the release's bounded wait removed (`_ra_stop_watcher`
# redefined to the 362b5f2 behaviour: SIGTERM and return); (C) B plus the window's /beam_recipes write removed;
# arms interleaved (A B C A B C ...), 40 windows each per round, 3 rounds; medians.
using Octopus, Statistics
pol = CPUThreadsExecutionPolicy(threads=2)
b = Beam(64, pol; rng_id=1, emit=(1.0e-8, 1.0e-8, 1.0e-6), reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
dir = mktempdir()
const ORIG_STOP = which(Octopus._ra_stop_watcher, Tuple{Base.Process})
const ORIG_RECIPES = which(Octopus._ra_write_window_beam_recipes!, Tuple{Octopus.RunArtifact,Any,Integer})
function window_times(tag, n, t0)
    p = joinpath(dir, tag * ".h5")
    task = TrackingTask((DriftSpec(L=1.0), DriftSpec(L=0.5)); policy=pol, artifact=RunArtifact(p; append=true))
    ts = Float64[]
    for t in t0:(t0 + n - 1)
        push!(ts, 1e3 * @elapsed execute!(task, b; turns=1, start_turn=t))
    end
    return ts
end
setarm(arm) = begin
    if arm === :A
        @eval Octopus _ra_stop_watcher(proc::Base.Process; limit::Real=10.0) = _ra_stop_watcher_orig(proc; limit=limit)
        @eval Octopus _ra_write_window_beam_recipes!(art::RunArtifact, entries, first_turn::Integer) =
            _ra_write_beam_recipes!(art, entries, first_turn, "window")
    elseif arm === :B
        @eval Octopus _ra_stop_watcher(proc::Base.Process; limit::Real=10.0) = (process_running(proc) && kill(proc); true)
        @eval Octopus _ra_write_window_beam_recipes!(art::RunArtifact, entries, first_turn::Integer) =
            _ra_write_beam_recipes!(art, entries, first_turn, "window")
    else
        @eval Octopus _ra_stop_watcher(proc::Base.Process; limit::Real=10.0) = (process_running(proc) && kill(proc); true)
        @eval Octopus _ra_write_window_beam_recipes!(art::RunArtifact, entries, first_turn::Integer) = nothing
    end
end
# keep the original stop under another name
@eval Octopus function _ra_stop_watcher_orig(proc::Base.Process; limit::Real=10.0)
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
    return !process_running(proc)
end
res = Dict(a => Float64[] for a in (:A, :B, :C))
for arm in (:A, :B, :C); setarm(arm); Base.invokelatest(window_times, "warm_$(arm)", 8, 0); end
for round in 1:3, arm in (:A, :B, :C)
    setarm(arm)
    append!(res[arm], Base.invokelatest(window_times, "r$(round)_$(arm)", 40, 0)[3:end])
end
for arm in (:A, :B, :C)
    q = quantile(res[arm], [0.25, 0.5, 0.75])
    println("C2 arm $(arm): window ms q25=$(round(q[1]; digits=2)) median=$(round(q[2]; digits=2)) q75=$(round(q[3]; digits=2)) (n=$(length(res[arm])))")
end
# the stop itself, 20 start/stop pairs of the real watcher
lockfile = joinpath(dir, "x.lock"); write(lockfile, "line\n")
stops = Float64[]
for i in 1:20
    pr = Octopus._ra_start_heartbeat(lockfile, "line", 60)
    sleep(0.05)
    push!(stops, 1e3 * @elapsed Octopus._ra_stop_watcher_orig(pr))
end
println("C2 _ra_stop_watcher (the batch's bounded wait): median $(round(median(stops); digits=2)) ms, min $(round(minimum(stops); digits=2)), max $(round(maximum(stops); digits=2))")
