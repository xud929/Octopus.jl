# ---- the note's added rows (section 2)
near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
function added_list()
    A = Any[]
    add(label, spec; turns=nothing, kind="added") = push!(A, (Instance("added: " * label, "added", kind, spec isa Function ? spec : Pp(spec)), [Float64, Float32], turns))
    # the strong long magnets (section 6.2): judged at 1..3 here, their table turns read by survival
    h = 0.2 / 2.5
    add("strong long magnet dk o4 L2.5 k1 2.5 nst8", MultipoleSpec(L=2.5, h=h, kn=(h, 2.5), nst=8, integrator_order=4))
    add("strong long magnet dk o2 L2.5 k1 2.5 nst8", MultipoleSpec(L=2.5, h=h, kn=(h, 2.5), nst=8, integrator_order=2))
    add("strong long magnet exact twin o4 L2.5 a0.2 k1 2.5 nst8", SBendSpec(L=2.5, angle=0.2, k1=2.5, nst=8, integrator_order=4, bend_fringe=false))
    add("strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8", QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4))
    # the faces' twins with b0 and kn[1] (section 8; UF's uf_twins.jl, R1-3's (a) and (b))
    for (lab, kw) in (("faces 0.05, bend_fringe off", (bend_fringe=false, e1=0.05, e2=0.05)),
                      ("faces 0.05/-0.03 + bend fringe + fint/hgap", (e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025)))
        for model in (:exact, :drift_kick)
            add("faces twin $(model): h 0.1 b0 0.08 kn1 0.02 nst 64 o4, $(lab)",
                SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=model, kw...))
        end
    end
    add("faces twin (b): multipole h 0.1 b0 0 kn (0.1, 0.2) nst 4 faces 0.05", MultipoleSpec(L=1.0, h=0.1, b0=0.0, kn=(0.1, 0.2), nst=4, e1=0.05, e2=0.05))
    # the strong beams across eta (section 4.2; reviewer R's beams)
    for eta in (0.005, 0.02, 0.05, 0.1, 0.2)
        add("strong beam near round, eta $(eta)", near_round(eta); kind="gaussian_strong_beam")
    end
    add("strong beam elliptic 60 x 20 um (eta 0.8)", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
        beta=(0.5, 0.2), alpha=(0.0, 0.0), sigma=(60.0e-6, 20.0e-6))); kind="gaussian_strong_beam")
    add("strong beam flat 200 x 3 um", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
        beta=(1.0, 0.05), alpha=(0.0, 0.0), sigma=(200.0e-6, 3.0e-6))); kind="gaussian_strong_beam")
    # the Float32 drift-kick dipole off h and its neighbours (section 6.4, N/margins.jl)
    add("dk pure dipole o2 angle 0.01 nst 8", SBendSpec(L=1.0, angle=0.01, nst=8, bend_model=:drift_kick))
    add("dk pure dipole o4 angle 0.01 nst 6", SBendSpec(L=1.0, angle=0.01, nst=6, integrator_order=4, bend_model=:drift_kick))
    add("dk pure dipole o2 angle 0.01 nst 8, K0 0.999 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 0.999,), nst=8))
    add("dk pure dipole o4 angle 0.01 nst 6, K0 1.001 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 1.001,), nst=6, integrator_order=4))
    add("exact sector bend angle 1.0", SBendSpec(L=1.0, angle=1.0))
    add("exact sector bend angle 1.0 nst 3 order 4", SBendSpec(L=1.0, angle=1.0, nst=3, integrator_order=4))
    # the fingerprint's sbend_misaligned member (validation/lattice_magnet_fingerprint.jl:116)
    add("fingerprint sbend_misaligned", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4, tilt=0.01))
    return A
end
function caseL32()
    inst = Instance("added: case L, BBSCL ring at 32 cells (321 elements) [:cpu]", "added", "line (321)",
                    T -> begin
                        P_(s) = O._cross_backend_in_precision(s, T)
                        beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
                        angle = 2pi / 16
                        qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=1, integrator_order=2, fringe=:none))
                        qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=1, integrator_order=2, fringe=:none))
                        sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=1, integrator_order=2, fringe=:none))
                        sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=1, integrator_order=2, fringe=:none))
                        d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
                        bend = P_(SBendSpec(; L=3.0, angle=angle, nst=1, integrator_order=2, bend_fringe=true, fringe=:none))
                        rf = P_(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                                                 charge=1, phase=0.0))
                        (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 320)...)
                    end)
    return [(inst, [Float64, Float32], 3, :cpu)]
end

# the census's supplementary instances (added after the first readings; the census's own scans): the drift-kick body
# across its step count (the faces' drift-kick twin at nst 64, order 4 read B), small and large pitches, translations
