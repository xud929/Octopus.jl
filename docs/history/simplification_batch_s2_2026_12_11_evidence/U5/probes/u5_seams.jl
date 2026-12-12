# U5 copy of U0/probes/u0_seams.jl (2026-12-11): the triage include re-pointed at the loaded Octopus (pkgdir), nothing else changed.
# U0 copy of unit M's m_common.jl (the note's M/m_common.jl, tree 634d7d3), its triage include re-pointed at U0's worktree (tree 65d772b); nothing else changed. Unit M's common probe code. PROBE ONLY: the methods below are
# type piracy on LinearAlgebra and SpecialFunctions, defined here and nowhere in src/.
#
# 1. LinearAlgebra.eigvals(::Symmetric{BigFloat}): cyclic Jacobi rotations, accurate to a few eps(BigFloat) times
#    the matrix norm (backward stable); its only strong-beam reader is the PSD check of `_validated_covariance`
#    (src/elements/strong_beam.jl:2345, 6x6 covariance, its 4x4 and 2x2 blocks), a minimum eigenvalue against
#    -100 eps(T) scale.
# 2. SpecialFunctions.erfcx(::Complex{BigFloat}) = w(i u), with w(z) the Faddeeva function at the current BigFloat
#    precision p (256 in a reference run, 512 in its check), two formulas:
#    - |z| < R_A(p) = sqrt((p + 30) ln 2) (14.08 at p = 256, 19.4 at 512): the Taylor series
#      w(z) = sum_n (i z)^n / Gamma(n/2 + 1), summed at a working precision p + ceil(log2(e) |z|^2) + 2 log2(|z| + 2) + 40
#      (the terms peak near e^{|z|^2} while |w| >= 1/(sqrt(pi)(|z| + 1)) in the upper half plane, so the cancellation
#      costs at most log2(e)|z|^2 + log2(2 sqrt(pi)(|z|+1)) bits); stopped once n > 4|z|^2 + 20 (the term ratio
#      |z|^2/(n/2 + 1) below 1/2, the tail below twice the last term) and the last two terms are below
#      2^-(p+20) |sum|; an error after 200000 terms.
#    - |z| >= R_A(p), Im z >= 0: the asymptotic series w(z) = i/(sqrt(pi) z) sum_m (2m-1)!!/(2 z^2)^m, summed at
#      p + 32 bits until a term is below 2^-(p+20) |sum| (its smallest term is about sqrt(2) e^{-|z|^2} <= 2^-(p+29)
#      at |z| >= R_A); the Stokes term 2 S e^{-z^2} it omits is at most of order e^{-|z|^2} relative there (S = 1/2 on
#      the real axis, where e^{-x^2} <= 2^-(p+30)); an error if the terms start growing first.
#    - Im z < 0: w(z) = 2 e^{-z^2} - w(-z).
#    Checked against the 1024-bit series of docs/history/plan_step9_2026_12_08_evidence/faddeeva_vs_exact.jl and,
#    across R_A, the asymptotic form against the series at adaptive precision (m1_faddeeva_check.jl).
# 3. The CPU arm's Faddeeva switch: `FADDEEVA_MODE[]` in (:erfcx, :weideman, :bbscl) selects what `faddeeva_w` of a
#    Float64 / Float32 argument evaluates on the CPU: the host's erfcx (Octopus as written), the device's N = 32
#    Weideman form run on the host (`faddeeva_w_approx`), or BBSCL's tabulated w (errf.cu GWERF: 9 Taylor
#    coefficients of the 0.1-grid node below z for x <= 6, y <= 5, its 3-pole rational form outside), the table built
#    from the exact w rounded to T (BBSCL builds it with WWERF in its `real`).
using Octopus
using LinearAlgebra
using SpecialFunctions
using Printf
using Serialization
const O = Octopus

# ---- the triage's helpers (its main() runs on an empty instance list)
ENV["OCTOPUS_TRIAGE_ONLY"] = "__unit_M_no_instance__"
let wt = pkgdir(Octopus)
    redirect_stdout(devnull) do
        include(joinpath(wt, "validation", "rounding_triage.jl"))
    end
end
setprecision(BigFloat, 256)

