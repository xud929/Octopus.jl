# R1 probe: every route that builds or rebuilds a bend carries the design of the element it tracks:
# with_overrides (a derived lattice), a BeamLine placement override, a knob through a Lattice, a Float32
# Lattice, a TOML snapshot round trip; each compiled bend's design equal to its numeric twin's, and the track equal.
using Octopus
const O = Octopus
designs(line) = [op.design for op in (compile_runtime(e) for e in line) if op isa O.LatticeMagnet && op.design !== nothing]
B(; h=0.1, b0=0.1, kw...) = SBendSpec(; L=1.0, h=h, b0=b0, k1=0.3, nst=3, integrator_order=4, name="B", kw...)
D = DriftSpec(L=0.5, name="D")
lat = Lattice(BeamLine("R1L", D, B(), D))
twin = Lattice(BeamLine("R1L", D, B(h=0.13, b0=0.12), D))
der = with_overrides(lat, sel"R1L/B" => (h=0.13, b0=0.12))
println("with_overrides: design equals twin's ", designs(der.line) == designs(twin.line), "; differs from source ", designs(der.line) != designs(lat.line))
# a placement override on a line entry
ov = BeamLine("R1L", D, B(), D)
ov2 = with_overrides(Lattice(ov), sel"R1L/B" => (nst=5,))
tw2 = Lattice(BeamLine("R1L", D, B(nst=5), D))
println("with_overrides nst 3 -> 5: design equals twin's ", designs(ov2.line) == designs(tw2.line))
# knob through a Lattice
@knob r1rt.ang = 0.1
kl = Lattice(BeamLine("R1K", D, B(b0=@knob_expr(r1rt.ang)), D); knob_root=:r1rt)
eq = Bool[]
for v in (0.1, 0.17, -0.05)
    set_knob!("r1rt.ang", v)
    push!(eq, designs(kl.line) == designs(Lattice(BeamLine("R1K", D, B(b0=v), D)).line))
end
println("knob through a Lattice: designs equal twins' at each value ", eq)
# Float32 lattice
l32 = O._cross_backend_in_precision(BeamLine("R1F", D, B(), D), Float32)
d32 = designs(l32)
println("Float32 line: design eltype ", typeof(first(first(d32)).C1), "; equals the Float32 element's own ",
        d32 == designs(BeamLine("R1F", DriftSpec{Float32}(L=0.5), O._cross_backend_in_precision(B(), Float32), DriftSpec{Float32}(L=0.5))))
# TOML snapshot round trip
mach = Machine(lat)
back = parse_machine(machine_toml(mach))[:R1L]
println("TOML round trip: designs equal ", designs(back.line) == designs(lat.line))
u = (1e-3, 2e-4, -5e-4, 1e-4, 1e-3, 3e-4)
tr(line) = foldl((c, e) -> compile_runtime(e)(c...), line; init=u)
println("tracks equal after round trip ", tr(back.line) === tr(lat.line), "; derived vs twin ", tr(der.line) === tr(twin.line))
