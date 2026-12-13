# w_origin_kernels.jl (unit W, 2026-12-13): the near-origin candidate w_origin.jl measured ("onepu": the Maclaurin
# series as 1 + u) and Weideman's N = 40 form exactly as src/math/SpecialMath.jl evaluates it (the base's evaluation at
# |z| < 0.5), for comparisons on the tree. Included by w_series_check.jl and w_wide_rows.jl.
@inline function onepu(zr::Float64, zi::Float64, c::NTuple{N,Float64}) where {N}
    ar = -zi; ai = zr
    qr = c[1]; qi = 0.0
    @inbounds for k in 2:N
        qr, qi = fma(qr, ar, fma(-qi, ai, c[k])), fma(qr, ai, qi * ar)
    end
    t = qi * ai
    return 1.0 + fma(qr, ar, -t), fma(qr, ai, qi * ar)
end
@inline function weideman(zr::Float64, zi::Float64)
    O = Octopus
    L = O.FADDEEVA_WEIDEMAN_L
    denr = L + zi; deni = -zr
    zrZ, ziZ = O._cdiv_reim(L - zi, zr, denr, deni)
    pr = 0.0; pim = 0.0
    for c in O.FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, c)), fma(pr, ziZ, pim * zrZ)
    end
    den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
    tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = O._cdiv_reim(O.FADDEEVA_WEIDEMAN_INVSQRTPI, 0.0, denr, deni)
    return tr + ir, ti + ii
end
