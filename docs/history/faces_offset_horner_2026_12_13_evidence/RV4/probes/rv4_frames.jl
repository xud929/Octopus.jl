# rv4_frames.jl (reviewer RV4, the faces' offset and Horner loop session, 2026-12-13): the compiled misalignment frames
# (`MisalignedElement`'s qin, oin, qout, oout) of a tree against an INDEPENDENT 512-bit evaluation of the same geometry,
# on geometry unit F's red-first test need not use: pitch in x and y with roll, offsets with pitch, both conventions,
# `:madx` with `ref_tilt` (the conjugation), straight magnets of 0.2 to 30 m, curved bodies, misaligned beam lines
# (straight and curved girders, `_misalign_frames_from`), thin elements, both precisions, pitches from 1e-9 to 20 mrad.
# The reference is not the tree's code run in BigFloat (a check that shares code with what it checks inherits its
# defects): it is the base's frame composition (465e4705's `_misalign_matrix`, `_survey_frame`, `_misalign_frames`,
# `_misalign_frames_from`, copied below) evaluated in 512 bits on the arm's T-rounded parameters (every parameter is
# chosen representable in T, so the arm and the reference solve one problem); in 512 bits its cancellations cost
# 2^-500 of L, nothing. A girder's design frames are the tree's `_girder_design_frames` (Float64, converted to T, then
# widened): the problem the arm solves.
# Per case one line: the worst error of each group, in units of eps(T) times the group's scale:
#   Q    the four rotation matrices' entries, in eps(T) (|Q| <= 1);
#   oxy  the offsets' x and y, in eps(T) of max(|exact x|, |exact y|, 1e-300) per vector;
#   oz   the offsets' z, in eps(T) of |exact z| (relative ulps; "inf" where the exact z is 0 and the arm's is not), and
#   ozLp the same error in eps(T) of L p^2 (unit F's criterion, p the largest pitch angle; L 1 for a thin element).
# Usage: [RV4_PRELUDE=<file>] jl --project=<tree> rv4_frames.jl <Float64|Float32|both> [filter]
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 512)
# RV4_PRELUDE=<file>: a planted defect (`rv4_plant_*.jl`) included first, this process only
haskey(ENV, "RV4_PRELUDE") && include(ENV["RV4_PRELUDE"])

# ---- the base's frame composition, verbatim in form, evaluated in 512 bits ----------------------------------------
m3(A, B) = ntuple(k -> begin i, j = divrem(k - 1, 3); A[3i+1] * B[j+1] + A[3i+2] * B[j+4] + A[3i+3] * B[j+7] end, 9)
m3t(A, B) = ntuple(k -> begin i, j = divrem(k - 1, 3); A[i+1] * B[j+1] + A[i+4] * B[j+4] + A[i+7] * B[j+7] end, 9)
m3v(A, v) = (A[1] * v[1] + A[2] * v[2] + A[3] * v[3], A[4] * v[1] + A[5] * v[2] + A[6] * v[3], A[7] * v[1] + A[8] * v[2] + A[9] * v[3])
m3tv(A, v) = (A[1] * v[1] + A[4] * v[2] + A[7] * v[3], A[2] * v[1] + A[5] * v[2] + A[8] * v[3], A[3] * v[1] + A[6] * v[2] + A[9] * v[3])
function refW(θ, φ, ψ, madx)
    sθ, cθ = sin(θ), cos(θ); sφ, cφ = sin(φ), cos(φ); sψ, cψ = sin(ψ), cos(ψ)
    z = one(θ); n = zero(θ)
    Ry = (cθ, n, sθ, n, z, n, -sθ, n, cθ)
    Rx = (z, n, n, n, cφ, sφ, n, -sφ, cφ)
    Rz = (cψ, -sψ, n, sψ, cψ, n, n, n, z)
    return madx ? m3(m3(Rz, Rx), Ry) : m3(m3(Ry, Rx), Rz)
end
function refsurvey(h, s)
    n = zero(h)
    iszero(h) && return (one(h), n, n, n, one(h), n, n, n, one(h)), (n, n, s)
    c, sn = cos(h * s), sin(h * s)
    return (c, n, -sn, n, one(h), n, sn, n, c), (-(1 - c) / h, n, sn / h)
