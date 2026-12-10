# One body step of `_lattice_bend` (base) and the prototype against the base kernel at 256 bits:
# z's distance in ulps of z's scale (max |z_big| over the particles) and of max(|z|, |E|), per precision.
include(joinpath(@__DIR__, "proto.jl"))
using Printf
setprecision(BigFloat, 256)
const N = parse(Int, get(ENV, "WB_N", "2000"))
base64 = O._contract_default_initial_rep(N, Float64)
cols(T) = [T.(collect(a)) for a in O.coordinate_arrays(O._contract_default_initial_rep(N, T))]

function dist(f, h, b0, L, ::Type{T}) where {T}
    u = cols(T)
    n = length(u[1])
    zr = Vector{BigFloat}(undef, n); zo = Vector{T}(undef, n); zn = Vector{T}(undef, n)
    Er = Vector{BigFloat}(undef, n)
    other = 0.0
    for i in 1:n
        v = ntuple(k -> u[k][i], 6)
        rb = O._lattice_bend(big(h), big(b0), big(L), big.(v)...)
        ro = O._lattice_bend(h, b0, L, v...)
        rn = f(h, b0, L, v...)
        zr[i] = rb[5]; zo[i] = ro[5]; zn[i] = rn[5]; Er[i] = big(v[5]) - rb[5]
        for k in (1, 2, 3, 4, 6)
            ro[k] === rn[k] || (other = max(other, 1.0))
        end
    end
    sc = Float64(maximum(abs, zr)); se = max(sc, Float64(maximum(abs, Er)))
    do_ = Float64(maximum(abs.(big.(zo) .- zr))); dn = Float64(maximum(abs.(big.(zn) .- zr)))
    return do_ / eps(T(sc)), dn / eps(T(sc)), other, sc, Float64(maximum(abs, Er))
end

cases = [
    ("sector 1e-3 L0.5", 1e-3/0.5, 1e-3/0.5, 0.5), ("sector 1e-5 L0.5", 1e-5/0.5, 1e-5/0.5, 0.5),
    ("sector 1e-7 L0.5", 1e-7/0.5, 1e-7/0.5, 0.5), ("sector 1e-9 L0.5", 1e-9/0.5, 1e-9/0.5, 0.5),
    ("sector 1e-12 L0.5", 1e-12/0.5, 1e-12/0.5, 0.5), ("sector 0.1 L0.5", 0.1/0.5, 0.1/0.5, 0.5),
    ("sector 1e-5 L2", 1e-5/2, 1e-5/2, 2.0), ("sector 1e-9 L2", 1e-9/2, 1e-9/2, 2.0), ("sector 0.1 L2", 0.05, 0.05, 2.0),
    ("sector 0.6 L2 (h=0.3)", 0.3, 0.3, 2.0), ("sector 1.2 L1", 1.2, 1.2, 1.0),
    ("straight b0 1e-5", 0.0, 2e-5, 0.5), ("straight b0 1e-9", 0.0, 2e-9, 0.5), ("straight b0 0.1", 0.0, 0.1, 2.0),
    ("straight b0 0.3 L2", 0.0, 0.3, 2.0),
    ("h 2e-5 b0 1.1e-5 (dep)", 2e-5, 1.1e-5, 0.5), ("h 2e-5 b0 0.9e-5 (cd)", 2e-5, 0.9e-5, 0.5),
    ("h 2e-5 b0 1e-12 (cd)", 2e-5, 1e-12, 0.5), ("h 2e-5 b0 4e-5 (2h)", 2e-5, 4e-5, 0.5),
    ("h 0.3 b0 0.16 (dep)", 0.3, 0.16, 2.0), ("h 0.3 b0 0.14 (cd)", 0.3, 0.14, 2.0), ("h 0.3 b0 1e-12 (cd)", 0.3, 1e-12, 2.0),
    ("h 0.3 b0 0.6 (2h) L2", 0.3, 0.6, 2.0), ("h 0.3 b0 0.6 (2h) L0.5", 0.3, 0.6, 0.5), ("h 0.3 b0 -0.3 L1", 0.3, -0.3, 1.0),
    ("h 1e-9 b0 3e-9 (dep)", 1e-9, 3e-9, 0.5),
]
for T in (Float64, Float32)
    println("== ", T, "  (z from 256 bits, ulps of z's scale: base, new; other coordinates bitwise?; z scale; max |E|)")
    for (lab, h, b0, L) in cases
        O.DXNMODE[] = 0
        a, b, oth, sc, se = dist(O._lattice_bend_wb, T(h), T(b0), T(L), T)
        O.DXNMODE[] = 1
        a2, b2, oth2, _, _ = dist(O._lattice_bend_wb, T(h), T(b0), T(L), T)
        @printf("%-26s base %10.3g  new %8.3g  new(dxn) %8.3g %s  zscale %.3g  E %.3g\n", lab, a, b, b2, oth + oth2 == 0 ? "xpxypy bitwise" : "OTHER MOVED", sc, se)
    end
end
