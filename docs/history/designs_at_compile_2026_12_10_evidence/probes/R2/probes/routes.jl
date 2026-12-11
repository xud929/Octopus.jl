# R2 probe: unit O4's design reads the kick's content (kn, ks, the curved potential): every rebuild route of a
# drift-kick bend whose CONTENT moves carries the design of the element it tracks: a knob on k1 through a Lattice,
# with_overrides on k2 and ks, the Float32 precision helper, a TOML snapshot round trip; each design equal to its
# numeric twin's, the track equal (R1's routes.jl moved b0/h on the exact bend).
using Octopus
const O = Octopus
designs(line) = [op.design for op in (compile_runtime(e) for e in line) if op isa O.LatticeMagnet && op.design !== nothing]
B(; k1=0.3, k2=2.0, ks=(), kw...) = MultipoleSpec(; L=1.0, h=0.2, kn=(0.2, k1, k2), ks=ks, nst=3, integrator_order=4, name="B", kw...)
D = DriftSpec(L=0.5, name="D")
lat = Lattice(BeamLine("R2L", D, B(), D))
@assert typeof(compile_runtime(B())).parameters[9] === :drift_kick
for (lab, ov, tw) in (("k2 2 -> 7", (kn=(0.2, 0.3, 7.0),), B(k2=7.0)), ("k1 0.3 -> -0.4", (kn=(0.2, -0.4, 2.0),), B(k1=-0.4)),
                      ("ks (0, 0.05)", (ks=(0.0, 0.05),), B(ks=(0.0, 0.05))), ("nst 3 -> 5", (nst=5,), B(nst=5)))
    der = with_overrides(lat, sel"R2L/B" => ov)
    twin = Lattice(BeamLine("R2L", D, tw, D))
    println("with_overrides ", rpad(lab, 14), ": design equals twin's ", designs(der.line) == designs(twin.line),
            "; differs from source ", designs(der.line) != designs(lat.line))
end
@knob r2rt.k1 = 0.3
kl = Lattice(BeamLine("R2K", D, B(k1=@knob_expr(r2rt.k1)), D); knob_root=:r2rt)
eq = Bool[]; dif = Any[]
for v in (0.3, 1.1, -0.7, 0.0)
    set_knob!("r2rt.k1", v)
    push!(eq, designs(kl.line) == designs(Lattice(BeamLine("R2K", D, B(k1=v), D)).line))
    push!(dif, designs(kl.line)[1][2])
end
println("knob on k1 through a Lattice: designs equal twins' at each value ", eq, "; P_end per value ", dif)
l32 = O._cross_backend_in_precision(BeamLine("R2F", D, B(), D), Float32)
println("Float32 line: design eltype ", typeof(designs(l32)[1][2]), "; equals the Float32 element's own ",
        designs(l32) == designs(BeamLine("R2F", DriftSpec{Float32}(L=0.5), O._cross_backend_in_precision(B(), Float32), DriftSpec{Float32}(L=0.5))))
mach = Machine(lat)
back = parse_machine(machine_toml(mach))[:R2L]
println("TOML round trip: designs equal ", designs(back.line) == designs(lat.line))
u = (1e-3, 2e-4, -5e-4, 1e-4, 1e-3, 3e-4)
tr(line) = foldl((c, e) -> compile_runtime(e)(c...), line; init=u)
println("tracks equal after round trip ", tr(back.line) === tr(lat.line))
# a TrackingTask whose knob moves between executes recompiles the design
set_knob!("r2rt.k1", 0.3)
task = TrackingTask(kl; policy=CPUThreadsExecutionPolicy())
rep() = Phase6DRep([1e-3], [2e-4], [-5e-4], [1e-4], [1e-3], [3e-4])
r1 = rep(); execute!(task, r1; turns=1)
set_knob!("r2rt.k1", 1.1)
r2 = rep(); execute!(task, r2; turns=1)
twin = TrackingTask(Lattice(BeamLine("R2K", D, B(k1=1.1), D)); policy=CPUThreadsExecutionPolicy())
r3 = rep(); execute!(twin, r3; turns=1)
println("TrackingTask after a knob move tracks as its twin ", coordinate_arrays(r2) == coordinate_arrays(r3), "; moved ", coordinate_arrays(r1) != coordinate_arrays(r2))
reset_knobs!()
