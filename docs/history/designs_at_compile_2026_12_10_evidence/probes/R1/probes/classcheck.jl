# R1 probe: CPU against CUDA within the declared cross-backend rounding class, on instances the units did not
# run (the same-map set: L < 0, the quarter-turn edge, the direct branch, ties, straight frames, misaligned and
# tilted wrappers, ref_tilt, the dk window edges, the curved potential, a dk body with faces + misalignment),
# 2000 particles of the contract's beam, the class's turns, both precisions; the official readers
# (`_tracked_rounding_class`, `_cross_backend_agreement`, `_cross_backend_violations`).
using Octopus
const O = Octopus
specs = Any[
  ("sbend o4 nst3 k1", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4)),
  ("sbend o4 nst1 k1 1.2rad", SBendSpec(L=1.0, angle=1.2, k1=0.1, nst=1, integrator_order=4)),
  ("negative L o4", SBendSpec(L=-0.5, h=0.1, b0=0.1, k1=0.2, nst=2, integrator_order=4)),
  ("negative L single", SBendSpec(L=-0.5, h=0.1, b0=0.12)),
  ("straight frame b0 o4", SBendSpec(L=1.0, h=0.0, b0=0.1, k1=0.2, nst=2, integrator_order=4)),
  ("quad with b0 o4", QuadrupoleSpec(L=0.5, k1=0.3, b0=0.02, nst=4, integrator_order=4)),
  ("direct branch single 2rad", SBendSpec(L=1.0, angle=2.0)),
  ("quarter turn single 1.5", SBendSpec(L=1.0, angle=1.5)),
  ("tie b0=h/2", SBendSpec(L=0.5, h=0.3, b0=0.15, bend_fringe=false)),
  ("tie 2h-b0=h/16", SBendSpec(L=0.5, h=0.32, b0=0.62, bend_fringe=false)),
  ("b0=-h o4", SBendSpec(L=1.0, h=0.1, b0=-0.1, k1=0.1, nst=2, integrator_order=4)),
  ("faces fringe o4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, e1=0.05, e2=0.08, fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, integrator_order=4)),
  ("misaligned tilted o4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, x_offset=1e-4, y_offset=-2e-4, tilt=0.01, x_pitch=1e-5)),
  ("ref_tilt", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, ref_tilt=0.3)),
  ("dk o4 k1 k2 curved potential", SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
  ("dk window edge K0=h/2", MultipoleSpec(L=0.5, h=0.1, kn=(0.05, 0.3), nst=4)),
  ("dk window edge K0=3h/2 o4", MultipoleSpec(L=0.5, h=0.1, kn=(0.15, 0.3), nst=4, integrator_order=4)),
  ("dk faces misaligned o4", SBendSpec(L=1.0, angle=0.1, k1=0.2, nst=3, integrator_order=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02, x_offset=1e-4, tilt=0.01)),
  ("cf arc bend", SBendSpec(L=2.0, angle=2pi/32, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=pi/32, e2=pi/32, fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02)),
  ("cf arc bend dk", SBendSpec(L=2.0, angle=2pi/32, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=pi/32, e2=pi/32, fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, bend_model=:drift_kick)),
]
nviol = 0; njudged = 0; nnot = 0
for (label, spec) in specs, T in (Float64, Float32)
    specT = O._cross_backend_in_precision(spec, T)
    op = compile_runtime(specT)
    cls = O._tracked_rounding_class(op)
    base = O._contract_default_initial_rep(2000, T)
    cpu = deepcopy(base)
    track!(cpu, (op,), cls.turns; policy=CPUThreadsExecutionPolicy())
    dev = O._contract_rep_for_backend(base, CUDABackend)
    track!(dev, (op,), cls.turns; policy=CUDAExecutionPolicy())
    ag = O._cross_backend_agreement(cpu, dev)
    v = O._cross_backend_violations(cls, ag; label=label)
    worst = maximum(r -> r.ulps_of_scale, values(ag))
    lost = sum(r -> r.lost_one_backend, values(ag))
    if cls.measured
        global njudged += 1
        isempty(v) || (global nviol += 1)
    else
        global nnot += 1
    end
    println(rpad(label, 32), " ", T, " measured ", cls.measured, " bound ", O._cross_backend_bound(cls, T), " turns ", cls.turns,
            " worst ulps of scale ", round(worst; digits=2), " lost on one backend ", lost, isempty(v) ? "" : "  VIOLATION $(v)")
end
println("JUDGED ", njudged, " violations ", nviol, " not judged (UNMEASURED) ", nnot)
