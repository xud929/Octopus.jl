# Reviewer R, second pass (2026-12-11; tree 634d7d3). PROBE ONLY.
# How many runtime ops does one spec compile to? The note's element-boundary scale ("every element boundary ... for a
# single element, its turn ends", recorded by "a hook of the CPU route" at "every element exit") is per spec only if a
# spec is one op on the CPU route; a misaligned, pitched or offset element compiled into several ops would put
# boundaries inside the element, where x + dx is a centimetre.
using Octopus
const O = Octopus
specs = [
    ("sextupole at x_offset 1 cm (R1-8)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=1.0e-2)),
    ("marker y_pitch 1 mrad", MarkerSpec(y_pitch=1.0e-3)),
    ("sbend quarter turn", SBendSpec(L=1.0, h=2.5, b0=2.5)),
    ("pitched sextupole at x_offset 1 cm", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=1.0e-3, x_offset=1.0e-2)),
    ("quad tilt", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, tilt=0.01)),
    ("sbend fringe ref_tilt", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02, e2=0.015, fringe=:all, nst=2, ref_tilt=0.05)),
    ("strong beam 3 slices", GaussianStrongBeamSpec(; thin=O._thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3)), ns=3, sigz=7.0e-3, slice_method=:equal_area)),
]
for (label, s) in specs
    entries = O._runtime_entries(TrackingTask((s,)))
    line = O._physics_line(entries)
    ops = line isa Tuple ? line : (line,)
    println(label, ": ", length(entries), " runtime entr(y/ies); physics line ", length(ops), " op(s): ",
            join((string(nameof(typeof(o))) for o in ops), ", "))
end
