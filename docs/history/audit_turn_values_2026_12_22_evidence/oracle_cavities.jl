include("oracle.jl")
P = ReferenceParticle(:proton; E0=2.5e9); g0 = P.gamma0
# instrument control: a deliberately wrong static
r = check("CONTROL (must MISMATCH)", (a...) -> a[1] isa Number ? CrabDispersionSpec(zeta1=a[1]*(1+1e-15)) : CrabDispersionSpec(zeta1=a[1]), (0.01,), [(0.0123,), (0.02,)])
@assert r === :MISMATCH || r === :FIELD_DIFF
rows3 = [(0.37, -0.0123, 1.7), (-0.0, 0.0, 0.0), (1e-3, 0.4567, -2.9)]
for T in (Float64, Float32)
    # thin RF
    RF = ThinRFCavitySpec{T}
    f(a) = 4e8 * (1 + 1e-3 * a)
    check("rf strength route", (a, s, p) -> RF(f(a); strength=s*1e-3, gamma0=g0, phase=p), (0.0, 0.0, 0.0), rows3; T)
    check("rf strength route L", (a, s, p) -> RF(f(a); strength=s*1e-3, gamma0=g0, phase=p, L=0.37), (0.0, 0.0, 0.0), rows3; T)
    check("rf strength reference", (a, s, p) -> RF(f(a); strength=s*1e-3, reference=P, phase=p), (0.1, 0.0, 0.0), rows3; T)
    check("rf voltage flat", (a, s, p) -> RF(f(a); voltage=s*1e6, e0=2.5e9, mc2=PMASS_EV, phase=p), (0.0, 0.0, 0.0), rows3; T)
    check("rf voltage reference", (a, s, p) -> RF(f(a); voltage=s*1e6, reference=P, phase=p), (0.0, 1.0, 0.0), rows3; T)
    check("rf voltage physical", (a, s, p) -> RF(f(a); voltage=s*1e6, phase=p), (0.0, 0.0, 0.5), rows3; T)
    for h in (1, 7)
        check("rf harmon$h strength", (s, p) -> RF(; harmon=h, strength=s*1e-3, gamma0=g0, phase=p), (0.0, 0.0), [(r[2], r[3]) for r in rows3]; T)
        check("rf harmon$h voltage", (s, p) -> RF(; harmon=h, voltage=s*1e6, reference=P, phase=p), (0.0, 0.0), [(r[2], r[3]) for r in rows3]; T)
        check("rf harmon$h physical", (s, p) -> RF(; harmon=h, voltage=s*1e6, phase=p), (0.0, 0.0), [(r[2], r[3]) for r in rows3]; T)
    end
    erows = [(1e-12, 0.1), (-3e-12, 0.2), (0.0, 0.3)]
    check("rf dynamic e0", (e, s) -> RF(4e8; voltage=s*1e6, e0=2.5e9*(1+e), mc2=PMASS_EV), (0.0, 0.0), erows; T)
    check("rf dynamic mc2", (e, s) -> RF(4e8; voltage=s*1e6, e0=2.5e9, mc2=PMASS_EV*(1+e)), (0.0, 0.0), erows; T)
    check("rf dynamic gamma0", (e, s) -> RF(4e8; strength=s*1e-3, gamma0=g0*(1+e)), (0.0, 0.0), erows; T)
    check("rf dynamic gamma0 mc2", (e, s) -> RF(4e8; strength=s*1e-3, gamma0=g0*(1+e), mc2=PMASS_EV*(1+e)), (0.0, 0.0), erows; T)
    check("rf raw strength", (a, s, p) -> ElementSpec{:thin_rf_cavity}(; numeric_type=T, frequency=f(a), strength=s*1e-3, gamma0=g0, phase=p), (0.0, 0.0, 0.0), rows3; T)
    check("rf raw voltage", (a, s, p) -> ElementSpec{:thin_rf_cavity}(; numeric_type=T, frequency=f(a), voltage=s*1e6, e0=2.5e9, mc2=PMASS_EV, phase=p), (0.0, 0.0, 0.0), rows3; T)
    # refusals
    check("rf freq negative", (a,) -> RF(4e8*a; strength=1e-3, gamma0=g0), (1.0,), [(1.1,), (-1.0,)]; T)
    check("rf freq zero", (a,) -> RF(4e8*a; strength=1e-3, gamma0=g0), (1.0,), [(1.1,), (0.0,)]; T)
    check("rf gamma0<1", (a,) -> RF(4e8; strength=1e-3, gamma0=g0*a), (1.0,), [(1.0,), (0.1,)]; T)
    check("rf gamma0 mismatch", (a,) -> RF(4e8; strength=1e-3, gamma0=g0*a), (1.0,), [(1.0,), (1.01,)]; T)
    check("rf mc2 mismatch", (a,) -> RF(4e8; strength=1e-3, gamma0=g0, mc2=PMASS_EV*a), (1.0,), [(1.0,), (1.01,)]; T)
    # thin crab
    for N in (1, 2, 3)
        mk(a, s, p) = ThinCrabCavitySpec{N,T}(f(a); strengthX=ntuple(i -> s*i*1e-2, N), strengthY=ntuple(i -> i == 1 ? p*1e-3 : 0.0, N), phase=ntuple(i -> i == N ? p : 0.2, N))
        check("crab N=$N", mk, (0.0, 0.0, 0.0), rows3; T)
        check("crab raw N=$N", (a, s, p) -> ElementSpec{:thin_crab_cavity}(; numeric_type=T, N=N, frequency=f(a), strengthX=ntuple(i -> s*i*1e-2, N), phase=ntuple(i -> i == N ? p : 0.2, N)), (0.0, 0.0, 0.0), rows3; T)
    end
    check("crab kw", (a, s, p) -> ThinCrabCavitySpec(; numeric_type=T, frequency=f(a), strengthX=(s*1e-2, 0.0), phase=[0.0, p]), (0.0, 0.0, 0.0), rows3; T)
    check("crab negative f", (a,) -> ThinCrabCavitySpec{1,T}(4e8*a; strengthX=(1e-3,)), (1.0,), [(-1.0,), (0.5,)]; T)
    check("crab zero f", (a,) -> ThinCrabCavitySpec{1,T}(4e8*a; strengthX=(1e-3,)), (1.0,), [(-1.0,), (0.0,)]; T)
    # accelerating (one pass)
    AC = ThinAcceleratingCavitySpec{T}
    for (k, r) in enumerate(rows3)
        check("acc strength r$k", (a, s, p) -> AC(f(a); strength=s*1e-1, gamma0=g0, phase=p, L=0.2), (0.0, 0.0, 0.0), [r]; T)
        check("acc voltage r$k", (a, s, p) -> AC(f(a); voltage=s*1e8, reference=P, phase=p), (0.0, 0.0, 0.0), [r]; T)
        check("acc physical r$k", (a, s, p) -> AC(f(a); voltage=s*1e8, phase=p), (0.0, 0.0, 0.0), [r]; T)
    end
    check("acc below rest", (s,) -> AC(4e8; strength=s, gamma0=g0), (0.0,), [(-5.0,)]; T)
end
# untyped forms with Float32 statics
check("rf untyped F32 statics", (s, p) -> ThinRFCavitySpec(4f8; strength=s*1f-3, gamma0=2.6644733f0, phase=p), (0.0, 0.0), [(0.3, 0.2), (0.0, 0.1)]; ref=ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=Float64(2.6644733f0)*PMASS_EV))
check("rf untyped F32 voltage", (s, p) -> ThinRFCavitySpec(4f8; voltage=s*1f6, e0=2.5f9, mc2=Float32(PMASS_EV), phase=p), (0.0, 0.0), [(0.3, 0.2), (0.0, 0.1)]; ref=ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=2.5e9))
check("rf untyped F32 phase only", (p,) -> ThinRFCavitySpec(4f8; voltage=1f6, e0=2.5f9, mc2=Float32(PMASS_EV), phase=p), (0.0,), [(0.2,), (0.1,)]; ref=ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=2.5e9))
summary_table()