# ---- 1. eigvals of a symmetric BigFloat matrix (cyclic Jacobi)
function jacobi_eigvals(Ain::AbstractMatrix{BigFloat})
    A = Matrix{BigFloat}(Ain)
    n = size(A, 1)
    n == 1 && return [A[1, 1]]
    tot = sum(abs2, A)
    tot == 0 && return zeros(BigFloat, n)
    for sweep in 1:200
        off = sum(abs2(A[i, j]) for i in 1:n for j in 1:n if i != j)
        off <= tot * eps(BigFloat)^2 && break
        sweep == 200 && error("jacobi_eigvals: no convergence after 200 sweeps")
        for p in 1:(n - 1), q in (p + 1):n
            apq = A[p, q]
            iszero(apq) && continue
            theta = (A[q, q] - A[p, p]) / (2 * apq)
            t = (theta >= 0 ? 1 : -1) / (abs(theta) + sqrt(theta * theta + 1))
            c = 1 / sqrt(t * t + 1)
            s = t * c
            for k in 1:n
                akp, akq = A[k, p], A[k, q]
                A[k, p] = c * akp - s * akq
                A[k, q] = s * akp + c * akq
            end
            for k in 1:n
                apk, aqk = A[p, k], A[q, k]
                A[p, k] = c * apk - s * aqk
                A[q, k] = s * apk + c * aqk
            end
        end
    end
    return sort!([A[i, i] for i in 1:n])
end

# ---- 2. the Faddeeva function in BigFloat
asym_radius(p) = sqrt((p + 30) * log(2.0))
const W_TAYLOR = Threads.Atomic{Int}(0)
const W_ASYM = Threads.Atomic{Int}(0)
const W_LOWER = Threads.Atomic{Int}(0)
const W_ZMAX = Threads.Atomic{Float64}(0.0)
w_stats() = (taylor=W_TAYLOR[], asym=W_ASYM[], lower=W_LOWER[], zmax=W_ZMAX[])
w_stats_reset!() = (W_TAYLOR[] = 0; W_ASYM[] = 0; W_LOWER[] = 0; W_ZMAX[] = 0.0; nothing)
function w_taylor(z::Complex{BigFloat}, p::Int)
    r2 = Float64(abs2(z))
    wp = p + ceil(Int, 1.4426950408889634 * r2 + 2 * log2(sqrt(r2) + 2)) + 40
    return setprecision(BigFloat, wp) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        iz = im * zz
        iz2 = iz * iz
        te = one(Complex{BigFloat})
        to = iz * 2 / sqrt(BigFloat(pi))
        s = te + to
        n = 0
        tol = BigFloat(2)^(-(p + 20))
        while true
            te *= iz2 / (BigFloat(n) / 2 + 1)
            to *= iz2 / (BigFloat(n + 1) / 2 + 1)
            s += te + to
            n += 2
            (n > 4 * r2 + 20 && abs(te) + abs(to) < tol * abs(s)) && break
            n > 200000 && error("w_taylor: no convergence at z = $(Complex{Float64}(z))")
        end
        s
    end
end
function w_asym(z::Complex{BigFloat}, p::Int)
    return setprecision(BigFloat, p + 32) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        q = 1 / (2 * zz * zz)
        a = one(Complex{BigFloat})
        s = a
        tol = BigFloat(2)^(-(p + 20))
        m = 0
        prev = abs(a)
        while true
            m += 1
            a *= (2m - 1) * q
            s += a
            aa = abs(a)
            aa < tol * abs(s) && break
            aa > prev && error("w_asym: the terms grow before 2^-$(p + 20) at z = $(Complex{Float64}(z)) (m = $(m))")
            prev = aa
        end
        im * s / (sqrt(BigFloat(pi)) * zz)
    end
end
function w_big(z::Complex{BigFloat})
    p = precision(BigFloat)
    if imag(z) < 0
        Threads.atomic_add!(W_LOWER, 1)
        r = 2 * exp(-z * z) - w_big(-z)
        return Complex{BigFloat}(real(r), imag(r))
    end
    Threads.atomic_max!(W_ZMAX, Float64(abs(z)))
    if abs(z) >= asym_radius(p)
        Threads.atomic_add!(W_ASYM, 1)
        r = w_asym(z, p)
    else
        Threads.atomic_add!(W_TAYLOR, 1)
        r = w_taylor(z, p)
    end
    return Complex{BigFloat}(BigFloat(real(r)), BigFloat(imag(r)))   # rounded to p bits
