# R2 addendum probe: 19e564e's condition, the kick carries the frame's turn (|K0| >= h/2) whatever b0. Grid of order-4
# curved magnets whose dipole is split between the exact map (b0 = f h) and the kick (K0 = (1 - f) h), and of
# mismatched ones (b0 = 0, K0 = c h): does the warning fire, what is q, and does the class point's beam (400
# particles) survive 3 and 100 passes, against the `:exact` twin (the same total dipole in the map, no kick dipole)?
# Run on NEW (19e564e's condition) and O4T (2f4c92c: any nonzero kick dipole) and compare.
using Octopus, Logging, Test
const O = Octopus
warns(spec) = begin
    l = Test.TestLogger()
    with_logger(l) do
        compile_runtime(spec)
    end
    count(r -> r.level == Logging.Warn && occursin("design term", string(r.message)), l.logs)
end
alive(spec, passes) = begin
    op = with_logger(NullLogger()) do
        compile_runtime(spec)
    end
    rep = O._contract_default_initial_rep(400, Float64)
    track!(rep, (op,), passes; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:400)
end
for h in (0.6, 0.8, 1.0, 1.2), nst in (1, 2), k1 in (0.0, 0.5, -0.5), (lab, b0f, K0f) in (
        ("f 0", 0.0, 1.0), ("f 0.25", 0.25, 0.75), ("f 0.4", 0.4, 0.6), ("f 0.5", 0.5, 0.5), ("f 0.55", 0.55, 0.45),
        ("f 0.6", 0.6, 0.4), ("f 0.75", 0.75, 0.25), ("b0 0, K0 0.45h", 0.0, 0.45), ("b0 0, K0 0.3h", 0.0, 0.3))
    spec = MultipoleSpec(L=1.0, h=h, b0=b0f * h, kn=k1 == 0 ? (K0f * h,) : (K0f * h, k1), nst=nst, integrator_order=4)
    twin = MultipoleSpec(L=1.0, h=h, b0=(b0f + K0f) * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=4)
    op = with_logger(NullLogger()) do
        compile_runtime(spec)
    end
    q = Float64(O._dk_design_term(op))
    println("h ", h, " nst ", nst, " k1 ", k1, " ", rpad(lab, 15), " BEND ", rpad(string(typeof(op).parameters[9]), 10),
            " q ", round(q; sigdigits=3), " warns ", warns(spec), " alive3 ", alive(spec, 3), " alive100 ", alive(spec, 100),
            " twin alive3 ", alive(twin, 3), " twin alive100 ", alive(twin, 100))
end
