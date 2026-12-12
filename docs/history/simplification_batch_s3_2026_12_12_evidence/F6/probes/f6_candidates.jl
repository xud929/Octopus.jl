# Unit F6 (rounding simplification batch, third session, 2026-12-12), PROBE ONLY: Float32 candidates for w(z), Im z >= 0,
# in Float32 arithmetic only (no Float64 operation: every constant a Float32 or a pair of them), each defined by
# `f6_define!(name; ...)` as `Main.<name>(zr::Float32, zi::Float32) -> (Re w, Im w)`.
#
# The design (`kind = :dw`):
#   |z| < R  Weideman's rational form at N terms, L a Float32 number, its coefficients computed for that L in 512 bits
#            and held as Float32 pairs (hi, lo); u = 1/(L - iz) and Z = 2 L u - 1 as double words (pairs of Float32,
#            error-free transformations by `fma`); the polynomial by Horner's rule, its first N - m steps plain (`fma`),
#            its last m compensated (Graillat-Langlois-Louvet's CompHorner in complex form: the products' and sums'
#            rounding errors and the low parts of Z and of the coefficients accumulated in a second Horner sum); then
#            w = u (2 p u + 1/sqrt(pi)) with double-word products, one rounding per component at the end.
#   |z| >= R the asymptotic series w = i/(sqrt(pi) z) (1 + s), s = sum_{k=1}^K (2k-1)!! (2 z^2)^-k (|s| < 0.014 at
#            |z| >= 6: Float32 suffices for s), the leading i/(sqrt(pi) z) = (y + i x)/(sqrt(pi) |z|^2) as a double word;
#            above |z| = 2^62 the leading term alone on arguments scaled by 2^-64.
# `kind = :plain`: the same regions and constants with every step in plain Float32 (`fma` Horner, no compensation).
using Octopus, Printf
const O = Octopus

@inline f6_two_sum(a::T, b::T) where {T} = (s = a + b; bb = s - a; (s, (a - (s - bb)) + (b - bb)))
@inline f6_fast_two_sum(a::T, b::T) where {T} = (s = a + b; (s, b - (s - a)))
# The product as `fma(a, b, 0)`, not `a * b`: the PTX backend contracts an `fadd(fmul)` into an `fma` (measured: a
# kernel's `a * b + 1` compiles to `fma.rn.f32`), which would round a TwoSum of a product differently on the device
# than on the host; an `fma` is not contracted again (and `fma(a, b, +0)` is not folded to a multiply: it differs at
# -0), so the host and the device round every step alike.
@inline f6_two_prod(a::T, b::T) where {T} = (p = fma(a, b, zero(T)); (p, fma(a, b, -p)))
# double word times double word (Joldes-Muller-Popescu 2017, Alg. 12 with fma), normalized
@inline function f6_dw_mul(ah::T, al::T, bh::T, bl::T) where {T}
    ch, cl1 = f6_two_prod(ah, bh)
    tl = fma(ah, bl, al * bh)
    return f6_fast_two_sum(ch, cl1 + tl)
end
@inline function f6_dw_mul_fp(ah::T, al::T, b::T) where {T}
    ch, cl1 = f6_two_prod(ah, b)
    return f6_fast_two_sum(ch, fma(al, b, cl1))
end
# complex double-word product, normalized by two_sum (a cancelling real part stays exact)
@inline function f6_cmul_dw(arh::T, arl::T, aih::T, ail::T, brh::T, brl::T, bih::T, bil::T) where {T}
    p1, e1 = f6_two_prod(arh, brh); p2, e2 = f6_two_prod(aih, bih)
    sr, fr = f6_two_sum(p1, -p2)
    lr = (e1 - e2) + fr + (fma(arh, brl, arl * brh) - fma(aih, bil, ail * bih))
    p3, e3 = f6_two_prod(arh, bih); p4, e4 = f6_two_prod(aih, brh)
    si, fi = f6_two_sum(p3, p4)
    li = (e3 + e4) + fi + (fma(arh, bil, arl * bih) + fma(aih, brl, ail * brh))
    rh, rl = f6_two_sum(sr, lr)
    ih, il = f6_two_sum(si, li)
    return rh, rl, ih, il
end

