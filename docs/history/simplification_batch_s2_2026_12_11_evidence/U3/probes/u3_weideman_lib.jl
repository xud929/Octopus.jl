# Unit U3 (2026-12-11), PROBE ONLY: Weideman's coefficients at any N in 512 bits and a candidate w(z) for Im z >= 0
# (the form of src/math/SpecialMath.jl's `faddeeva_w_upper_reim` with a coefficient tuple and L as arguments, inside
# Johnson's continued-fraction region `_faddeeva_w_cf_reim`, unchanged). Same code as u3_candidates.jl's.

"""Weideman's N coefficients (highest degree first, as src/'s tuple) and L, in 512 bits (Weideman 1994's `cef`:
the 2M = 4N-point trigonometric sum of exp(-t^2) (L^2 + t^2), t = L tan(theta/2), L = sqrt(N / sqrt(2)))."""
function weideman_coeffs(N)
    setprecision(BigFloat, 512) do
        M = 2N
        L = sqrt(BigFloat(N) / sqrt(BigFloat(2)))
        g = Vector{BigFloat}(undef, 2M)
        for k in 0:(2M - 1)
            kk = k < M ? k : k - 2M
            if kk == -M
                g[k + 1] = 0
            else
                t = L * tan(kk * BigFloat(pi) / M / 2)
                g[k + 1] = exp(-t^2) * (L^2 + t^2)
            end
        end
        a = [sum(g[k + 1] * cos(BigFloat(pi) * n * k / M) for k in 0:(2M - 1)) / (2M) for n in 1:N]
        (Tuple(Float64.(reverse(a))), Float64(L))
    end
end

@inline function wcand(zr::T, zi::T, coeffs, L64, fused::Bool) where {T}
    x = abs(zr); y = zi
    if y > T(7) || (x > T(6) && (y > T(0.1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return Octopus._faddeeva_w_cf_reim(zr, y)
    end
    L = T(L64)
    denr = L + zi; deni = -zr
    zrZ, ziZ = Octopus._cdiv_reim(L - zi, zr, denr, deni)
    pr = zero(T); pim = zero(T)
    if fused
        for c in coeffs
            pr, pim = muladd(pr, zrZ, muladd(-pim, ziZ, T(c))), muladd(pr, ziZ, pim * zrZ)
        end
    else
        for c in coeffs
            pr, pim = Octopus._cmul_reim(pr, pim, zrZ, ziZ)
            pr += T(c)
        end
    end
    den2r, den2i = Octopus._cmul_reim(denr, deni, denr, deni)
    tr, ti = Octopus._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = Octopus._cdiv_reim(T(Octopus.FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end
