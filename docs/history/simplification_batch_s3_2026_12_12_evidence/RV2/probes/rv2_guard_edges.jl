# rv2_guard_edges.jl (reviewer RV2, 2026-12-12): unit F2's declared classes' new guard edges (2818aee) read on magnets
# its scans did not use. F2 measured each B's onset on the guard's own quantity with a few instances per guard (the
# pitched frame: two sextupoles and a quadrupole; the translation: the set's sextupole); a B lives in a parameter range,
# so the same quantity on a longer, stronger or other kind of magnet may read B on the A side of the edge. Each spec
# just outside its guard (undeclared, so X judges it) and, for contrast, just inside, read by the rounding reader on the
# CPU arm (`_rounding_read`, N = 2000, 3 turns, the element-boundary scale): declared or not, the violations, the worst
# coordinate's distance from exact in ulps of its scale. Usage: julia --project=<tree> --threads=4 rv2_guard_edges.jl
using Octopus, Printf, Logging
const O = Octopus
specs = Any[
    # the pitched frame: the new guard reads a pitch sine above 1e-4 (up to 1e-2)
    ("pitch 9.9e-5: sextupole L 2 k2 6, x_pitch", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=0.99e-4)),
    ("pitch 9.9e-5: quadrupole L 1 k1 1.5, y_pitch", QuadrupoleSpec(L=1.0, k1=1.5, nst=4, y_pitch=0.99e-4)),
    ("pitch 9.9e-5: octupole L 0.5 k3 300, x_pitch", OctupoleSpec(L=0.5, k3=300.0, nst=4, x_pitch=0.99e-4)),
    ("pitch 9.9e-5: sbend L 2 angle 0.1 k1 0.5, x_pitch", SBendSpec(L=2.0, angle=0.1, k1=0.5, nst=4, x_pitch=0.99e-4)),
    ("pitch 9.9e-5: quadrupole L 3 k1 0.5, x and y pitch", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.7e-4, y_pitch=0.7e-4)),
    ("pitch 5e-5: sextupole L 2 k2 6, x_pitch", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=0.5e-4)),
    ("pitch 2e-4 (inside): sextupole L 2 k2 6, x_pitch", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=2.0e-4)),
    # the translation: the new guard reads an offset above 0.5 mm
    ("offset 0.45 mm: octupole L 0.5 k3 300", OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=0.45e-3, y_offset=0.45e-3)),
    ("offset 0.45 mm: sextupole L 2 k2 20", SextupoleSpec(L=2.0, k2=20.0, nst=4, x_offset=0.45e-3, y_offset=0.45e-3)),
    ("offset 0.45 mm: quadrupole L 1 k1 1.5", QuadrupoleSpec(L=1.0, k1=1.5, nst=4, x_offset=0.45e-3)),
    ("offset 0.45 mm: sbend L 2 angle 0.1 k2 5", SBendSpec(L=2.0, angle=0.1, k2=5.0, nst=4, x_offset=0.45e-3)),
    ("offset 0.3 mm: sextupole L 2 k2 20", SextupoleSpec(L=2.0, k2=20.0, nst=4, x_offset=0.3e-3, y_offset=0.3e-3)),
    ("offset 0.6 mm (inside): sextupole L 2 k2 20", SextupoleSpec(L=2.0, k2=20.0, nst=4, x_offset=0.6e-3, y_offset=0.6e-3)),
    # the near-round strong beam: the new guard reads eta below 0.08
    ("near round eta 0.085", nothing),
    ("near round eta 0.09", nothing),
]
near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
for T in (Float64, Float32)
    for (label, s) in specs
        if s === nothing
            T === Float64 || continue
            s = near_round(parse(Float64, split(label)[end]))
        end
        el = O._cross_backend_in_precision(s, T)
        t0 = time()
        r = with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=3, arms=:cpu, n=2000)
        end
        j = argmax([x.d_cpu for x in r.rows]); w = r.rows[j]
        @printf("  %-8s %-56s declared %-5s verified %-5s violations %d | worst %7.2f ulps (%s, t%d), C_A %.0f (%.0f s)\n",
                string(T), label, r.declared !== nothing, r.verified, length(r.violations), w.d_cpu, w.c, w.t, w.C_A, time() - t0)
        r.declared === nothing || println("      declared: ", r.declared.regime)
        foreach(v -> println("      RED ", first(v, 260)), r.violations)
        flush(stdout)
    end
end
