# h_variants.jl (unit H, the faces' offset and Horner loop session, 2026-12-13; review lead RV3-18): the Float64
# `faddeeva_w_upper_reim` evaluations unit H measures, each a method definition installed over the running Octopus by
# `install_variant(name)` (`Core.eval` into the module: this process only; both backends recompile in the newest world,
# so call the measurement through `Base.invokelatest` or at top level after the install, never inside a top-level loop
# that began before it: docs/experiences.md, "A top-level `for` loop runs in the world age it started in").
#
#   tree   the base's source (465e4705, src/math/SpecialMath.jl): Johnson's fraction, else the Maclaurin series at
#          |z| < 1 (`_faddeeva_w_series_reim`: 39 fused Horner steps on iz, then w = 1 + iz q), else Weideman's N = 40
#          form (Z = (L + iz) / (L - iz), 40 fused Horner steps on Z, two complex divisions).
#   weid   4a15e55e's (no series: Weideman's form near the origin too; W's prelude_base_w.jl), for reference only.
#   a      one loop: the lane's argument a (iz on the series' side, Z on Weideman's; the division forming Z branched), 40
#          fused Horner steps whose coefficient is `ifelse(series, s_k, w_k)` over a tuple of 40 pairs; the epilogue
#          branched (series: 1 + p; Weideman: the two divisions). The series' table is its 39 coefficients followed by a
#          zero: its 40th step with c = 0 is the tree's epilogue product (iz) q exactly (the inner fma(-qi, ai, 0) is
#          -(qi ai) rounded, up to the sign of a zero that the final 1 + absorbs), so the series' lanes run the tree's
#          40 complex multiply-adds and add 1. (A LEADING zero, the brief's first suggestion, would cost the series a
#          41st complex product and move the sign of a zero imaginary part at step 2: variant a_lead measures it.)
#   a_lead as a, the series padded with a leading zero and its epilogue kept (1 + iz q).
#   b      as a, the prologue and the epilogue branch-free: Z formed on every lane and selected, both epilogues formed and
#          selected (the series' lanes pay the three divisions).
#   c      as a, the coefficient read from one 80-entry tuple at index k + 40 (series) or k (Weideman): a load at a
#          lane-dependent address instead of a select between two constants.
#   p, pc  as a and c, the prologue unconditional (Z formed on every lane, the lane's argument selected): the Weideman
#          side's code is then the tree's and the device rounds as the tree does (a and c do not: below).
#   q, qc  as a and c (the prologue branched), the tree's Weideman arithmetic written out so the epilogue reuses what the
#          prologue formed (the two squares, formed on every lane before the branch, and the reciprocal); q2 as q with the
#          squares formed in the branch; u as q2 with the 40 steps written out, each coefficient a select of two literals; uq
#          as q with u's written-out steps.
#   tu     the tree (two forms, two loops) with each loop written out: no unification (attribution only).
# Each variant's definition below carries its reasoning; h_explore.jl reads their device code, h_bitwise.jl their values,
# h_cost_gpu_events.jl and h_cost_host.jl their cost.
using Octopus

const H_O = Octopus
const H_SERIES_TRAILING = (H_O.FADDEEVA_W64_SERIES_COEFFS..., 0.0)   # c_39 ... c_1, 0
const H_SERIES_LEADING = (0.0, H_O.FADDEEVA_W64_SERIES_COEFFS...)    # 0, c_39 ... c_1
@assert length(H_SERIES_TRAILING) == length(H_O.FADDEEVA_WEIDEMAN_COEFFS) == 40

const H_VARIANTS = Dict{String,Expr}()

H_VARIANTS["tree"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2) && return _faddeeva_w_series_reim(zr, zi)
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
end