end
function refframes(W, d, h, L, sref)
    Ac, C = refsurvey(h, sref)
    Ob = C .+ m3v(Ac, d); Ab = m3(Ac, W)
    Aen, Xen = refsurvey(h, -sref); Aex, Xex = refsurvey(h, L - sref)
    Q_in = m3(Ab, Aen); o_in = Ob .+ m3v(Ab, Xen)
    Q_ex = m3(Ab, Aex); o_ex = Ob .+ m3v(Ab, Xex)
    Ad, Xd = refsurvey(h, L)
    return Q_in, o_in, m3t(Q_ex, Ad), m3tv(Q_ex, Xd .- o_ex)
end
function refframes_from(W, d, Aref, Xref, Aend, Xend)
    z = zero(first(W))
    Ob = Xref .+ m3v(Aref, d); Ab = m3(Aref, W)
    I9 = (one(z), z, z, z, one(z), z, z, z, one(z))
    Aen = m3t(Aref, I9); Xen = m3tv(Aref, (z, z, z) .- Xref)
    Aex = m3t(Aref, Aend); Xex = m3tv(Aref, Xend .- Xref)
    Q_in = m3(Ab, Aen); o_in = Ob .+ m3v(Ab, Xen)
    Q_ex = m3(Ab, Aex); o_ex = Ob .+ m3v(Ab, Xex)
    return Q_in, o_in, m3t(Q_ex, Aend), m3tv(Q_ex, Xend .- o_ex)
end

# ---- the cases -----------------------------------------------------------------------------------------------------
# a case: label, a constructor kw -> spec (Float64 literals, made T-representable by `rep`), the geometry for the
# reference (L, h, kind = :single | :line), the misalignment keywords
rep(::Type{T}, x) where {T} = Float64(T(x))
function find_mis(op)
    op isa O.MisalignedElement && return op
    op isa O.RefTilted && return find_mis(op.inner)
    op isa O.TurnModulated && return find_mis(op.inner)
    return nothing
end
inT(spec, ::Type{T}) where {T} = O._cross_backend_in_precision(spec, T)

function reference(::Type{T}, spec, kw, L, h, line) where {T}
    B(x) = BigFloat(x)
    madx = get(kw, :misalign_convention, :bmad) === :madx
    g(k) = B(rep(T, get(kw, k, 0.0)))
    W = refW(g(:x_pitch), g(:y_pitch), g(:tilt), madx)
    d = (g(:x_offset), g(:y_offset), g(:z_offset))
    psi = g(:ref_tilt)
    if madx && !iszero(psi)
        R = refW(B(0), B(0), psi, false)
        W = m3(m3t(R, W), R); d = m3tv(R, d)
    end
    if line
        starget = madx ? 0.0 : Float64(O.total_length(spec)) / 2
        Wr, Vr, We, Ve = O._girder_design_frames(spec, starget)
        w(t) = map(x -> B(T(x)), t)
        return refframes_from(W, d, w(Wr), w(Vr), w(We), w(Ve))
    end
    LB, hB = B(T(O.getparam(spec, :L, 0.0))), B(T(O.getparam(spec, :h, 0.0)))
    sref = madx ? zero(LB) : LB / 2
    return refframes(W, d, hB, LB, sref)
end

ulps(err, scale, ::Type{T}) where {T} = scale == 0 ? (err == 0 ? 0.0 : Inf) : Float64(err / (eps(T) * scale))
function measure(::Type{T}, label, spec0, kw, L, h; line=false) where {T}
    spec = inT(spec0, T)
    op = O.compile_runtime(spec)
    m = find_mis(op)
    m === nothing && (println("NOWRAP ", label); return nothing)
    Qi, oi, Qo, oo = reference(T, spec, kw, L, h, line)
    eQ = maximum(abs(BigFloat(a) - b) for (A, Bq) in ((m.qin, Qi), (m.qout, Qo)) for (a, b) in zip(A, Bq)) / eps(T)
    exy = 0.0; ez = 0.0; ezL = 0.0
    p = maximum(abs, (rep(T, get(kw, :x_pitch, 0.0)), rep(T, get(kw, :y_pitch, 0.0))))
    Lp2 = BigFloat(L == 0 ? 1.0 : rep(T, L)) * BigFloat(p)^2
    for (a, b) in ((m.oin, oi), (m.oout, oo))
        sxy = max(abs(b[1]), abs(b[2]))
        exy = max(exy, ulps(max(abs(BigFloat(a[1]) - b[1]), abs(BigFloat(a[2]) - b[2])), sxy, T))
        ezv = abs(BigFloat(a[3]) - b[3])
        ez = max(ez, ulps(ezv, abs(b[3]), T))
        ezL = max(ezL, ulps(ezv, Lp2, T))
    end
    @printf("%-8s %-96s Q %7.3f  oxy %9.3f  oz %10.3f  ozLp %10.3f  oin.z %+.6e (exact %+.6e) oout.z %+.6e\n",
            T, label, Float64(eQ), exy, ez, ezL, Float64(m.oin[3]), Float64(oi[3]), Float64(m.oout[3]))
    return (eQ, exy, ez, ezL)
