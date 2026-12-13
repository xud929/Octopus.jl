# rv4_w_devpoint.jl (reviewer RV4, 2026-12-13): the Float64 w(z) at the points where rv4_w_bitwise.jl read the device
# furthest from the host (the elliptic kick's own arguments, the ring at |z| = 1, the polar grid), and the densest
# neighbourhood of the worst (a 201 x 201 patch of relative half-width 1e-3), each value's error against the 256-bit w
# for the host and the device, in eps of |w|: is the device-host distance the device's error or the host's, and does it
# exceed the docstring's "device within 5.0 eps of the 256-bit w"?
# Usage: jl --project=<tree> rv4_w_devpoint.jl
using Octopus, Printf
const O = Octopus
const CU = O.CUDA
w256(x, y) = setprecision(BigFloat, 256) do
    faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
end
err(w, r) = Float64(abs(Complex{BigFloat}(w...) - r) / abs(r) / eps(Float64))
pts = [(1.19732, 0.0264068), (0.993068, 0.117537), (0.0995563, 1.33969), (-1.81624, 0.087779)]
for (x0, y0) in pts
    patch = [(x0 * (1 + 1.0e-3 * i / 100), y0 * (1 + 1.0e-3 * j / 100)) for i in -100:100 for j in -100:100]
    host = [faddeeva_w_upper_reim(p...) for p in patch]
    dev = Array(faddeeva_w_upper_reim.(CU.CuArray(first.(patch)), CU.CuArray(last.(patch))))
    dh = [abs(complex(dev[i]...) - complex(host[i]...)) / abs(complex(host[i]...)) / eps(Float64) for i in eachindex(patch)]
    k = argmax(dh)
    r = w256(patch[k]...)
    # the device's and the host's worst error from exact over a sample of the patch (every 50th point and the argmax)
    idx = unique(vcat(1:50:length(patch), k))
    ed = maximum(i -> err(dev[i], w256(patch[i]...)), idx); eh = maximum(i -> err(host[i], w256(patch[i]...)), idx)
    @printf("patch at (%.6g, %.6g), |z| %.4g: device vs host at most %.3f eps of |w| at (%.17g, %.17g) (host %.3f, device %.3f eps from the 256-bit w there); on %d sampled points the device at most %.3f, the host %.3f\n",
            x0, y0, hypot(x0, y0), dh[k], patch[k]..., err(host[k], r), err(dev[k], r), length(idx), ed, eh)
end