H_VARIANTS["weid"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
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
end

const H_PAIRS = ntuple(k -> (H_SERIES_TRAILING[k], H_O.FADDEEVA_WEIDEMAN_COEFFS[k]), 40)
const H_PAIRS_LEAD = ntuple(k -> (H_SERIES_LEADING[k], H_O.FADDEEVA_WEIDEMAN_COEFFS[k]), 40)
const H_TABLE = (H_O.FADDEEVA_WEIDEMAN_COEFFS..., H_SERIES_TRAILING...)   # Weideman at 1:40, the series at 41:80

H_VARIANTS["a"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        if series
            ar, ai = -zi, zr
        else
            ar, ai = _cdiv_reim(L - zi, zr, denr, deni)
        end
        pr = zero(T)
        pim = zero(T)
        for (cs, cw) in $(H_PAIRS)
            c = ifelse(series, T(cs), T(cw))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return tr + ir, ti + ii
    end
end

H_VARIANTS["a_lead"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        if series
            ar, ai = -zi, zr
        else
            ar, ai = _cdiv_reim(L - zi, zr, denr, deni)
        end
        pr = zero(T)
        pim = zero(T)
        for (cs, cw) in $(H_PAIRS_LEAD)
            c = ifelse(series, T(cs), T(cw))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        if series
            t = pim * ai
            return one(T) + fma(pr, ar, -t), fma(pr, ai, pim * ar)
        end
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return tr + ir, ti + ii
    end
end

H_VARIANTS["b"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        Zr, Zi = _cdiv_reim(L - zi, zr, denr, deni)
        ar = ifelse(series, -zi, Zr)
        ai = ifelse(series, zr, Zi)
        pr = zero(T)
        pim = zero(T)
        for (cs, cw) in $(H_PAIRS)
            c = ifelse(series, T(cs), T(cw))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return ifelse(series, one(T) + pr, tr + ir), ifelse(series, pim, ti + ii)
    end
end

H_VARIANTS["c"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        if series
            ar, ai = -zi, zr
        else
            ar, ai = _cdiv_reim(L - zi, zr, denr, deni)
        end
        off = ifelse(series, 40, 0)
        pr = zero(T)
        pim = zero(T)
        for k in 1:40
            c = T(@inbounds $(H_TABLE)[k + off])
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return tr + ir, ti + ii
    end
end

# p: as a, the prologue unconditional (Z formed on every lane, the lane's argument selected), the epilogue branched. On the
# Weideman side the code is then the tree's: the prologue dominates the epilogue, so |L - iz|^2, its reciprocal and the
# squares the epilogue's (L - iz)^2 reuses are formed once (LLVM's GVN shares them, as on the tree), and the NVPTX
# backend contracts them as on the tree (variant a forms |L - iz|^2 as fma(denr, denr, zr^2) in the branch and a second
# reciprocal in the epilogue: its device results part from the tree's). The series' lanes pay the one division.
H_VARIANTS["p"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        numr = L - zi
        numi = zr
        zrZ, ziZ = _cdiv_reim(numr, numi, denr, deni)
        ar = ifelse(series, -zi, zrZ)
        ai = ifelse(series, zr, ziZ)
        pr = zero(T)
        pim = zero(T)
        for (cs, cw) in $(H_PAIRS)
            c = ifelse(series, T(cs), T(cw))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return tr + ir, ti + ii
    end
end

# pc: as p, the coefficient read from one 80-entry tuple at a lane-dependent index (c's table).
H_VARIANTS["pc"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        numr = L - zi
        numi = zr
        zrZ, ziZ = _cdiv_reim(numr, numi, denr, deni)
        ar = ifelse(series, -zi, zrZ)
        ai = ifelse(series, zr, ziZ)
        off = ifelse(series, 40, 0)
        pr = zero(T)
        pim = zero(T)
        for k in 1:40
            c = T(@inbounds $(H_TABLE)[k + off])
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return tr + ir, ti + ii
    end
end

# q: as a (the prologue branched: the series' lanes skip the division), with the tree's Weideman arithmetic written out so
# that the epilogue reuses what the prologue formed, as LLVM's GVN made the tree share it: |L - iz|^2's squares
# (denr^2 and deni^2, formed on every lane before the branch: two products), the reciprocal 1/|L - iz|^2 (formed in the
# branch, carried to the epilogue), the epilogue's (L - iz)^2 = (denr^2 - deni^2, 2 denr deni) and its 1/(sqrt(pi) (L -
# iz)) by that reciprocal. Every operation is the tree's `_cdiv_reim` and `_cmul_reim` expanded in their order (the
# host's results are the tree's by IEEE arithmetic alone); the point is the device's: the NVPTX backend contracts a
# product into an add only where the product has no other use, so the tree's sharing decides its contractions, and
# variant a (each quantity formed where it is used) parts from the tree's device results.
H_VARIANTS["q"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        d2r = denr * denr
        d2i = deni * deni
        if series
            invden = zero(T)
            ar, ai = -zi, zr
        else
            numr = L - zi
            numi = zr
            invden = inv(d2r + d2i)
            ar, ai = (numr * denr + numi * deni) * invden, (numi * denr - numr * deni) * invden
        end
        pr = zero(T)
        pim = zero(T)
        for (cs, cw) in $(H_PAIRS)
            c = ifelse(series, T(cs), T(cw))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = d2r - d2i, denr * deni + deni * denr
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        s = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
        ir, ii = (s * denr + zero(T) * deni) * invden, (zero(T) * denr - s * deni) * invden
        return tr + ir, ti + ii
    end
end

# q2: as q, the two squares formed in the Weideman branch (the series' lanes skip them too) and carried to the epilogue.
H_VARIANTS["q2"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        if series
            d2r = d2i = invden = zero(T)
            ar, ai = -zi, zr
        else
            numr = L - zi
            numi = zr
            d2r = denr * denr
            d2i = deni * deni
            invden = inv(d2r + d2i)
            ar, ai = (numr * denr + numi * deni) * invden, (numi * denr - numr * deni) * invden
        end
        pr = zero(T)
        pim = zero(T)
        for (cs, cw) in $(H_PAIRS)
            c = ifelse(series, T(cs), T(cw))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = d2r - d2i, denr * deni + deni * denr
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        s = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
        ir, ii = (s * denr + zero(T) * deni) * invden, (zero(T) * denr - s * deni) * invden
        return tr + ir, ti + ii
    end
end

# u: as q2, the 40 steps written out (Base.Cartesian.@nexprs: no loop), each step's coefficient a select between two
# literals (no load): measures whether the series' lanes' per-step price (a, c, q: a load and a select, or an index and a
# lane-dependent load, where the tree has one uniform load) is the loop's machinery.
const H_S40 = H_SERIES_TRAILING
const H_W40 = H_O.FADDEEVA_WEIDEMAN_COEFFS
H_VARIANTS["u"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        if series
            d2r = d2i = invden = zero(T)
            ar, ai = -zi, zr
        else
            numr = L - zi
            numi = zr
            d2r = denr * denr
            d2i = deni * deni
            invden = inv(d2r + d2i)
            ar, ai = (numr * denr + numi * deni) * invden, (numi * denr - numr * deni) * invden
        end
        pr = zero(T)
        pim = zero(T)
        Base.Cartesian.@nexprs 40 k -> begin
            c = ifelse(series, T($(H_S40)[k]), T($(H_W40)[k]))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = d2r - d2i, denr * deni + deni * denr
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        s = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
        ir, ii = (s * denr + zero(T) * deni) * invden, (zero(T) * denr - s * deni) * invden
        return tr + ir, ti + ii
    end
end

# uq: as q (the squares formed before the branch: q2 and u, which form them in the branch, read a device result apart
# from the tree's, h_explore's px hash), the 40 steps written out as u's.
H_VARIANTS["uq"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        d2r = denr * denr
        d2i = deni * deni
        if series
            invden = zero(T)
            ar, ai = -zi, zr
        else
            numr = L - zi
            numi = zr
            invden = inv(d2r + d2i)
            ar, ai = (numr * denr + numi * deni) * invden, (numi * denr - numr * deni) * invden
        end
        pr = zero(T)
        pim = zero(T)
        Base.Cartesian.@nexprs 40 k -> begin
            c = ifelse(series, T($(H_S40)[k]), T($(H_W40)[k]))
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = d2r - d2i, denr * deni + deni * denr
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        s = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
        ir, ii = (s * denr + zero(T) * deni) * invden, (zero(T) * denr - s * deni) * invden
        return tr + ir, ti + ii
    end
end

# tu: the tree with no unification, each of its two Horner loops written out (Base.Cartesian.@nexprs, literal
# coefficients, no load): separates what writing the steps out buys (uq's near-round gain) from what one loop buys.
const H_S39 = H_O.FADDEEVA_W64_SERIES_COEFFS
H_VARIANTS["tu"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        if fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
            ar = -zi
            ai = zr
            qr = zero(T)
            qi = zero(T)
            Base.Cartesian.@nexprs 39 k -> begin
                qr, qi = fma(qr, ar, fma(-qi, ai, T($(H_S39)[k]))), fma(qr, ai, qi * ar)
            end
            t = qi * ai
            return one(T) + fma(qr, ar, -t), fma(qr, ai, qi * ar)
        end
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        numr = L - zi
        numi = zr
        zrZ, ziZ = _cdiv_reim(numr, numi, denr, deni)
        pr = zero(T)
        pim = zero(T)
        Base.Cartesian.@nexprs 40 k -> begin
            pr, pim = fma(pr, zrZ, fma(-pim, ziZ, T($(H_W40)[k]))), fma(pr, ziZ, pim * zrZ)
        end
        den2r, den2i = _cmul_reim(denr, deni, denr, deni)
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
        return tr + ir, ti + ii
    end
end

# qc: as q, the coefficient read from one 80-entry tuple at a lane-dependent index (c's table).
H_VARIANTS["qc"] = quote
    @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr)
        y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        series = fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2)
        L = T(FADDEEVA_WEIDEMAN_L)
        denr = L + zi
        deni = -zr
        d2r = denr * denr
        d2i = deni * deni
        if series
            invden = zero(T)
            ar, ai = -zi, zr
        else
            numr = L - zi
            numi = zr
            invden = inv(d2r + d2i)
            ar, ai = (numr * denr + numi * deni) * invden, (numi * denr - numr * deni) * invden
        end
        off = ifelse(series, 40, 0)
        pr = zero(T)
        pim = zero(T)
        for k in 1:40
            c = T(@inbounds $(H_TABLE)[k + off])
            pr, pim = fma(pr, ar, fma(-pim, ai, c)), fma(pr, ai, pim * ar)
        end
        series && return one(T) + pr, pim
        den2r, den2i = d2r - d2i, denr * deni + deni * denr
        tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
        s = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
        ir, ii = (s * denr + zero(T) * deni) * invden, (zero(T) * denr - s * deni) * invden
        return tr + ir, ti + ii
    end
end

"""Install variant `name` over the running Octopus (this process only) and print a line naming it."""
function install_variant(name::AbstractString)
    Core.eval(Octopus, H_VARIANTS[name])
    println("installed: variant ", name)
    flush(stdout)
    return name
end
