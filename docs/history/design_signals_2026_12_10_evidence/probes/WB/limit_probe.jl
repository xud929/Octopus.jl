# The b0 -> 0 seam: `_lattice_bend` at b0 = 1e-12 (base kernel and the tree's) against the drift `_body_step`
# takes at b0 = 0 (`_lattice_drift(Val(h != 0), h, ...)`), for the same particles: the jump in z minus the
# exact jump (both at 256 bits), in ulps of z's scale; and every coordinate's jump.
include(joinpath(@__DIR__, "base_bend.jl"))
using Printf
setprecision(BigFloat, 256)
const N = 2000
cols(T) = [T.(collect(a)) for a in O.coordinate_arrays(O._contract_default_initial_rep(N, T))]
drift(h, L, v) = iszero(h) ? O._lattice_drift(Val(false), h, L, v...) : O._lattice_drift(Val(true), h, L, v...)
for T in (Float64, Float32)
    println("== ", T)
    for (h, L) in ((0.0, 0.5), (2.0e-5, 0.5), (0.18, 1.1), (0.3, 2.0)), b0 in (1.0e-12, 1.0e-9)
        h, b0, L = T(h), T(b0), T(L)
        u = cols(T)
        wb = 0.0; wn = 0.0; sc = 0.0; ex = 0.0
        jb = zeros(6); jn = zeros(6)
        for i in 1:N
            v = ntuple(k -> u[k][i], 6)
            dr = drift(h, L, v); drb = drift(big(h), big(L), big.(v))
            rb = O._lattice_bend(big(h), big(b0), big(L), big.(v)...)
            exact = rb[5] - drb[5]
            sc = max(sc, Float64(abs(rb[5]))); ex = max(ex, Float64(abs(exact)))
            ob = O._lattice_bend_base(h, b0, L, v...); on = O._lattice_bend(h, b0, L, v...)
            wb = max(wb, Float64(abs((big(ob[5]) - big(dr[5])) - exact)))
            wn = max(wn, Float64(abs((big(on[5]) - big(dr[5])) - exact)))
        end
        @printf("h %-7.3g b0 %-7.3g L %-4.2g  z jump minus exact jump, ulps of z scale: base %10.4g  tree %8.4g  (exact jump <= %.3g, z scale %.3g)\n",
                h, b0, L, wb / eps(T(sc)), wn / eps(T(sc)), ex, sc)
    end
end
