# Probe parent: the suite's CURRENT watchdog pattern (Timer(bound) -> kill(proc), SIGTERM by default) around an
# MPICH launch whose ranks block; ARGS: mode (sigterm | sigkill), bound seconds, outer seconds.
using MPI
mode, bound, outer = ARGS[1], parse(Float64, ARGS[2]), parse(Float64, ARGS[3])
childname = length(ARGS) >= 4 ? ARGS[4] : "stall_child.jl"
nranks = length(ARGS) >= 5 ? parse(Int, ARGS[5]) : 2
sig = mode == "sigkill" ? Base.SIGKILL : Base.SIGTERM
dir = mktempdir()
child = joinpath(@__DIR__, childname)
cmd = `$(MPI.mpiexec()) -n $(nranks) $(Base.julia_cmd()) --startup-file=no --threads=2 $(child) $(dir)`
out = IOBuffer()
t0 = time()
proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
mpid = getpid(proc)
println("mpiexec pid $(mpid), sid $(ccall(:getsid, Cint, (Cint,), mpid)), mode $(mode), bound $(bound) s")
fired = Ref(NaN)
exited_at = Ref(NaN)
watchdog = Timer(bound) do _
    fired[] = time() - t0
    process_running(proc) && kill(proc, sig)
end
returned = Ref(NaN)
waiter = @async (wait(proc); returned[] = time() - t0)
exiter = @async (wait(proc, false); exited_at[] = time() - t0)   # the exit alone, not the output copy
# the tree under mpiexec, by ppid, taken now (descendants re-parent once mpiexec dies)
function tree(root)
    kids = Dict{Int,Vector{Int}}()
    for d in readdir("/proc")
        all(isdigit, d) || continue
        s = try read("/proc/$d/stat", String) catch; continue end
        f = split(s[findlast(')', s)+2:end])
        push!(get!(kids, parse(Int, f[2]), Int[]), parse(Int, d))
    end
    out = Int[]; todo = [root]
    while !isempty(todo); p = pop!(todo); for c in get(kids, p, Int[]); push!(out, c); push!(todo, c); end; end
    out
end
procinfo(p) = isdir("/proc/$p") ? try
    st = Dict(split(l, ':'; limit=2)[1] => strip(split(l, ':'; limit=2)[2]) for l in readlines("/proc/$p/status") if occursin(':', l))
    wch = try read("/proc/$p/wchan", String) catch; "?" end
    cmdl = replace(try read("/proc/$p/cmdline", String) catch; "" end, '\0' => ' ')
    stat = read("/proc/$p/stat", String); f = split(stat[findlast(')', stat)+2:end])
    string(p, " state=", st["State"], " ppid=", f[2], " pgid=", f[3], " sid=", f[4], " wchan=", wch,
           " SigPnd=", st["SigPnd"], " ShdPnd=", st["ShdPnd"], " SigBlk=", st["SigBlk"], " SigIgn=", st["SigIgn"],
           " SigCgt=", st["SigCgt"], " threads=", st["Threads"], " cmd=", last(first(cmdl, 300), 90))
catch err
    string(p, " (read failed: ", err, ")")
end : string(p, " gone")
sleep(min(bound - 2, 15))
desc = tree(mpid)
println("descendants of mpiexec before the bound: ", desc)
foreach(p -> println("  ", procinfo(p)), desc)
reported = false
while time() - t0 < outer && isnan(returned[])
    sleep(0.5)
    if !reported && time() - t0 > bound + 15
        global reported = true
        println("at ", round(time() - t0; digits=1), " s: watchdog fired at ", round(fired[]; digits=1),
                " s; mpiexec running = ", process_running(proc), " (exit seen at ", exited_at[], " s)",
                "; wait(proc) returned = ", !isnan(returned[]))
        foreach(p -> println("  ", procinfo(p)), vcat(mpid, desc))
        for p in desc   # per-thread state of each surviving rank
            isdir("/proc/$p/task") || continue
            occursin("julia", try read("/proc/$p/cmdline", String) catch; "" end) || continue
            print("    threads of $p:")
            for t in readdir("/proc/$p/task")
                wch = try read("/proc/$p/task/$t/wchan", String) catch; "?" end
                s = try read("/proc/$p/task/$t/stat", String) catch; "" end
                stt = isempty(s) ? "?" : split(s[findlast(')', s)+2:end])[1]
                nm = try strip(read("/proc/$p/task/$t/comm", String)) catch; "?" end
                print(" [$t $nm $stt $wch]")
            end
            println()
        end
    end
end
println("RESULT mode=", mode, " bound=", bound, " fired=", round(fired[]; digits=1),
        " mpiexec_exit_seen=", isnan(exited_at[]) ? "NO" : string(round(exited_at[]; digits=1), " s"),
        " wait_returned=", isnan(returned[]) ? "NO within $(outer) s" : string(round(returned[]; digits=1), " s"),
        " mpiexec_running=", process_running(proc), " exitcode=", proc.exitcode, " termsignal=", proc.termsignal)
println("left after the outer bound: ")
foreach(p -> isdir("/proc/$p") && println("  ", procinfo(p)), desc)
# clean up: SIGKILL everything left, then confirm the wait returns
for p in vcat(mpid, desc); isdir("/proc/$p") && ccall(:kill, Cint, (Cint, Cint), p, 9); end
t1 = time()
while isnan(returned[]) && time() - t1 < 30; sleep(0.1); end
sleep(1)
println("after SIGKILL to every one left: wait returned = ", !isnan(returned[]), " after ", round(time() - t1; digits=2),
        " s; still present: ", [procinfo(p) for p in desc if isdir("/proc/$p")])
println("--- captured output (last 3000) ---"); println(last(String(take!(out)), 3000))
close(watchdog)
