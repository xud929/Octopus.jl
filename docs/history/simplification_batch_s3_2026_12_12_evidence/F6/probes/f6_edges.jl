# Unit F6 (2026-12-12), PROBE ONLY: the Float32 method at non-finite and extreme arguments against the Float64
# evaluation rounded (the base's Float32 method).
# Run: numactl --cpunodebind=0 --membind=0 jl-F6 --project=. --threads=1 f6_edges.jl
using Octopus
for z in ((Inf32, 0f0), (Inf32, 1f0), (0f0, Inf32), (Inf32, Inf32), (NaN32, 1f0), (1f0, NaN32), (3.4f38, 0f0),
          (3.4f38, 3.4f38), (floatmax(Float32), floatmax(Float32)), (5f18, 1f0), (-3f0, 1f0), (0f0, 0f0))
    println(z, " Float32 method: ", faddeeva_w_upper_reim(z...), "   Float64 evaluation rounded: ",
            map(Float32, faddeeva_w_upper_reim(Float64.(z)...)))
end
