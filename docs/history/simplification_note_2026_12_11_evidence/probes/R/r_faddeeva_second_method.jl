# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY, no Octopus load.
# Checks unit M's 256-bit Faddeeva function `w_big` (M/m_common.jl, extracted verbatim at run time between the
# markers "# ---- 2. the Faddeeva function in BigFloat" and the docstring of `install_strong_route`) against
# SECOND METHODS on the parts of the domain M's check did not cover:
#  (a) the imaginary axis z = i y: w(iy) = exp(y^2) erfc(y), MPFR's erfc at 2048 bits;
#  (b) the upper half plane at |z| from 14 to 5300 (the instances reach 5229), every argument from the real axis
#      to the imaginary axis and the second quadrant: Laplace's continued fraction at 2048 bits, its convergence
#      checked by doubling the depth;
#  (c) the real axis below R_A: the Taylor series at 1536 bits as a higher precision (M's grid step unknown);
#  (d) the verification precision p = 512 (R_A = 19.4): w_big at 512 bits against (b)/(c).
using Printf
using SpecialFunctions
src = read("/tmp/claude-octopus-sn/M/probes/m_common.jl", String)
i1 = findfirst("# ---- 2. the Faddeeva function in BigFloat", src)
i2 = findfirst("\"\"\"The strong beams' 256-bit route", src)
code = src[first(i1):(first(i2) - 1)]
include_string(Main, code)

relerr(a, b) = Float64(abs(a - b) / abs(b))
log2s(e) = e == 0 ? "-inf" : @sprintf("%.1f", log2(e))

# (a) the imaginary axis
function w_imag_exact(y::BigFloat)
    setprecision(BigFloat, 2048) do
        yy = BigFloat(y)
        Complex{BigFloat}(exp(yy * yy) * erfc(yy), BigFloat(0))
    end
end
# (b) Laplace's continued fraction, Im z >= 0, backward evaluation at depth N
function w_cf(z::Complex{BigFloat}, N::Int)
    setprecision(BigFloat, 2048) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        t = zz
        for k in N:-1:1
            t = zz - (BigFloat(k) / 2) / t
        end
        im / (sqrt(BigFloat(pi)) * t)
    end
end
function w_cf_conv(z; N0=200, Nmax=400_000)
    N = N0
    a = w_cf(z, N)
    while true
        b = w_cf(z, 2N)
        d = Float64(abs(a - b) / abs(b))
        (d < 2.0^-400 || 2N >= Nmax) && return b, d, 2N
        a = b; N = 2N
    end
end
# (c) the Taylor series at a high fixed precision (independent of w_big's adaptive choice)
function w_taylor_ref(z::Complex{BigFloat}; bits=1536)
    r2 = Float64(abs2(z))
    wp = bits + ceil(Int, 1.4426950408889634 * r2) + 64
    setprecision(BigFloat, wp) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        iz = im * zz
        s = zero(Complex{BigFloat}); term = one(Complex{BigFloat})   # (iz)^n
        n = 0
        while true
            s += term / gamma(BigFloat(n) / 2 + 1)
            n += 1
            term *= iz
            (n > 4 * r2 + 40 && abs(term) / gamma(BigFloat(n) / 2 + 1) < BigFloat(2)^(-(bits + 40)) * abs(s)) && break
            n > 400000 && error("no convergence")
        end
        s
    end
end

println("w_big against second methods; tree 634d7d3 (M's m_common.jl as of ", Base.Libc.strftime(mtime("/tmp/claude-octopus-sn/M/probes/m_common.jl")), ")")
worst = Dict{String,Float64}()
note!(k, e) = (worst[k] = max(get(worst, k, 0.0), e))

println("\n== (a) imaginary axis z = i y: w(iy) = exp(y^2) erfc(y), MPFR at 2048 bits ==")
for p in (256, 512)
    setprecision(BigFloat, p)
    for y in (1.0e-12, 1.0e-6, 0.01, 0.5, 1.0, 3.0, 7.0, 13.5, 14.0, 14.079, 14.081, 14.2, 19.3, 19.5, 25.0, 60.0, 330.0, 5229.0)
        z = Complex{BigFloat}(BigFloat(0), BigFloat(y))
        w = w_big(z)
        ex = w_imag_exact(BigFloat(y))
        e = relerr(w, ex)
        note!("a p=$p", e)
        @printf("p=%d y=%-9g rel %.3e = 2^%s  (Re w %.6e)\n", p, y, e, log2s(e), Float64(real(ex)))
    end
end

println("\n== (b) upper half plane, Laplace CF at 2048 bits (depth doubled until 2^-400) ==")
args = (0.0, 1.0e-6, 0.01, 0.3, pi / 4, 1.2, pi / 2 - 1.0e-3, pi / 2, pi / 2 + 0.3, pi - 0.01, pi)
for p in (256, 512)
    setprecision(BigFloat, p)
    for r in (14.5, 15.0, 20.0, 22.5, 30.0, 50.0, 124.0, 330.0, 1000.0, 5229.0)
        for a in args
            zf = r * cis(a)
            z = Complex{BigFloat}(BigFloat(real(zf)), BigFloat(max(imag(zf), 0.0)))
            # the CF converges slowly very close to the real axis at moderate |z|; skip where it cannot reach 2^-400
            ref, conv, N = w_cf_conv(z)
            conv > 2.0^-300 && (@printf("p=%d |z|=%-7g arg=%-8.4g CF not converged (%.1e at depth %d): skipped\n", p, r, a, conv, N); continue)
            w = w_big(z)
            e = relerr(w, ref)
            note!("b p=$p", e)
            e > 2.0^-(p - 4) && @printf("p=%d |z|=%-7g arg=%-8.4g rel %.3e = 2^%s (CF depth %d)  <-- above 2^-(p-4)\n", p, r, a, e, log2s(e), N)
        end
        @printf("p=%d |z|=%-7g done; worst so far %.3e = 2^%s\n", p, r, worst["b p=$p"], log2s(worst["b p=$p"]))
    end
end

println("\n== (c) the real axis and near it below and around R_A: Taylor at 1536 bits ==")
for p in (256, 512)
    setprecision(BigFloat, p)
    for x in (0.0, 0.5, 3.0, 5.0, 7.75, 8.75, 12.0, 13.99, 14.07, 14.09, 16.0, 19.3, 19.5, 22.0, 26.0)
        for y in (0.0, 1.0e-9, 1.0e-3)
            z = Complex{BigFloat}(BigFloat(x), BigFloat(y))
            ref = w_taylor_ref(z)
            w = w_big(z)
            e = relerr(w, ref)
            note!("c p=$p", e)
            @printf("p=%d x=%-6g y=%-6g rel %.3e = 2^%s\n", p, x, y, e, log2s(e))
        end
    end
end

println("\n== summary: worst relative error per check (2^k) ==")
for k in sort!(collect(keys(worst)))
    @printf("%-8s %.3e = 2^%s\n", k, worst[k], log2s(worst[k]))
end
println("w_stats ", w_stats())
println("DONE")
