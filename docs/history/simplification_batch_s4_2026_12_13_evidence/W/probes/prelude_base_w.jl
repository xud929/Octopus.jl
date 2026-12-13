# prelude_base_w.jl (unit W, 2026-12-13): for test/run_extracted_testsets.jl (OCTOPUS_EXTRACT_PRELUDE): installs
# 4a15e55e's `faddeeva_w_upper_reim` (Johnson's fraction, else Weideman's N = 40 form: no Maclaurin series near the
# origin) over the running Octopus, this process only, so the Faddeeva testset's block (2d) is read against the base's w.
@eval Octopus @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
    x = abs(zr)
    y = zi
    if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return _faddeeva_w_cf_reim(zr, y)
    end
    L = T(FADDEEVA_WEIDEMAN_L)
    denr = L + zi
    deni = -zr
    numr = L - zi
    numi = zr
    zrZ, ziZ = _cdiv_reim(numr, numi, denr, deni)
    pr = zero(T)
    pim = zero(T)
    for c in FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, T(c))), fma(pr, ziZ, pim * zrZ)
    end
    den2r, den2i = _cmul_reim(denr, deni, denr, deni)
    tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end
println("prelude: 4a15e55e's faddeeva_w_upper_reim installed (no series near the origin)")
