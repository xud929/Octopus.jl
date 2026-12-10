# CPU against CUDA at the class point (ElementTrackingBackendConsistencyContract, 2000 particles, 3 turns) for unit WB's
# regime rows and their neighbours, both precisions: the judged class, its regime, the summary and any violation.
using Octopus
const O = Octopus
labels = ["sbend angle 1e-5, no pole faces", "sbend angle 1e-7, no pole faces", "sbend angle 1e-9, no pole faces",
          "straight-frame bend b0 2e-9", "weak curved frame h 2e-5, b0 1.1e-5 (departure form)",
          "weak curved frame h 2e-5, b0 0.9e-5 (frame-arc form)", "bend of angle 1e-9, pole faces at the 0.1 rad edge",
          "bend of angle 1e-9, pole faces at the 0.5 rad edge", "sbend pole faces 0.1", "drift curved",
          "sbend at the 1.2 rad per pass edge", "sbend fringe ref_tilt"]
extra = [("sbend angle 1e-3 (extra)", SBendSpec(L=0.5, angle=1.0e-3)), ("sbend angle 0.1 (extra)", SBendSpec(L=0.5, angle=0.1)),
         ("h 0.3 b0 0.14 L 2 (extra)", SBendSpec(L=2.0, h=0.3, b0=0.14)), ("h 0.3 b0 0.16 L 2 (extra)", SBendSpec(L=2.0, h=0.3, b0=0.16)),
         ("straight b0 0.1 L 2 (extra)", SBendSpec(L=2.0, h=0.0, b0=0.1)),
         ("combined 0.1 order 4 (extra)", SBendSpec(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4))]
for T in (Float64, Float32)
    rows = O._cross_backend_regime_instances(T)
    items = Any[(l, only(r for r in rows if r.label == l).element) for l in labels]
    append!(items, [(l, O._cross_backend_in_precision(s, T)) for (l, s) in extra])
    for (label, el) in items
        r = validate(ElementTrackingBackendConsistencyContract(; line=(el isa Tuple ? el : (el,)),
                     initial_rep=O._contract_default_initial_rep(2000, T), n_particles=2000, turns=3,
                     backend_a=CPUThreadsBackend, backend_b=CUDABackend))
        println(rpad(label, 56), " ", T, " judged=", r.metrics[:rounding_class_judged], " passed=", r.passed)
        println("    summary: ", r.metrics[:rounding_class_summary])
        v = get(r.metrics, :rounding_class_violations, String[])
        isempty(v) || println("    VIOLATIONS: ", v)
    end
end
