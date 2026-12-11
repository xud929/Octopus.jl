# R1 probe: the same map. Each instance compiled in BigFloat (256 bits), Float64 and Float32 on this tree;
# a fixed particle set (incl. dead / unphysical) tracked 3 passes; the outputs written as exact strings so
# the base and the new tree can be diffed: BigFloat must be bitwise (the kernel's algebra unchanged and
# a BigFloat element's design formed with the kernel's own forms), Float64/Float32 within rounding and
# with an identical loss (NaN) pattern.
# run: jl-R1 --project=<tree> samemap.jl <out.tsv>
using Octopus
const O = Octopus
out = ARGS[1]
specs = Any[
  ("sbend single step", () -> SBendSpec(L=1.0, angle=0.1, nst=4)),
  ("sbend o2 nst3 k1", () -> SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3)),
  ("sbend o4 nst3 k1", () -> SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4)),
  ("sbend o4 nst1 k1 large", () -> SBendSpec(L=1.0, angle=1.2, k1=0.1, nst=1, integrator_order=4)),
  ("negative L o4", () -> SBendSpec(L=-0.5, h=0.1, b0=0.1, k1=0.2, nst=2, integrator_order=4)),
  ("negative L single", () -> SBendSpec(L=-0.5, h=0.1, b0=0.12)),
  ("straight frame b0 o4", () -> SBendSpec(L=1.0, h=0.0, b0=0.1, k1=0.2, nst=2, integrator_order=4)),
  ("straight frame b0 single", () -> SBendSpec(L=1.0, h=0.0, b0=0.1)),
  ("quad with b0", () -> QuadrupoleSpec(L=0.5, k1=0.3, b0=0.02, nst=4)),
  ("quad with b0 o4", () -> QuadrupoleSpec(L=0.5, k1=0.3, b0=0.02, nst=4, integrator_order=4)),
  ("direct branch single 2rad", () -> SBendSpec(L=1.0, angle=2.0)),
  ("direct branch o4 3rad nst1", () -> SBendSpec(L=1.0, angle=3.0, k1=0.05, nst=1, integrator_order=4)),
  ("quarter turn edge single 1.5707", () -> SBendSpec(L=1.0, angle=1.5707)),
  ("weak field b0=h/3", () -> SBendSpec(L=0.5, h=0.3, b0=0.1, bend_fringe=false)),
  ("tie b0=h/2", () -> SBendSpec(L=0.5, h=0.3, b0=0.15, bend_fringe=false)),
  ("tie 2h-b0=h/16", () -> SBendSpec(L=0.5, h=0.32, b0=0.62, bend_fringe=false)),
  ("b0=2h F-161", () -> SBendSpec(L=2.0, h=0.3, b0=0.6, bend_fringe=false)),
  ("b0=-h", () -> SBendSpec(L=1.0, h=0.1, b0=-0.1, k1=0.1, nst=2, integrator_order=4)),
  ("faces fringe", () -> SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, e1=0.05, e2=0.08, fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, integrator_order=4)),
  ("faces sad", () -> SBendSpec(L=1.0, angle=0.1, nst=3, e1=0.05, e2=0.08, fint1=0.5, hgap1=0.02, bend_fringe_model=:sad)),
  ("misaligned tilted", () -> SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, x_offset=1e-4, y_offset=-2e-4, tilt=0.01, x_pitch=1e-5)),
  ("ref_tilt", () -> SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, ref_tilt=0.3)),
  ("dk o2", () -> SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
  ("dk o4 nst3", () -> SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick)),
  ("dk o4 k1 k2 curved potential", () -> SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
  ("dk h0.1 b0 0.12", () -> SBendSpec(L=1.0, h=0.1, b0=0.12, nst=4, bend_model=:drift_kick)),
  ("dk window edge K0=h/2", () -> MultipoleSpec(L=0.5, h=0.1, kn=(0.05, 0.3), nst=4)),
  ("dk window edge K0=3h/2", () -> MultipoleSpec(L=0.5, h=0.1, kn=(0.15, 0.3), nst=4, integrator_order=4)),
  ("dk outside window K0=0.16", () -> MultipoleSpec(L=0.5, h=0.1, kn=(0.16, 0.3), nst=4, integrator_order=4)),
  ("dk design does not exist (big kick)", () -> MultipoleSpec(L=1.0, h=1.0, kn=(1.4,), nst=1, integrator_order=4)),
  ("dk faces misaligned", () -> SBendSpec(L=1.0, angle=0.1, k1=0.2, nst=3, integrator_order=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02, x_offset=1e-4, tilt=0.01)),
  ("tiny h b0", () -> SBendSpec(L=1.0, h=1.0e-30, b0=1.0e-30, k1=0.1, nst=2)),
  ("tiny h b0 o4", () -> SBendSpec(L=1.0, h=1.0e-30, b0=2.0e-30, k1=0.1, nst=2, integrator_order=4)),
  ("h tiny b0 normal", () -> SBendSpec(L=1.0, h=1.0e-40, b0=0.1, k1=0.1, nst=2)),
  ("subnormal f32 h", () -> SBendSpec(L=1.0, h=1.0e-42, b0=1.0e-42, k1=0.1, nst=2)),
]
parts = [(0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1e-3, 2e-4, 5e-4, 1e-4, 1e-2, 3e-3), (-2e-3, -1e-4, 3e-4, -2e-4, 0.0, -5e-3),
         (1e-2, 3e-2, -1e-2, 2e-2, 0.1, 0.05), (0.0, 0.5, 0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.2, 0.0, 0.0),
         (0.0, 0.9, 0.0, 0.5, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, 0.0, -0.999), (0.0, 0.0, 0.0, 0.0, 0.0, -1.0),
         (3.0, 0.0, 0.0, 0.0, 0.0, 0.0), (-20.0, 0.1, 0.0, 0.0, 0.0, 0.0), (NaN, 0.0, 0.0, 0.0, 0.0, 0.0),
         (1e-300, 1e-300, 0.0, 0.0, 0.0, 0.0), (0.0, -0.3, 0.0, 0.0, 0.0, 0.2)]
open(out, "w") do io
    for (label, mk) in specs
        for T in (BigFloat, Float64, Float32)
            res = try
                setprecision(BigFloat, 256) do
                    spec = O._cross_backend_in_precision(mk(), T)
                    op = compile_runtime(spec)
                    rows = String[]
                    for (ip, p) in enumerate(parts)
                        v = T.(p)
                        for pass in 1:3
                            v = op(v...)
                        end
                        push!(rows, string(label, "\t", T, "\t", ip, "\t", join((T === BigFloat ? string(c) : repr(c) for c in v), "\t")))
                    end
                    rows
                end
            catch err
                [string(label, "\t", T, "\tERR\t", sprint(showerror, err)[1:min(end, 200)])]
            end
            foreach(r -> println(io, r), res)
        end
    end
end
println("wrote ", out)
