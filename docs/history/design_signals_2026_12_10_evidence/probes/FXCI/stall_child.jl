# Probe child: rank 0 blocks in MPI.Barrier while rank 1 sleeps (a peer still compiling).
using MPI
MPI.Init()
comm = MPI.COMM_WORLD
r = MPI.Comm_rank(comm)
dir = ARGS[1]
write(joinpath(dir, "rank$(r).pid"), string(getpid()))
println("rank $(r) pid $(getpid()) sid $(ccall(:getsid, Cint, (Cint,), 0)) pgid $(ccall(:getpgrp, Cint, ())) ppid $(ccall(:getppid, Cint, ()))")
flush(stdout)
if r == 0
    MPI.Barrier(comm)          # blocks: rank 1 never arrives
else
    sleep(10^6)
end
println("rank $(r) passed")
