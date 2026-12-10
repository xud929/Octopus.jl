# Probe child 2: rank 0 blocks in MPI.Barrier; every other rank compiles without end (a peer still compiling
# when the watchdog's SIGTERM arrives), its main thread mostly inside the JIT.
using MPI
MPI.Init()
comm = MPI.COMM_WORLD
r = MPI.Comm_rank(comm)
dir = ARGS[1]
write(joinpath(dir, "rank$(r).pid"), string(getpid()))
println("rank $(r) pid $(getpid())")
flush(stdout)
if r == 0
    MPI.Barrier(comm)
else
    i = 0
    while true
        global i += 1
        name = Symbol("f_", i)
        body = Expr(:block, (:(x = sin(x) * $(k) + cos(x)^2 / (1 + x * x) + exp(-abs(x))) for k in 1:200)...)
        @eval $(name)(x) = ($(body); x)
        Base.invokelatest(getfield(Main, name), 0.5)
    end
end
println("rank $(r) passed")
