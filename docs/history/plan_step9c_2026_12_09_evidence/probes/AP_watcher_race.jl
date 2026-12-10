# How often does a SIGTERM shortly after the watcher's start orphan its `sleep`? (run on 362b5f2 and the fix)
using Octopus
const O = Octopus
dir = mktempdir()
lock = joinpath(dir, "x.h5.lock")
line = "host=$(gethostname()) pid=$(getpid()) probe"
write(lock, line * "\n")
start = something(O._ra_proc_start(getpid()), "none")
period = 37
orphans() = filter(split(readchomp(ignorestatus(`ps -eo pid,ppid,pgid,args`)), '\n')) do l
    f = split(l); length(f) >= 5 && f[4] == "sleep" && f[5] == string(period) && f[3] == string(getpgrp())
end
getpgrp() = ccall(:getpgrp, Cint, ())
n = parse(Int, get(ARGS, 1, "200"))
for i in 1:n
    w = run(pipeline(`sh -c $(O._RA_HEARTBEAT_SCRIPT) octopus-lock-heartbeat $(lock) $(getpid()) $(period) $(line) $(start)`;
                     stdin=devnull, stdout=devnull, stderr=devnull); wait=false)
    Libc.systemsleep(rand() * 0.02)
    kill(w)
    wait(w)
end
sleep(0.5)
o = orphans()
println("trials $(n): orphaned `sleep $(period)` in this process group: $(length(o))")
foreach(println, o)
for l in o
    run(ignorestatus(`kill $(split(l)[1])`))
end
