# Device memory over many turns at the point of the record. ARGS: solver precision, mesh, turns of each block...
include("common.jl")
const TT = ARGS[1] == "Float64" ? Float64 : Float32
header()
smi() = filter(l -> startswith(l, string(getpid())), split(read(`nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader`, String), "\n"))
c = context(TT; grid=parse(Int, ARGS[2]))
done = 0
for n in parse.(Int, ARGS[3:end])
    g = Base.gc_num().pause
    w = @elapsed execute!(c.task, c.bs...; turns=n); global done += n
    @printf("pool\t%s\t%s\tturn %d\tms per turn %.1f\tcollections per turn %.2f\treserved MiB %d\tused MiB %d\tprocess %s\n", TT, ARGS[2], done, 1e3w / n,
            (Base.gc_num().pause - g) / n, CUDA.cached_memory() >> 20, CUDA.used_memory() >> 20, join(smi(), ";")); flush(stdout)
end
GC.gc(); CUDA.reclaim()
@printf("after a full collection\treserved MiB %d\tused MiB %d\n", CUDA.cached_memory() >> 20, CUDA.used_memory() >> 20)