# plain Horner steps over a tuple (highest degree first), p <- p Z + c by fma
@inline f6_hplain(pr::T, pim::T, Zr::T, Zi::T, ::Tuple{}) where {T} = (pr, pim)
@inline function f6_hplain(pr::T, pim::T, Zr::T, Zi::T, c::Tuple) where {T}
    c1 = first(c)
    pr, pim = fma(pr, Zr, fma(-pim, Zi, c1)), fma(pr, Zi, pim * Zr)
    return f6_hplain(pr, pim, Zr, Zi, Base.tail(c))
end
# compensated Horner steps: (sr, si) the Float32 Horner sum, (er, ei) the accumulated error polynomial
@inline f6_hcomp(sr::T, si::T, er::T, ei::T, Zrh::T, Zih::T, Zrl::T, Zil::T, ::Tuple{}, ::Tuple{}) where {T} = (sr, si, er, ei)
@inline function f6_hcomp(sr::T, si::T, er::T, ei::T, Zrh::T, Zih::T, Zrl::T, Zil::T, ch::Tuple, cl::Tuple) where {T}
    c = first(ch); cl1 = first(cl)
    p1, e1 = f6_two_prod(sr, Zrh); p2, e2 = f6_two_prod(si, Zih)
    p3, e3 = f6_two_prod(sr, Zih); p4, e4 = f6_two_prod(si, Zrh)
    qr, f1 = f6_two_sum(p1, -p2); qi, f2 = f6_two_sum(p3, p4)
    nsr, g1 = f6_two_sum(qr, c)
    lr = ((e1 - e2) + (f1 + g1)) + (cl1 + fma(sr, Zrl, -(si * Zil)))
    li = (e3 + e4) + f2 + fma(sr, Zil, si * Zrl)
    ner = fma(er, Zrh, fma(-ei, Zih, lr))
    nei = fma(er, Zih, fma(ei, Zrh, li))
    return f6_hcomp(nsr, qi, ner, nei, Zrh, Zih, Zrl, Zil, Base.tail(ch), Base.tail(cl))
end
@inline function f6_asym_s(tr::T, ti::T, ::Val{K}) where {T,K}
    sr = zero(T); si = zero(T)
    for k in K:-1:1
        c = T(2k - 1)
        ctr = c * tr; cti = c * ti          # each step's s an fma's result: `1 + s` holds no product to contract
        ar = one(T) + sr
        sr, si = fma(ctr, ar, -(cti * si)), fma(ctr, si, cti * ar)
    end
    return sr, si
end

function f6_weideman_coeffs(N, L::BigFloat)
    setprecision(BigFloat, 512) do
        M = 2N
        g = Vector{BigFloat}(undef, 2M)
        for k in 0:(2M - 1)
            kk = k < M ? k : k - 2M
            if kk == -M
                g[k + 1] = 0
            else
                t = L * tan(kk * BigFloat(pi) / (2M))
                g[k + 1] = exp(-t * t) * (L * L + t * t)
            end
        end
        [sum(g[k + 1] * cos(BigFloat(pi) * n * k / M) for k in 0:(2M - 1)) / (2M) for n in 1:N]   # constant term first
    end
end
f6_split32(x::BigFloat) = (h = Float32(x); (h, Float32(x - BigFloat(h))))

const F6_CANDIDATES = Dict{Symbol,Any}()
const F6_2P62 = ldexp(1.0f0, 62)
const F6_2M64 = ldexp(1.0f0, -64)