end

const PITCHES = (1.0e-9, 3.0e-9, 1.0e-8, 3.0e-8, 1.0e-7, 3.0e-7, 1.0e-6, 3.0e-6, 1.0e-5, 2.0e-5, 3.0e-5, 2.0^-15,
                 nextfloat(2.0^-15), 4.0e-5, 5.0e-5, 6.0e-5, 2.0^-14, 7.0e-5, 1.0e-4, 2.0e-4, 3.0e-4, 3.5e-4, 5.0e-4,
                 1.0e-3, 2.0e-3, 5.0e-3, 9.99e-3, 2.0e-2)
function cases()
    out = Any[]
    # straight magnets: length x pitch direction x convention, with and without roll, offsets, ref_tilt
    for L in (0.2, 1.0, 3.0, 10.0, 20.0, 30.0), p in PITCHES, conv in (:bmad, :madx)
        for (dl, dkw) in (("x", (x_pitch=p,)), ("y", (y_pitch=p,)), ("xy", (x_pitch=p, y_pitch=-0.7p)))
            push!(out, ("quad L $L pitch $dl $p $conv", (; dkw..., misalign_convention=conv), L, 0.0, false))
        end
        L in (3.0, 30.0) || continue
        push!(out, ("quad L $L pitch xy $p tilt 0.3 $conv", (x_pitch=p, y_pitch=0.6p, tilt=0.3, misalign_convention=conv), L, 0.0, false))
        push!(out, ("quad L $L pitch xy $p tilt -1e-3 $conv", (x_pitch=-p, y_pitch=p, tilt=-1.0e-3, misalign_convention=conv), L, 0.0, false))
        push!(out, ("quad L $L pitch y $p offsets 1e-4 $conv", (y_pitch=p, x_offset=1.0e-4, y_offset=-2.0e-4, misalign_convention=conv), L, 0.0, false))
        push!(out, ("quad L $L pitch xy $p offsets 1e-3 dz 5e-4 $conv", (x_pitch=p, y_pitch=p, x_offset=1.0e-3, y_offset=2.0e-3, z_offset=5.0e-4, misalign_convention=conv), L, 0.0, false))
        push!(out, ("quad L $L pitch xy $p dz 1e-12 $conv", (x_pitch=p, y_pitch=p, z_offset=1.0e-12, misalign_convention=conv), L, 0.0, false))
        push!(out, ("quad L $L pitch xy $p ref_tilt 0.3 $conv", (x_pitch=p, y_pitch=0.5p, x_offset=1.0e-4, ref_tilt=0.3, misalign_convention=conv), L, 0.0, false))
    end
    # roll alone and offsets alone (no pitch): the faces' z must stay what the base gives (0 or dz)
    for conv in (:bmad, :madx), L in (1.0, 10.0)
        push!(out, ("quad L $L tilt 0.3 only $conv", (tilt=0.3, misalign_convention=conv), L, 0.0, false))
        push!(out, ("quad L $L offsets only $conv", (x_offset=1.0e-4, y_offset=1.0e-3, z_offset=1.0e-3, misalign_convention=conv), L, 0.0, false))
    end
    # curved bodies
    for (L, ang) in ((1.0, 1.0e-3), (1.0, 0.1), (3.0, 0.3), (10.0, 0.05)), p in (1.0e-8, 1.0e-6, 3.0e-5, 1.0e-4, 1.0e-3, 9.99e-3),
        conv in (:bmad, :madx)
        push!(out, ("sbend L $L angle $ang pitch x $p $conv", (x_pitch=p, misalign_convention=conv), L, ang / L, false))
        push!(out, ("sbend L $L angle $ang pitch xy $p tilt 0.01 $conv", (x_pitch=p, y_pitch=p, tilt=0.01, misalign_convention=conv), L, ang / L, false))
    end
    # thin elements (L = 0)
    for p in (1.0e-8, 1.0e-4, 9.99e-3), conv in (:bmad, :madx)
        push!(out, ("thin quad pitch xy $p $conv", (x_pitch=p, y_pitch=p, misalign_convention=conv), 0.0, 0.0, false))
    end
    # misaligned beam lines (girders): straight and curved
    for p in (1.0e-8, 1.0e-6, 3.0e-5, 1.0e-4, 1.0e-3, 9.99e-3), conv in (:bmad, :madx)
        push!(out, ("girder straight 3.5 m pitch xy $p $conv", (x_pitch=p, y_pitch=p, misalign_convention=conv), :straight, 0.0, true))
        push!(out, ("girder curved pitch xy $p $conv", (x_pitch=p, y_pitch=p, misalign_convention=conv), :curved, 0.0, true))
        push!(out, ("girder straight 3.5 m pitch y $p offsets ref_tilt 0.3 $conv", (y_pitch=p, x_offset=1.0e-4, ref_tilt=0.3, misalign_convention=conv), :straight, 0.0, true))
    end
    return out
