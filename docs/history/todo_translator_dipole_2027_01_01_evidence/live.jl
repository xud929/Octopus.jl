# Run with julia --startup-file=no --threads=4 --project=. on a CUDA host.
# Compare each arm with the reader's verified 256-bit run, and both arms
# with one another. Every coordinate must be judged at all three turns.
using CUDA
include("cases.jl")
@assert CUDA.functional()
println(stderr, "Julia ", VERSION, ", threads ", Threads.nthreads(), ", CUDA.jl ", pkgversion(CUDA),
        ", device ", CUDA.name(CUDA.device()), ", RNG ", O._cross_backend_point_rng())
const gpu = O._contract_policy(O.CUDABackend)
println(tsv("precision", "order", "h", "b0", "step", "min_alive", "cells", "max_cpu", "max_cuda", "max_gap"))
sweep() do r
    a = O._rounding_read(string(key(r)), r.element, r.T; turns=3, n=400, cuda=gpu)
    v = O._rounding_verdict(a)
    v.green || error(join(v.reasons, "\n"))
    @assert a.verified && a.reference == :big256 && isempty(a.named)
    @assert isnothing(a.declared) && isempty(a.members)
    @assert a.judged_turns == [1,2,3] && all(t -> a.alive[t] == 400, 1:3)
    @assert length(a.rows) == 18
    @assert Set((x.t, x.c) for x in a.rows) == Set(Iterators.product(1:3, (:x,:px,:y,:py,:z,:pz)))
    @assert all(x -> all(isfinite, (x.d_cpu, x.d_cuda, x.cc)), a.rows)
    println(tsv(key(r)..., minimum(values(a.alive)), length(a.rows),
                maximum(x -> x.d_cpu, a.rows), maximum(x -> x.d_cuda, a.rows), maximum(x -> x.cc, a.rows)))
    flush(stdout)
end