"""Define `Main.<name>(zr::Float32, zi::Float32)`: Weideman N terms at L (Float32) below |z| = R, the asymptotic series
at K terms above; `kind` :dw (the design) or :plain; `m` the compensated Horner steps (the last m; m = N all); `zdw`
false: the compensated steps ignore Z's low part (Z as Float32); `fdw` false: w = u (2 p u + 1/sqrt(pi)) in plain
Float32 from the double words' high parts."""
function f6_define!(name::Symbol; N::Int=22, L=nothing, R=6.0f0, K::Int=8, kind::Symbol=:dw, m::Int=N, zdw::Bool=true,
                    fdw::Bool=true)
    Lf = L === nothing ? Float32(sqrt(N / sqrt(2))) : Float32(L)
    a = setprecision(BigFloat, 512) do
        f6_weideman_coeffs(N, BigFloat(Lf))
    end
    hi_first = reverse(a)
    CH = Tuple(Float32(c) for c in hi_first)
    CL = Tuple(f6_split32(c)[2] for c in hi_first)
    CHp = CH[1:(N - m)]            # the plain steps (highest degrees)
    CHc = CH[(N - m + 1):N]; CLc = CL[(N - m + 1):N]
    ch_sp, cl_sp = setprecision(BigFloat, 512) do
        f6_split32(1 / sqrt(BigFloat(pi)))
    end
    R2 = Float32(R)^2
    F6_CANDIDATES[name] = (; N, L=Lf, R, K, kind, m, zdw, fdw, CH, CL)
    if kind === :dw
        @eval Main @inline function $(name)(zr::Float32, zi::Float32)
            x = zr; y = zi
            ax = abs(zr)
            if fma(ax, ax, y * y) >= $(R2)
                return f6_asym_dw(x, y, $(ch_sp), $(cl_sp), Val($(K)))
            end
            L = $(Lf)
            # u = 1/(L - i z) = (a + i x) / D, a = L + y, D = a^2 + x^2, as double words
            ah, al = f6_two_sum(L, y)
            a2h, a2l = f6_two_prod(ah, ah)
            a2l = fma(2.0f0 * ah, al, a2l)
            x2h, x2l = f6_two_prod(x, x)
            Dh, t = f6_two_sum(a2h, x2h)
            Dh, Dl = f6_fast_two_sum(Dh, t + (a2l + x2l))
            r = 1.0f0 / Dh
            e = fma(-Dh, r, 1.0f0)
            e = fma(-Dl, r, e)
            rl = r * e
            urh, url = f6_dw_mul(ah, al, r, rl)
            uih, uil = f6_dw_mul_fp(r, rl, x)
            # Z = 2 L u - 1
            L2 = 2.0f0 * L
            ph, pl = f6_two_prod(L2, urh)
            pl = fma(L2, url, pl)
            Zrh, t2 = f6_two_sum(ph, -1.0f0)
            Zrh, Zrl = f6_fast_two_sum(Zrh, t2 + pl)
            Zih, Zil = f6_two_prod(L2, uih)
            Zih, Zil = f6_fast_two_sum(Zih, fma(L2, uil, Zil))
            # Horner: the plain steps, then the compensated ones
            pr, pim = f6_hplain(0.0f0, 0.0f0, Zrh, Zih, $(CHp))
            if $(zdw)
                sr, si, er, ei = f6_hcomp(pr, pim, 0.0f0, 0.0f0, Zrh, Zih, Zrl, Zil, $(CHc), $(CLc))
            else
                sr, si, er, ei = f6_hcomp(pr, pim, 0.0f0, 0.0f0, Zrh, Zih, 0.0f0, 0.0f0, $(CHc), $(CLc))
            end
            prh, prl = f6_two_sum(sr, er)
            pih, pil = f6_two_sum(si, ei)
            if !$(fdw)
                pr2 = prh + prl; pi2 = pih + pil
                vr = fma(2.0f0, fma(pr2, urh, -(pi2 * uih)), $(ch_sp)); vi = 2.0f0 * fma(pr2, uih, pi2 * urh)
                return fma(urh, vr, -(uih * vi)), fma(urh, vi, uih * vr)
            end
            # v = 2 p u + 1/sqrt(pi); w = u v
            vrh, vrl, vih, vil = f6_cmul_dw(prh, prl, pih, pil, urh, url, uih, uil)
            vrh, t3 = f6_two_sum(2.0f0 * vrh, $(ch_sp))
            vrh, vrl = f6_fast_two_sum(vrh, t3 + (2.0f0 * vrl + $(cl_sp)))
            vih, vil = 2.0f0 * vih, 2.0f0 * vil
            wrh, wrl, wih, wil = f6_cmul_dw(urh, url, uih, uil, vrh, vrl, vih, vil)
            return wrh + wrl, wih + wil
        end
    elseif kind === :plain
        @eval Main @inline function $(name)(zr::Float32, zi::Float32)
            x = zr; y = zi
            ax = abs(zr)
            if fma(ax, ax, y * y) >= $(R2)
                return f6_asym_plain(x, y, $(ch_sp), Val($(K)))
            end
            L = $(Lf)
            denr = L + y; deni = -x
            zrZ, ziZ = O._cdiv_reim(L - y, x, denr, deni)
            pr, pim = f6_hplain(0.0f0, 0.0f0, zrZ, ziZ, $(CH))
            den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
            tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
            ir, ii = O._cdiv_reim($(ch_sp), 0.0f0, denr, deni)
            return tr + ir, ti + ii
        end
    else
        error("f6_define!: kind $(kind)")
    end
    return name