end
function build(::Type{T}, kw, L, h, line) where {T}
    kwT = Dict{Symbol,Any}(k => (v isa Real ? rep(T, v) : v) for (k, v) in pairs(kw))
    if line
        mem = L === :straight ? (QuadrupoleSpec(L=1.0, k1=0.3, nst=2), DriftSpec(L=0.5), QuadrupoleSpec(L=1.0, k1=-0.3, nst=2), DriftSpec(L=1.0)) :
                                (SBendSpec(L=1.0, angle=0.05, nst=2), DriftSpec(L=0.5), SBendSpec(L=1.5, angle=0.1, nst=2))
        return BeamLine("G", mem...; kwT...)
    end
    L == 0 && return ThinQuadrupoleSpec(; k1l=0.1, kwT...)
    h == 0 && return QuadrupoleSpec(; L=rep(T, L), k1=0.1, nst=2, kwT...)
    return SBendSpec(; L=rep(T, L), angle=rep(T, h * L), nst=2, kwT...)
end

Ts = ARGS[1] == "both" ? (Float64, Float32) : (ARGS[1] == "Float32" ? (Float32,) : (Float64,))
filt = length(ARGS) >= 2 ? Regex(ARGS[2]) : r""
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
dirty = try isempty(readchomp(`git -C $(pkgdir(Octopus)) status --porcelain src`)) ? "" : " (src modified)" catch; "" end
println("# rv4_frames.jl on $(pkgdir(Octopus)) at $(tree)$(dirty); types $(Ts); filter $(filt)")
for T in Ts
    worst = Dict{String,NTuple{4,Float64}}()
    for (label, kw, L, h, line) in cases()
        occursin(filt, label) || continue
        spec = try build(T, kw, L, h, line) catch err; println("BUILD-THREW ", label, ": ", first(sprint(showerror, err), 200)); continue end
        hh = line ? 0.0 : (h == 0 ? 0.0 : Float64(T(rep(T, h * L)) / T(rep(T, L))))
        r = try measure(T, label, spec, kw, line ? 0.0 : L, line ? 0.0 : (h == 0 ? 0.0 : rep(T, h * L) / rep(T, L)); line=line)
        catch err; println("THREW ", label, ": ", first(sprint(showerror, err), 300)); nothing end
        r === nothing && continue
        grp = first(split(label, " pitch"))
        grp = replace(grp, r" L [0-9.]+" => "")
        w = get(worst, grp, (0.0, 0.0, 0.0, 0.0))
        worst[grp] = map(max, w, map(Float64, r))
    end
    for (g, w) in sort(collect(worst))
        @printf("WORST %-8s %-28s Q %7.3f  oxy %9.3f  oz %10.3f  ozLp %10.3f\n", T, g, w...)
    end
end
