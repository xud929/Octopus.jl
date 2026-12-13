# w_device64.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13): the Float64 w(z) the CUDA
# kernel evaluates (`faddeeva_w_upper_reim` broadcast on CuArrays: the fraction's loop and the Weideman form compiled
# as device code) against the host's, in eps of |w|, and both against the 256-bit w: (1) the suite's grid (181 log
# radii in [0.1, 3e4] x 61 angles, testset "The Faddeeva function both backends evaluate ...", block (2c)); (2) the
# zone 20 <= |z| < 160 (20000 random points); (3) the device code has no dynamic call (its PTX holds no call to the
# runtime's dynamic dispatch, `jl_apply_generic`, nor `jl_invoke`).
# Usage: run_logged.sh <log> --threads=8 w_device64.jl
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
setprecision(BigFloat, 256)
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
rel(w, e) = Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - e) / abs(e)) / eps(Float64)
function compare(label, pts)
    dev = Array(faddeeva_w_upper_reim.(CU.CuArray(first.(pts)), CU.CuArray(last.(pts))))
    host = [faddeeva_w_upper_reim(p...) for p in pts]
    dh = [abs(complex(dev[i]...) - complex(host[i]...)) / abs(complex(host[i]...)) / eps(Float64) for i in eachindex(pts)]
    ed = zeros(length(pts)); eh = zeros(length(pts))
    Threads.@threads for i in eachindex(pts)
        e = wex(pts[i]...)
        ed[i] = rel(dev[i], e); eh[i] = rel(host[i], e)
    end
    j = argmax(dh)
    @printf("%-40s %6d points: device against host worst %.3f eps at (%.6g, %.6g), %d points differ; host from exact worst %.3f, device %.3f\n",
            label, length(pts), dh[j], pts[j]..., count(i -> dev[i] !== host[i], eachindex(pts)), maximum(eh), maximum(ed))
end
grid = [(r * cos(t), r * sin(t)) for r in 10.0 .^ range(-1, log10(3.0e4); length=181) for t in range(0, pi / 2; length=61)]
compare("the suite's grid", grid)
rng = Random.Xoshiro(20261213)
zone = [(r * cos(t), r * sin(t)) for (r, t) in ((10.0^(log10(20.0) + rand(rng) * log10(8.0)), rand(rng) * pi / 2) for _ in 1:20000)]
compare("the zone 20 <= |z| < 160", zone)
ptx = sprint(io -> CU.code_ptx(io, (o, a, b) -> (@inbounds o[1] = faddeeva_w_upper_reim(a[1], b[1]); nothing),
                               Tuple{CU.CuDeviceVector{Tuple{Float64,Float64},1},CU.CuDeviceVector{Float64,1},CU.CuDeviceVector{Float64,1}}))
println("device code: ", count(==('\n'), ptx), " PTX lines; jl_apply_generic ", occursin("jl_apply_generic", ptx),
        ", jl_invoke ", occursin("jl_invoke", ptx), ", fma.rn.f64 ", count("fma.rn.f64", ptx), ", div.rn.f64 ", count("div.rn.f64", ptx))