end

@inline function f6_asym_dw(x::Float32, y::Float32, ch::Float32, cl::Float32, ::Val{K}) where {K}
    ax = abs(x)
    if max(ax, y) >= F6_2P62          # 2^62: the leading term alone, on arguments scaled by 2^-64
        xs = x * F6_2M64; ys = y * F6_2M64
        x2h, x2l = f6_two_prod(xs, xs); y2h, y2l = f6_two_prod(ys, ys)
        nh, t = f6_two_sum(x2h, y2h)
        nh, nl = f6_fast_two_sum(nh, t + (x2l + y2l))
        r = 1.0f0 / nh; e = fma(-nh, r, 1.0f0); e = fma(-nl, r, e); rl = r * e
        qh, ql = f6_dw_mul(ch, cl, r, rl)
        wrh, wrl = f6_dw_mul_fp(qh, ql, ys); wih, wil = f6_dw_mul_fp(qh, ql, xs)
        return (wrh + wrl) * F6_2M64, (wih + wil) * F6_2M64
    end
    x2h, x2l = f6_two_prod(x, x); y2h, y2l = f6_two_prod(y, y)
    nh, t = f6_two_sum(x2h, y2h)
    nh, nl = f6_fast_two_sum(nh, t + (x2l + y2l))
    r = 1.0f0 / nh; e = fma(-nh, r, 1.0f0); e = fma(-nl, r, e); rl = r * e
    qh, ql = f6_dw_mul(ch, cl, r, rl)
    wrh, wrl = f6_dw_mul_fp(qh, ql, y); wih, wil = f6_dw_mul_fp(qh, ql, x)
    gr = y * r; gi = x * r                 # i / z in Float32
    tr = 0.5f0 * fma(gi, gi, -(gr * gr)); ti = -(gr * gi)   # 1 / (2 z^2) = -(i/z)^2 / 2
    sr, si = f6_asym_s(tr, ti, Val(K))
    return wrh + (wrl + fma(wrh, sr, -(wih * si))), wih + (wil + fma(wrh, si, wih * sr))
end
@inline function f6_asym_plain(x::Float32, y::Float32, ch::Float32, ::Val{K}) where {K}
    ax = abs(x)
    if max(ax, y) >= F6_2P62
        xs = x * F6_2M64; ys = y * F6_2M64
        q = ch / fma(xs, xs, ys * ys)
        return (ys * q) * F6_2M64, (xs * q) * F6_2M64
    end
    r = 1.0f0 / fma(x, x, y * y)
    q = ch * r
    wr = y * q; wi = x * q
    gr = y * r; gi = x * r
    tr = 0.5f0 * fma(gi, gi, -(gr * gr)); ti = -(gr * gi)
    sr, si = f6_asym_s(tr, ti, Val(K))
    return wr + fma(wr, sr, -(wi * si)), wi + fma(wr, si, wi * sr)
end

# the candidates the probes name
f6_define!(:f6_dw22; N=22, R=6.0f0, K=8, kind=:dw)
f6_define!(:f6_plain22; N=22, R=6.0f0, K=8, kind=:plain)
f6_define!(:f6_dw22_m8; N=22, R=6.0f0, K=8, kind=:dw, m=8)
f6_define!(:f6_dw22_m12; N=22, R=6.0f0, K=8, kind=:dw, m=12)
f6_define!(:f6_dw22_m16; N=22, R=6.0f0, K=8, kind=:dw, m=16)
f6_define!(:f6_dw20; N=20, L=3.9486332f0, R=6.0f0, K=8, kind=:dw)
f6_define!(:f6_dw24; N=24, L=4.325511f0, R=6.0f0, K=8, kind=:dw)
# round 2: cheaper forms of the design (fewer compensated steps, Z or the final combination in plain Float32)
f6_define!(:f6_dw22_m4; N=22, R=6.0f0, K=8, kind=:dw, m=4)
f6_define!(:f6_dw22_m6; N=22, R=6.0f0, K=8, kind=:dw, m=6)
f6_define!(:f6_dw22_m8_zplain; N=22, R=6.0f0, K=8, kind=:dw, m=8, zdw=false)
f6_define!(:f6_dw22_m8_fplain; N=22, R=6.0f0, K=8, kind=:dw, m=8, fdw=false)
f6_define!(:f6_dw20_m8; N=20, L=3.9486332f0, R=6.0f0, K=8, kind=:dw, m=8)
