# Does a Julia Timer (or a task sleeping on a spawned thread) fire while the main task spins without yielding?
ticks = Threads.Atomic{Int}(0)
t0 = time()
tm = Timer(_ -> Threads.atomic_add!(ticks, 1), 1.0; interval = 1.0)
spawned = Threads.Atomic{Int}(0)
Threads.@spawn while true; sleep(1.0); Threads.atomic_add!(spawned, 1); end
function spin(sec)
    s = 0.0; t = time()
    while time() - t < sec
        for i in 1:10^6; s += sin(i * 1e-9); end
    end
    s
end
spin(10.0)
println("threads=", Threads.nthreads(), " after a 10 s non-yielding spin: Timer ticks=", ticks[], " spawned-task ticks=", spawned[])
ticks[] = 0; spawned[] = 0
Threads.@threads for k in 1:Threads.nthreads(); spin(10.0); end
println("threads=", Threads.nthreads(), " after a 10 s @threads region: Timer ticks=", ticks[], " spawned-task ticks=", spawned[])
ticks[] = 0; spawned[] = 0
sleep(3.0)
println("after a 3 s sleep: Timer ticks=", ticks[], " spawned-task ticks=", spawned[])
close(tm); exit(0)
