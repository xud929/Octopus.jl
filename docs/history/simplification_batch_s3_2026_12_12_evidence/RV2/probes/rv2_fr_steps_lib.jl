# rv2_fr_steps_lib.jl (reviewer RV2, 2026-12-12): `case_l_variant` and `read_variant`, copied from rv2_fr_steps.jl for
# rv2_fr_refset.jl (the caller defines `O = Octopus` and loads Printf and Logging).
function case_l_variant(::Type{T}, ncell::Integer; Lq, nst, order=4) where {T}
    P(s) = O._cross_backend_in_precision(s, T)
    beta0, _ = O.reference_beta_gamma(275.0e9, O.PMASS_EV)
    angle = 2pi / 16
    k1 = 0.36 * 0.5 / Lq
    qf = P(QuadrupoleSpec(; L=Lq, k1=k1, nst=nst, integrator_order=order, fringe=:none))
    qd = P(QuadrupoleSpec(; L=Lq, k1=-k1, nst=nst, integrator_order=order, fringe=:none))
    sf = P(SextupoleSpec(; L=0.2, k2=1.0, nst=nst, integrator_order=order, fringe=:none))
    sd = P(SextupoleSpec(; L=0.2, k2=-2.0, nst=nst, integrator_order=order, fringe=:none))
    d18, d20 = P(DriftSpec(; L=1.8 + (0.5 - Lq))), P(DriftSpec(; L=2.0))
    bend = P(SBendSpec(; L=3.0, angle=angle, nst=nst, integrator_order=order, bend_fringe=true, fringe=:none))
    rf = P(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=O.PMASS_EV,
                            charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end

const TURNS = 20
function read_variant(label, Lq, nst)
    el = case_l_variant(Float32, 8; Lq=Lq, nst=nst)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, Float32; turns=TURNS, arms=:cpu)
    end
    nops = length(el)
    out = String[]
    for t in (1, 3, 10, 20)
        rows = [x for x in r.rows if x.t == t]
        j = argmax([x.d_cpu for x in rows])
        push!(out, @sprintf("t%-2d %6.1f ulps (%s), need %5.2f", t, rows[j].d_cpu, rows[j].c, rows[j].d_cpu / sqrt(nops * t)))
    end
    @printf("  %-34s Lq %-5g nst %d | verified %s, %d violations | %s\n", label, Lq, nst, r.verified, length(r.violations), join(out, " | "))
    flush(stdout)
end
