# The new bounded wait on an MPICH launch whose rank 0 blocks in a Barrier while ranks 1..3 compile without end:
# back at the bound, the launcher, its proxy and every rank gone.
using MPI, Octopus
dir = mktempdir()
child = joinpath(@__DIR__, "stall_child2.jl")
cmd = `$(MPI.mpiexec()) -n 4 $(Base.julia_cmd()) --startup-file=no --threads=2 $(child) $(dir)`
out = IOBuffer()
proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
root = getpid(proc)
sleep(15)
tree = Octopus._process_descendants(root)
println("tree before the bound: launcher ", root, " + ", tree)
w = Octopus._wait_or_kill(proc, 20.0)
println("bounded wait: ", (; w.ok, w.killed, w.ended, seconds=round(w.seconds; digits=2), w.stopped), " ", w.message)
sleep(2)
println("left after 2 s: ", [p for p in vcat(root, tree) if isdir("/proc/$p")])