end
"""The strong beams' 256-bit route, three seams (installed by a probe that wants it; type piracy, probe only):
(1) eigvals(::Symmetric{BigFloat}) by Jacobi (the PSD check of `_validated_covariance`,
src/elements/strong_beam.jl:2345); (2) erfcx(u::Complex{BigFloat}) = w(i u) (`faddeeva_w(z) = erfcx(-im z)`,
src/math/SpecialMath.jl:14, called by the CPU kick at src/elements/strong_beam.jl:2119); (3) the near-round switch's
conditioning factor, which refuses BigFloat by name (src/elements/strong_beam.jl:1859-1862): in BigFloat the factor
of Float64 (64) puts the outer edge at (8/3 64 eps(BigFloat))^(1/4) = 1.3e-19 at 256 bits, so the 256-bit run takes
the exact Faddeeva difference wherever eta > 1.3e-19 (every instance here) and the near-round series (Float64-grade
moments, 17 terms) only below."""
function install_strong_route()
    @eval LinearAlgebra.eigvals(A::Symmetric{BigFloat,Matrix{BigFloat}}; kws...) = jacobi_eigvals(Matrix(A))
    @eval LinearAlgebra.eigvals(A::Hermitian{BigFloat,Matrix{BigFloat}}; kws...) = jacobi_eigvals(Matrix(A))
    @eval SpecialFunctions.erfcx(u::Complex{BigFloat}) = w_big(im * u)
    @eval Octopus._near_round_conditioning_factor(::Type{BigFloat}) = BigFloat(64)
    return nothing
end

# ---- the drawing kinds' seam (M2): a 256-bit run consumes the draws of the arm it shadows. `DRAW_SHADOW[]` is the
# arm's type (Float64 or Float32) while a reference runs, `nothing` otherwise. Every drawing kind draws through
# `octopus_normal(seed, method, turn, rng_id, particle_index, component, T)` (the radiation element,
# src/elements/radiation.jl:593-598 and 615-620; WhiteNoise and PinkNoise, src/elements/turn_modulated.jl:1091 and
# 1106) with T its coordinates' (or element's) type: in BigFloat the seam draws in the shadowed type (Box-Muller in
# that type, as the CPU arm computes it) and widens exactly. The preflight (`_refuse_undrawable_counter_draws`,
# src/track/phase6d_track.jl:445) lets a BigFloat line through while a shadow is set.
const DRAW_SHADOW = Ref{Any}(nothing)
function install_draw_seam()
    @eval function Octopus.octopus_normal(seed, method, turn, rng_id, particle_index, component, ::Type{BigFloat})
        S = DRAW_SHADOW[]
        S === nothing && return Octopus._refuse_counter_draw_type(BigFloat)
        return BigFloat(Octopus.octopus_normal(seed, method, turn, rng_id, particle_index, component, S))
    end
    @eval function Octopus.octopus_normal_pair(seed, method, turn, rng_id, particle_index, pair_id, ::Type{BigFloat})
        S = DRAW_SHADOW[]
        S === nothing && return Octopus._refuse_counter_draw_type(BigFloat)
        a, b = Octopus.octopus_normal_pair(seed, method, turn, rng_id, particle_index, pair_id, S)
        return BigFloat(a), BigFloat(b)
    end
    @eval function Octopus.octopus_uniform01(seed, method_code::UInt8, turn, rng_id, particle_index, component, ::Type{BigFloat})
        S = DRAW_SHADOW[]
        S === nothing && return Octopus._refuse_counter_draw_type(BigFloat)
        return BigFloat(Octopus.octopus_uniform01(seed, method_code, turn, rng_id, particle_index, component, S))
    end
    @eval function Octopus._refuse_undrawable_counter_draws(elems, ::Type{BigFloat}, route::AbstractString)
        DRAW_SHADOW[] === nothing || return nothing
        return invoke(Octopus._refuse_undrawable_counter_draws, Tuple{Any,Type,AbstractString}, elems, BigFloat, route)
    end
    return nothing
