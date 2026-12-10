# R2: `_wait_or_kill` where the launcher has exited and an orphaned descendant (own session) holds the output.
using Octopus
out = IOBuffer()
marker = "r2held$(getpid())"
proc = run(pipeline(`sh -c "setsid sh -c 'exec -a $(marker) sleep 300' & echo launched; exit 0"`; stdout=out, stderr=out); wait=false)
sleep(1.0)
println("launcher running after 1 s: ", process_running(proc))
t = time()
w = Octopus._wait_or_kill(proc, 2.0; grace=3.0)
println("returned after ", round(time() - t; digits=2), " s: ", w)
left = readchomp(ignorestatus(`pgrep -f $(marker)`))
println("holder still alive after the wait: ", isempty(left) ? "no" : "yes, pid(s) " * replace(left, '\n' => ' '))
isempty(left) || foreach(p -> run(ignorestatus(`kill -9 $p`)), split(left))
sleep(0.5)
println("after cleanup: ", isempty(readchomp(ignorestatus(`pgrep -f $(marker)`))) ? "gone" : "STILL THERE")
