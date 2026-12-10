# Hand MPI launch of the prepare's refusal (plan step 9 (c), item 2): a caller
# that catches the refusal and then enters a collective. Run with a project that
# has Octopus (dev'd at the tree under test), MPI and MPICH_jll:
#   jl-SM --project=<env> mpi_prepare_probe.jl <label> <timeout_s> [np...]
# Each rank's verdict comes back through its own file; a launch not done within
# the timeout is killed and recorded as HUNG.
using Octopus, MPICH_jll
label = ARGS[1]
timeout = parse(Float64, ARGS[2])
nps = length(ARGS) > 2 ? parse.(Int, ARGS[3:end]) : [2, 3]
child = joinpath(@__DIR__, "mpi_prepare_child.jl")
launcher = MPICH_jll.mpiexec()
function build_ip_file(p)
    art = RunArtifact(p)
    Octopus.prepare_run_artifact!(art, ["ip"], 0, 2; task_kind="probe")
    Octopus.commit_run_artifact!(art)
    Octopus.finalize_run_artifact!(art)
end
scenarios = [
    ("lock held by a live process, TrackingTask", "tracking", :lock),
    ("a continued file's labels refused, TrackingTask", "tracking", :labels),
    ("lock held by a live process, StrongStrongTask", "strong_strong", :lock),
]
println("probe ", label, " on ", pathof(Octopus))
for np in nps, (tag, kind, how) in scenarios
    dir = mktempdir(ENV["TMPDIR"]; cleanup=false)
    p = joinpath(dir, "a.h5")
    held = nothing
    if how === :lock
        held = Octopus._ra_create_lock(p, "probe-holder"; watcher=false)
    else
        build_ip_file(p)
    end
    cmd = `$(launcher) -n $(np) $(Base.julia_cmd()) --project=$(Base.active_project()) --startup-file=no --threads=1 $(child) $(dir) $(p) $(kind)`
    out = IOBuffer()
    proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
    t0 = time()
    while process_running(proc) && time() - t0 < timeout
        sleep(0.25)
    end
    hung = process_running(proc)
    if hung
        kill(proc, Base.SIGKILL)
        # the ranks too: every julia child of this launch
        run(ignorestatus(`pkill -9 -f $(child)`))
    end
    wait(proc)
    elapsed = round(time() - t0; digits=1)
    held === nothing || Octopus._ra_remove_lock(p, held)
    println("== np=$(np) | $(tag) | ", hung ? "HUNG (killed after $(timeout) s)" : "launch exited $(proc.exitcode) in $(elapsed) s")
    verdicts = String[]
    for r in 0:(np - 1)
        vf, af = joinpath(dir, "rank$(r).verdict"), joinpath(dir, "rank$(r).after")
        v = isfile(vf) ? read(vf, String) : "<no verdict file>"
        push!(verdicts, v)
        println("   rank $(r): verdict = ", first(v, 160), (length(v) > 160 ? "..." : ""))
        println("   rank $(r): after the collective = ", isfile(af) ? read(af, String) : "<never passed it>")
    end
    same = allequal(verdicts) && all(isfile(joinpath(dir, "rank$(r).after")) for r in 0:(np - 1))
    println("   VERDICT: ", same ? "every rank raised the same refusal and passed the collective" :
                                   "RANKS DISAGREE OR HUNG")
    if hung || !same
        println("   launcher output (last 1500 bytes): ", last(String(take!(out)), 1500))
    end
end
