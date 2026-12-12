# rv2_guard_edges2.jl (reviewer RV2, 2026-12-12): rv2_guard_edges.jl's question for unit F2's other moved guards
# (2818aee): the curved body of many steps (64 or more in Float64, 24 in Float32), the drift-kick body's skew content
# (above 0.03 at order 4), the solenoid (within 0.1 rad of pi per body step), the patch (its offset turned by its angles
# above 1 mm). Each spec just outside its guard (undeclared on F2's tree) on magnets or parameter mixes F2's scans did not
# use, read by the rounding reader on the CPU arm (N = 2000, 3 turns): declared or not, violations, the worst
# coordinate. Usage: julia --project=<tree> --threads=4 rv2_guard_edges2.jl
using Octopus, Printf, Logging
const O = Octopus
specs = Any[
    ("many steps: exact sbend L 3 angle 0.3 k1 1, nst 48, o4", SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4), (Float64,)),
    ("many steps: exact sbend L 3 angle 0.3 k1 1, nst 60, o4", SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=60, integrator_order=4), (Float64,)),
    ("many steps: dk body L 2 angle 0.2 k1 0.5, nst 56, o2", SBendSpec(L=2.0, angle=0.2, k1=0.5, nst=56, bend_model=:drift_kick), (Float64,)),
    ("many steps: dk body L 2 angle 0.2 k2 5, nst 60, o4", SBendSpec(L=2.0, angle=0.2, k2=5.0, nst=60, integrator_order=4, bend_model=:drift_kick), (Float64,)),
    ("many steps: exact sbend L 3 angle 0.3 k1 1, nst 20, o4", SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=20, integrator_order=4), (Float32,)),
    ("many steps: dk body L 2 angle 0.2 k2 5, nst 22, o4", SBendSpec(L=2.0, angle=0.2, k2=5.0, nst=22, integrator_order=4, bend_model=:drift_kick), (Float32,)),
    ("skew: dk body L 1 angle 0.3 k1s 0.025, nst 3, o4", SBendSpec(L=1.0, angle=0.3, k1s=0.025, nst=3, integrator_order=4, bend_model=:drift_kick), (Float64, Float32)),
    ("skew: dk body L 2 angle 0.5 k1s 0.02 k1 1, nst 4, o4", SBendSpec(L=2.0, angle=0.5, k1=1.0, k1s=0.02, nst=4, integrator_order=4, bend_model=:drift_kick), (Float64, Float32)),
    ("skew: dk body L 1 angle 0.3 k1s 1, nst 3, o2", SBendSpec(L=1.0, angle=0.3, k1s=1.0, nst=3, integrator_order=2, bend_model=:drift_kick), (Float64, Float32)),
    ("skew: dk body L 1 angle 0.3 k2s 20, nst 3, o2", SBendSpec(L=1.0, angle=0.3, k2s=20.0, nst=3, integrator_order=2, bend_model=:drift_kick), (Float64, Float32)),
    ("solenoid L 2 ks 3.0 (3.0 rad per step)", SolenoidSpec(L=2.0, ks=3.0), (Float64, Float32)),
    ("solenoid L 2 ks 3.27 (3.27 rad per step)", SolenoidSpec(L=2.0, ks=3.27), (Float64, Float32)),
    ("solenoid L 6 ks 1.0 nst 1 (3.0 rad per step)", SolenoidSpec(L=6.0, ks=1.0), (Float64, Float32)),
    ("solenoid L 0.5 ks 12.0 kn (0, 0.2) nst 1 (3.0 rad per step)", SolenoidSpec(L=0.5, ks=12.0, kn=(0.0, 0.2), nst=1), (Float64, Float32)),
    ("solenoid L 0.5 ks 13.08 kn (0, 0.2) nst 1 (3.27 rad per step)", SolenoidSpec(L=0.5, ks=13.08, kn=(0.0, 0.2), nst=1), (Float64, Float32)),
    ("patch: dz 0.018, angle_x 0.05 (0.9 mm)", PatchSpec(dz=0.018, angle_x=0.05), (Float64, Float32)),
    ("patch: dx 0.09, angle_s 0.01 (0.9 mm)", PatchSpec(dx=0.09, angle_s=0.01), (Float64, Float32)),
    ("patch: dz 0.09, angle_y 0.01, angle_x 0.008 (0.9 mm)", PatchSpec(dz=0.09, angle_y=0.01, angle_x=0.008), (Float64, Float32)),
    ("patch: dx 0.03, dy 0.03, dz 0.03, angles 0.03 (0.9 mm)", PatchSpec(dx=0.03, dy=0.03, dz=0.03, angle_x=0.03, angle_y=0.03, angle_s=0.03), (Float64, Float32)),
]
for (label, s, Ts) in specs, T in Ts
    el = O._cross_backend_in_precision(s, T)
    t0 = time()
    r = try
        with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=3, arms=:cpu, n=2000)
        end
    catch err
        println("  ", rpad(string(T), 8), " ", rpad(label, 64), " THREW ", first(sprint(showerror, err), 200)); continue
    end
    j = argmax([x.d_cpu for x in r.rows]); w = r.rows[j]
    @printf("  %-8s %-64s declared %-5s verified %-5s violations %d | worst %8.2f ulps (%s, t%d) (%.0f s)\n",
            string(T), label, r.declared !== nothing, r.verified, length(r.violations), w.d_cpu, w.c, w.t, time() - t0)
    r.declared === nothing || println("      declared: ", first(r.declared.regime, 160))
    foreach(v -> println("      RED ", first(v, 240)), r.violations)
    flush(stdout)
end
