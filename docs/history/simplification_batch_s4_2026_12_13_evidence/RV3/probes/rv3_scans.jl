# rv3_scans.jl (reviewer RV3, 2026-12-13): the instance scans rv3_read.jl reads, each a list of (label, spec) built in
# the caller's T (`P` there); included by rv3_read.jl. Each scan is dense in the guard's own quantity on the longest and
# strongest magnets of its regime (the lesson "An edge read off a few scan points is not an onset").
near_round(eta; s=100.0e-6, kbb=1.0e-8, ns=1, kw...) = GaussianStrongBeamSpec(; ns=ns,
    thin=O._thin_strong_beam_spec(; kbb=kbb, beta=(1.0, 1.0), sigma=(s * sqrt((1 + eta) / (1 - eta)), s), kw...))
dk(; kw...) = SBendSpec(; bend_model=:drift_kick, kw...)

function rv3_scan(name)
    out = Tuple{String,Any}[]
    if name == "translation"       # the translation's scaled bound: long and strong translated magnets, offsets above the 0.1 mm edge
        mags = (("quadrupole L 2.5 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                ("quadrupole L 2 k1 2.5 nst 8 o4, y", d -> QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4, y_offset=d)),
                ("quadrupole L 3 k1 1.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=3.0, k1=1.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                ("quadrupole L 3 k1 0.5 nst 8 o2, x", d -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_offset=d)),
                ("quadrupole L 1 k1 5 nst 4 o4, x and y", d -> QuadrupoleSpec(L=1.0, k1=5.0, nst=4, integrator_order=4, x_offset=d, y_offset=d)),
                ("sextupole L 3 k2 20 nst 6, x and y", d -> SextupoleSpec(L=3.0, k2=20.0, nst=6, x_offset=d, y_offset=d)),
                ("sextupole L 2 k2 20 nst 4 o4, y", d -> SextupoleSpec(L=2.0, k2=20.0, nst=4, integrator_order=4, y_offset=d)),
                ("octupole L 1 k3 300 nst 4, x and y", d -> OctupoleSpec(L=1.0, k3=300.0, nst=4, x_offset=d, y_offset=d)),
                ("multipole L 2 k1 0.5 k2 4 nst 4, x and y", d -> MultipoleSpec(L=2.0, k1=0.5, k2=4.0, nst=4, x_offset=d, y_offset=d)))
        for (lab, f) in mags, d in (1.001e-4, 1.5e-4, 2.5e-4, 3.5e-4, 4.5e-4, 6.0e-4, 1.0e-3, 3.0e-3, 1.0e-2)
            push!(out, ("offset $(d): $(lab)", f(d)))
        end
    elseif name == "translation_quick"   # the F7 magnet and its neighbours in length and strength
        for (L, k1) in ((2.5, 2.5), (2.6, 2.5), (2.5, 2.7), (2.4, 2.5)), d in (3.0e-4, 4.0e-4, 4.5e-4, 5.0e-4)
            push!(out, ("offset $(d): quadrupole L $(L) k1 $(k1) nst 8 o4, x and y",
                        QuadrupoleSpec(L=L, k1=k1, nst=8, integrator_order=4, x_offset=d, y_offset=d)))
        end
    elseif name == "survival"      # RV2-10: magnets surviving fewer than 3 turns, each inside a declared regime
        push!(out, ("exact sbend L 3 angle 0.3 k1 1 nst 48 o4 (RV2-10)", SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4)))
        for n in (32, 40, 56, 64)
            push!(out, ("exact sbend L 3 angle 0.3 k1 1 nst $(n) o4", SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=n, integrator_order=4)))
        end
        for k1 in (0.8, 1.2, 1.5)
            push!(out, ("exact sbend L 3 angle 0.3 k1 $(k1) nst 48 o4", SBendSpec(L=3.0, angle=0.3, k1=k1, nst=48, integrator_order=4)))
        end
        for k1 in (1.0, 1.5, 2.0)
            push!(out, ("dk L 2.5 angle 0.2 k1 $(k1) k1s 0.1 nst 8 o4 (skew content, strong)", dk(L=2.5, angle=0.2, k1=k1, k1s=0.1, nst=8, integrator_order=4)))
            push!(out, ("dk L 2.5 angle 0.2 k1 $(k1) nst 40 o4 (many steps, strong)", dk(L=2.5, angle=0.2, k1=k1, nst=40, integrator_order=4)))
        end
        push!(out, ("misaligned dying quad L 2.5 k1 2.5 nst 8 o4 offset 1 mm, pitch 1 mrad",
                    QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=1.0e-3, x_pitch=1.0e-3)))
        push!(out, ("misaligned dying exact sbend L 3 angle 0.3 k1 1 nst 48 o4, tilt 0.01",
                    SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4, tilt=0.01)))
    elseif name == "quarter"       # F2's finding 1: a stepped body with a gradient near a quarter turn per body step
        for a in (1.555, 1.56, 1.565, 1.568, 1.5695, 1.5700, 1.5702, 1.5704, 1.5706, 1.5708, 1.571, 1.5715, 1.572, 1.575, 1.58, 1.59), k1 in (0.01, 0.1, 1.0)
            push!(out, ("quarter a $(a) k1 $(k1) L 1 nst 2", SBendSpec(L=1.0, h=4a, b0=4a, k1=k1, nst=2)))
        end
        for a in (1.5704, 1.5708, 1.572), (L, n) in ((3.0, 6), (0.5, 1))
            push!(out, ("quarter a $(a) k1 0.1 L $(L) nst $(n)", SBendSpec(L=L, h=4a * n / L, b0=4a * n / L, k1=0.1, nst=n)))
        end
    elseif name == "quarter_below"  # below the 1.56 edge: where the kicked body's B starts
        for a in (1.40, 1.45, 1.50, 1.52, 1.53, 1.54, 1.545, 1.55, 1.553, 1.5555, 1.558), k1 in (0.01, 0.1, 1.0)
            push!(out, ("quarter a $(a) k1 $(k1) L 1 nst 2", SBendSpec(L=1.0, h=4a, b0=4a, k1=k1, nst=2)))
        end
        for a in (1.50, 1.54, 1.55), (L, n) in ((3.0, 6), (2.0, 2))
            push!(out, ("quarter a $(a) k1 0.1 L $(L) nst $(n)", SBendSpec(L=L, h=4a * n / L, b0=4a * n / L, k1=0.1, nst=n)))
        end
    elseif name == "curved_offset"  # unit D's misaligned curved element worst (Float32 px 15200): the same bend aligned, offset, rolled
        for (lab, f) in (("sbend L 3 angle 0.3 k1 0.2 nst 8 o4", q -> SBendSpec(; L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, q...)),
                         ("sbend L 3 angle 0.3 nst 8 o4 (no k1)", q -> SBendSpec(; L=3.0, angle=0.3, nst=8, integrator_order=4, q...)),
                         ("sbend L 3 angle 0.3 k1 0.2 nst 8 o2", q -> SBendSpec(; L=3.0, angle=0.3, k1=0.2, nst=8, q...)))
            for (ql, q) in (("aligned", (;)), ("x_offset 1e-7", (; x_offset=1.0e-7)), ("x_offset 1e-5", (; x_offset=1.0e-5)),
                            ("x_offset 1e-4", (; x_offset=1.0e-4)), ("tilt 1e-6", (; tilt=1.0e-6)))
                push!(out, ("$(lab), $(ql)", f(q)))
            end
        end
    elseif name == "pitch_beyond"  # beyond 10 mrad: how the pitched B grows with the pitch, long and strong magnets
        mags = (("sextupole L 1 k2 6 nst 2, x", p -> SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=p)),
                ("quadrupole L 0.4 k1 0.8 nst 2, y", p -> QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p)),
                ("quadrupole L 3 k1 0.5 nst 8, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
                ("sextupole L 3 k2 20 nst 6, y", p -> SextupoleSpec(L=3.0, k2=20.0, nst=6, y_pitch=p)))
        for (lab, f) in mags, p in (0.009, 0.01, 0.0101, 0.0125, 0.015, 0.02, 0.03, 0.05)
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "pitch_kinds"  # unit D's pitched-frame bounds: kinds and strengths its scan (quadrupoles, sextupoles, octupoles, multipoles) left out, at 9.9 mrad
        p = 0.0099
        for (lab, f) in (("drift L 1", q -> DriftSpec(; L=1.0, q...)),
                         ("solenoid L 1 ks 0.5", q -> SolenoidSpec(; L=1.0, ks=0.5, q...)),
                         ("sbend L 1 angle 0.1", q -> SBendSpec(; L=1.0, angle=0.1, q...)),
                         ("thin quadrupole k1l 0.5", q -> ThinQuadrupoleSpec(; k1l=0.5, q...)),
                         ("thin sextupole k2l 5", q -> ThinSextupoleSpec(; k2l=5.0, q...)),
                         ("quadrupole L 0.1 k1 5 nst 2", q -> QuadrupoleSpec(; L=0.1, k1=5.0, nst=2, q...)),
                         ("sextupole L 0.1 k2 20 nst 2", q -> SextupoleSpec(; L=0.1, k2=20.0, nst=2, q...)),
                         ("octupole L 0.1 k3 300 nst 2", q -> OctupoleSpec(; L=0.1, k3=300.0, nst=2, q...)),
                         ("rf cavity L 0.5", q -> RFCavitySpec(; L=0.5, frequency=197.0e6, strength=0.003, phase=0.2, gamma0=3.2, q...)),
                         ("crab cavity L 0.5", q -> CrabCavitySpec(; L=0.5, frequency=197.0e6, strengthX=0.002, strengthY=-0.001, gamma0=3.2, q...))),
            (pl, q) in (("x", (; x_pitch=p)), ("y", (; y_pitch=p)))
            push!(out, ("pitch $(p) $(pl): $(lab)", f(q)))
        end
    elseif name == "pitch_inside"  # inside 10 mrad: CPU against CUDA on the pitched frame (RV2-12's quantum)
        for p in (1.0e-3, 3.0e-3, 5.0e-3, 7.0e-3, 0.0099)
            push!(out, ("pitch $(p): sextupole L 0.25 k2 6 nst 2, x", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)))
            push!(out, ("pitch $(p): sextupole L 3 k2 20 nst 6, y", SextupoleSpec(L=3.0, k2=20.0, nst=6, y_pitch=p)))
            push!(out, ("pitch $(p): quadrupole L 3 k1 0.5 nst 8, x and y", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)))
        end
    elseif name == "face"          # the removed Float32 face cause: faced curved bodies in rolled frames
        for (e, t) in ((0.1, 0.3), (0.3, 0.3), (0.5, 0.1), (0.1, 1.0e-3), (0.05, 0.5)), a in (0.1, 0.5)
            push!(out, ("face e $(e) tilt $(t) angle $(a)", SBendSpec(L=1.0, angle=a, e1=e, e2=e, tilt=t)))
        end
        push!(out, ("face e 0.1 tilt 0.3 angle 0.1, nst 4 o4", SBendSpec(L=1.0, angle=0.1, e1=0.1, e2=0.1, tilt=0.3, nst=4, integrator_order=4)))
        push!(out, ("face e 0.2 tilt 0.3 angle 0.3 k1 0.5", SBendSpec(L=2.0, angle=0.3, k1=0.5, e1=0.2, e2=0.2, tilt=0.3, nst=4)))
    elseif name == "wide_beam"     # F7's finding 2: a wide Float64 strong beam, the reader's particles near its axis
        for eta in (0.01, 0.05, 0.1, 0.2, 0.5, 0.8), kbb in (1.0e-4, 1.0e-6)
            push!(out, ("wide beam eta $(eta) kbb $(kbb) sigma 1 mm", near_round(eta; s=1.0e-3, kbb=kbb)))
        end
    elseif name == "near_round_w"  # unit W's item 3: the near-round declaration across eta, the new blend and outer edge, the tails
        for eta in (1.5e-4, 2.0e-4, 2.7e-4, 3.0e-4, 5.0e-4, 1.0e-3, 5.0e-3, 0.02, 0.08, 0.12, 0.19), s in (100.0e-6, 100.0e-6 / 6)
            push!(out, ("near round eta $(eta) sigma $(round(s * 1e6; digits=2)) um", near_round(eta; s=s)))
        end
    elseif name == "near_round"    # the near-round declaration: eta dense, the set's beams and narrow ones
        for eta in (2.0e-4, 3.0e-4, 5.0e-4, 1.0e-3, 2.0e-3, 5.0e-3, 0.01, 0.02, 0.05, 0.08, 0.1, 0.12, 0.15, 0.19, 0.25)
            push!(out, ("near round eta $(eta) sigma 100 um", near_round(eta)))
            push!(out, ("near round eta $(eta) sigma 100/6 um (tails)", near_round(eta; s=100.0e-6 / 6)))
            push!(out, ("near round eta $(eta) sigma 100/12 um (far tails)", near_round(eta; s=100.0e-6 / 12)))
        end
    else
        error("no scan $(name)")
    end
    return out
end
