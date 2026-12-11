# R2 probe: the drift-kick body (BEND = :drift_kick, unit O4's full-kick design) against the plain body
# (the same compiled fields with BEND = false) in 256 bits, on instances unit O4 did not choose; and the loss
# (NaN) pattern of the two in Float64 and Float32 on particles straddling the loss boundary.
using Octopus
const O = Octopus
sd(x) = round(x; sigdigits=3)
plain(op::O.LatticeMagnet) = begin
    P = typeof(op).parameters
    O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false,Nothing}(
        (getfield(op, f) for f in fieldnames(typeof(op)) if f !== :design)..., nothing)
end
plain(op::O.MisalignedElement) = O.MisalignedElement(plain(op.inner), op.qin, op.oin, op.qout, op.oout)
inner(op::O.LatticeMagnet) = op
inner(op::O.MisalignedElement) = inner(op.inner)
dk(; kw...) = SBendSpec(; bend_model=:drift_kick, bend_fringe=false, kw...)
cases = Any[
  ("h<0 K0=h order4 nst2 k1 0.5", dk(L=1.0, angle=-0.3, k1=0.5, nst=2, integrator_order=4)),
  ("L<0 h<0 order4 nst3 k1 -1", MultipoleSpec(L=-0.8, h=-0.2, kn=(-0.2, -1.0), nst=3, integrator_order=4)),
  ("L<0 order2 nst1 pure dipole 0.9", MultipoleSpec(L=-1.0, h=0.9, kn=(0.9,), nst=1)),
  ("K0=0.75h order4 nst1 k1 -2", MultipoleSpec(L=0.5, h=0.4, kn=(0.3, -2.0), nst=1, integrator_order=4)),
  ("K0=h/2 exact tie order4 L<0", MultipoleSpec(L=-0.5, h=0.25, kn=(0.125, 0.7), nst=2, integrator_order=4)),
  ("K0=3h/2 exact tie order2", MultipoleSpec(L=0.75, h=0.5, kn=(0.75, 0.2), nst=2)),
  ("curved_order 1 k1", dk(L=1.0, angle=0.3, k1=0.8, nst=2, integrator_order=4, curved_order=1)),
  ("curved_order 2 k1 k2", dk(L=1.0, angle=0.3, k1=0.8, k2=4.0, nst=2, integrator_order=4, curved_order=2)),
  ("curved_order 12 k1 k2 k3", MultipoleSpec(L=1.0, h=0.3, kn=(0.3, 0.8, 4.0, 30.0), nst=2, integrator_order=4, curved_order=12)),
  ("skew dipole with K0 order4", MultipoleSpec(L=1.0, h=0.2, kn=(0.2,), ks=(0.01,), nst=3, integrator_order=4)),
  ("skew quad + K0 order2", MultipoleSpec(L=1.0, h=0.2, kn=(0.2,), ks=(0.0, 0.4), nst=3)),
  ("octupole decapole order4", MultipoleSpec(L=1.0, h=0.2, kn=(0.2, 0.2, 3.0, 50.0, 400.0), nst=4, integrator_order=4)),
  ("dk fold b0+kn1 order4", SBendSpec(L=1.0, h=0.2, b0=0.15, kn=(0.05, 0.4), nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
  ("order2 1.25 rad one step (design px -0.956)", dk(L=1.0, angle=1.25, nst=1)),
  ("order4 1.0 rad one step k1 0.5", dk(L=1.0, angle=1.0, k1=0.5, nst=1, integrator_order=4)),
  ("tiny h 1e-6 k1 0.5 order4", MultipoleSpec(L=1.0, h=1.0e-6, kn=(1.0e-6, 0.5), nst=2, integrator_order=4)),
  ("h=-0.1 K0=-0.12 order4 k2", MultipoleSpec(L=1.0, h=-0.1, kn=(-0.12, 0.0, 6.0), nst=2, integrator_order=4)),
  ("faces + fringe all, dk curved multipole o4", MultipoleSpec(L=1.0, h=0.2, kn=(0.2, 0.5, 3.0), nst=3, integrator_order=4, e1=0.07, e2=-0.03, fringe=:all, bend_fringe=true, fint1=0.4, hgap1=0.03, fint2=0.4, hgap2=0.03)),
  ("misaligned tilted pitched dk o4", SBendSpec(L=1.0, angle=0.2, k1=0.6, nst=3, integrator_order=4, bend_model=:drift_kick, x_offset=2e-4, y_offset=-1e-4, tilt=0.02, y_pitch=3e-5, x_pitch=-2e-5)),
  ("madx-like dk sbend o4 k1 nst 10", SBendSpec(L=2.5, angle=0.05, k1=-0.4, nst=10, integrator_order=4, bend_model=:drift_kick, e1=0.025, e2=0.025, bend_fringe=true)),
]
function particles(T, n)
    base = coordinate_arrays(O._contract_default_initial_rep(n, Float64))
    ps = [Tuple(T(c[i]) for c in base) for i in 1:n]
    extra = [(0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1e-3, 0.5, -1e-3, 0.3, 1e-3, 0.0), (0.0, -0.6, 0.0, 0.6, 0.0, -0.3),
             (0.0, 0.0, 0.0, 0.0, 0.0, -0.999), (-20.0, 0.0, 0.0, 0.0, 0.0, 0.0), (5.0, 0.1, 1.0, -0.1, 0.0, 0.2),
             (NaN, 0.0, 0.0, 0.0, 0.0, 0.0), (1e-300, 1e-300, 1e-300, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, 0.0, -1.0)]
    append!(ps, [Tuple(T(v) for v in e) for e in extra])
    # a fan in px straddling the loss boundary
    for p in range(-0.999, 0.999; length=61)
        push!(ps, Tuple(T(v) for v in (0.0, p, 0.0, 0.0, 0.0, 0.0)))
    end
    return ps
end
const TURNS = 3
function track(op, p, n)
    for _ in 1:n
        p = op(p...)
    end
    return p
end
worst = Ref(0.0)
setprecision(BigFloat, 256) do
    for (label, spec) in cases
        op = compile_runtime(O._cross_backend_in_precision(spec, BigFloat))
        route = typeof(inner(op)).parameters[9]
        if route !== :drift_kick
            println(rpad(label, 48), " route ", route, " (not the dk body: skipped)")
            continue
        end
        ref = plain(op)
        ps = particles(BigFloat, 400)
        a = [track(op, p, TURNS) for p in ps]
        b = [track(ref, p, TURNS) for p in ps]
        nanmis = count(i -> any(isnan, a[i]) != any(isnan, b[i]), eachindex(ps))
        live = [i for i in eachindex(ps) if !any(isnan, b[i]) && !any(isnan, a[i])]
        rel = isempty(live) ? 0.0 : maximum(1:6) do k
            scale = maximum(i -> abs(b[i][k]), live)
            d = maximum(i -> abs(a[i][k] - b[i][k]), live)
            scale == 0 ? Float64(d) : Float64(d / scale)
        end
        worst[] = max(worst[], rel)
        ndead = count(i -> any(isnan, b[i]), eachindex(ps))
        println(rpad(label, 48), " BigFloat256 3 turns |dk - plain|/scale ", sd(rel), "  dead (plain) ", ndead, "/", length(ps),
                " NaN-pattern mismatches ", nanmis)
    end
end
println("WORST 256-bit relative ", worst[])
# the loss pattern in Float64 and Float32: dk body vs the plain body on the same particles
for T in (Float64, Float32), (label, spec) in cases
    op = compile_runtime(O._cross_backend_in_precision(spec, T))
    typeof(inner(op)).parameters[9] === :drift_kick || (println(rpad(label, 48), " ", T, " route ", typeof(inner(op)).parameters[9]); continue)
    ref = plain(op)
    ps = particles(T, 400)
    a = [track(op, p, TURNS) for p in ps]
    b = [track(ref, p, TURNS) for p in ps]
    mis = [i for i in eachindex(ps) if any(isnan, a[i]) != any(isnan, b[i])]
    nd = count(i -> any(isnan, b[i]), eachindex(ps))
    println(rpad(label, 48), " ", T, " dead plain ", nd, " dead dk ", count(i -> any(isnan, a[i]), eachindex(ps)),
            " mismatches ", length(mis), isempty(mis) ? "" : "  e.g. $(ps[mis[1]]) -> dk $(a[mis[1]]) plain $(b[mis[1]])")
end