end

# ---- 3. the CPU arm's Faddeeva switch
const FADDEEVA_MODE = Ref(:erfcx)
const SQRTPI_INV = 0.5641895835477562869480794515607725858441
# BBSCL's table (errf.cu seterfgw / GWERF), built from the exact w rounded to T
const BBSCL_TABLES = Dict{DataType,Array}()
function bbscl_table(::Type{T}) where {T}
    get!(BBSCL_TABLES, T) do
        ord = 8
        tab = Array{Complex{T}}(undef, ord + 1, 61, 51)
        setprecision(BigFloat, 256) do
            for i in 0:60, j in 0:50
                z0 = Complex{BigFloat}(BigFloat(i) / 10, BigFloat(j) / 10)
                c = Vector{Complex{BigFloat}}(undef, ord + 1)
                c[1] = w_big(z0)
                cm1 = Complex{BigFloat}(0, -1 / sqrt(BigFloat(pi)))   # c_{-1} (errf.cu: xx[-1] = 0, yy[-1] = -1/sqrt(pi))
                for k in 1:ord
                    prev2 = k == 1 ? cm1 : c[k - 1]
                    c[k + 1] = (-2 / BigFloat(k)) * (z0 * c[k] + prev2)
                end
                for k in 0:ord
                    tab[k + 1, i + 1, j + 1] = Complex{T}(T(real(c[k + 1])), T(imag(c[k + 1])))
                end
            end
        end
        tab
    end
end
"""BBSCL's GWERF in T for x, y >= 0 (the kernel's first quadrant)."""
function bbscl_w(x::T, y::T) where {T}
    if x > 6 || y > 5
        x1 = y
        y1 = -x
        x2 = x1 * x1 - y1 * y1
        y2 = 2 * x1 * y1
        xd = x2 * (x2 * (x2 + T(7.5)) + T(11.25)) + T(1.875) - (T(7.5) + 3 * x2) * y2 * y2
        yd = y2 * (T(11.25) + x2 * (T(15) + 3 * x2) - y2 * y2)
        den = xd * xd + yd * yd
        xdi = xd / den
        ydi = -yd / den
        c = T(0.5641895835)
        xg = c * (x1 * (x2 * (x2 + T(7)) + T(8.25) - y2 * y2) - (T(7) + 2 * x2) * y1 * y2)
        yg = c * (y1 * (T(8.25) + x2 * (T(7) + x2)) + y2 * (x1 * (T(7) + 2 * x2) - y1 * y2))
        return xg * xdi - yg * ydi, xg * ydi + yg * xdi
    end
    tab = bbscl_table(T)
    mx = trunc(Int, x * 10)
    my = trunc(Int, y * 10)
    x1 = x - mx * T(0.1)
    y1 = y - my * T(0.1)
    acc = tab[9, mx + 1, my + 1]
    xr, yr = real(acc), imag(acc)
    for k in 8:-1:1
        c = tab[k, mx + 1, my + 1]
        xt = x1 * xr - y1 * yr + real(c)
        yr = x1 * yr + xr * y1 + imag(c)
        xr = xt
    end
    return xr, yr
end
@inline function _m_faddeeva(z::Complex{T}) where {T<:Union{Float32,Float64}}
    mode = FADDEEVA_MODE[]
    if mode === :erfcx
        return erfcx(-im * z)
    elseif mode === :weideman
        return Octopus.faddeeva_w_approx(z)
    else
        (real(z) >= 0 && imag(z) >= 0) || error("bbscl_w: the first quadrant only")
        r = bbscl_w(real(z), imag(z))
        return complex(r[1], r[2])
    end
end
"""Install the CPU arm's Faddeeva switch (a method of `Octopus.faddeeva_w` for Float64 and Float32 arguments: every
caller recompiles; in mode :erfcx it returns the same value as the original, bitwise). Not installed by default, so a
timing probe runs Octopus's own code."""
function install_faddeeva_switch()
    @eval Octopus.faddeeva_w(z::Complex{Float64}) = _m_faddeeva(z)
    @eval Octopus.faddeeva_w(z::Complex{Float32}) = _m_faddeeva(z)
    return nothing
end
