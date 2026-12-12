# rv2_verify_partial.jl (reviewer RV2, 2026-12-12): the 256-bit reference's verification against a data path narrowed
# on a BRANCH only some particles reach. The reader verifies a reference on the first 16 particles of its beam
# (`_verify_exact_reference`: the nudge and the 512-bit run, `_rounding_prefix(base, 16)`); X then judges 400 (or
# 2000). Witness: the reference's `faddeeva_w(::Complex{BigFloat})` routed through the arm's Float64 function (RV-2's
# narrowing; the arm's Float64 function given a relative 1e-11 defect on the same branch, so that X has something to miss) ONLY where
# |z| exceeds a cut chosen between the 16 particles' largest |z| and the beam's; the elliptic row of the set (60 x 20 um,
# eta 0.8), Float64, CPU arm, 1 turn. Printed: the |z| the first 16 and all particles hand w (z1 and z2), the reader's
# `verified`, its problem sentence, its violations, and the CPU arm's px / py distance from exact, (a) on the genuine
# reference, (b) with the arm degraded and the reference genuine, (c) with both degraded and the reference narrowed on
# the branch. All `@eval`s in this process only.
# Usage: julia --project=. --threads=4 rv2_verify_partial.jl [n=400]
using Octopus, Printf, Logging
const O = Octopus
n = isempty(ARGS) ? 400 : parse(Int, ARGS[1])
inst = only(with_logger(() -> O._rounding_instances(Float64; labels=["added: strong beam elliptic 60 x 20 um (eta 0.8)"]), NullLogger()))
base = O._contract_default_initial_rep(n, Float64)
s1, s2 = 60.0e-6, 20.0e-6
den = sqrt(2) * sqrt(s1^2 - s2^2)
zs = [max(hypot(abs(x) / den, abs(y) / den), hypot(s2 / s1 * abs(x) / den, s1 / s2 * abs(y) / den)) for (x, y) in zip(base.x, base.y)]
z16 = maximum(zs[1:16]); zall = maximum(zs)
cut = (z16 + zall) / 2
@printf("|z| handed to w (max of z1, z2 per particle): first 16 particles at most %.3f, all %d at most %.3f; cut %.3f; particles beyond the cut: %d of 16, %d of %d\n",
        z16, n, zall, cut, count(>(cut), zs[1:16]), count(>(cut), zs), n)
function show(tag)
    r = with_logger(NullLogger()) do
        O._rounding_read(inst.label, inst.element, Float64; turns=1, arms=:cpu, n=n)
    end
    w = maximum(x.d_cpu for x in r.rows if x.c in (:px, :py))
    @printf("  %-58s verified %-5s violations %d, worst px/py %10.2f ulps of scale\n", tag, r.verified, length(r.violations), w)
    r.verified || println("      problem: ", first(join(r.violations, " | "), 400))
    flush(stdout)
end
show("(a) genuine")
const CUT = Ref(cut)
@eval O @inline function faddeeva_w(z::Complex{T}) where {T<:Union{Float32,Float64}}
    wr, wi = faddeeva_w_approx_reim(real(z), imag(z))
    f = abs2(z) > Main.CUT[]^2 ? 1 + 1.0e-11 : 1.0
    return complex(wr * f, wi * f)
end
Base.invokelatest(show, "(b) the arm's w off by 1e-11 beyond the cut, the reference genuine")
# the 256-bit method as in src/math/SpecialMath.jl, with the narrowed branch first
@eval O function faddeeva_w(z::Complex{BigFloat})
    p = precision(BigFloat)
    if abs(Float64(real(z)))^2 + abs(Float64(imag(z)))^2 > Main.CUT[]^2
        return Complex{BigFloat}(faddeeva_w(Complex{Float64}(Float64(real(z)), Float64(imag(z)))))
    end
    (isfinite(real(z)) && isfinite(imag(z))) || return Complex{BigFloat}(faddeeva_w(Complex{Float64}(Float64(real(z)), Float64(imag(z)))))
    if imag(z) < 0
        r = setprecision(BigFloat, p + 64) do
            zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
            2 * exp(-zz * zz) - faddeeva_w(-zz)
        end
        return Complex{BigFloat}(BigFloat(real(r)), BigFloat(imag(r)))
    end
    x = Float64(real(z)); y = Float64(imag(z)); r = hypot(x, y)
    w = if r >= _faddeeva_big_asymptotic_radius(p)
        _faddeeva_big_asymptotic(z, p)
    else
        cf = y * r >= 30 ? _faddeeva_big_continued_fraction(z, p) : nothing
        cf === nothing ? _faddeeva_big_dawson(z, p, x, y) : cf
    end
    return Complex{BigFloat}(BigFloat(real(w)), BigFloat(imag(w)))
end
Base.invokelatest(show, "(c) both: the reference narrowed beyond the cut only")
