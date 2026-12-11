# R2 probe: since 6922bcf the large-step warning keys on the kick's dipole whatever BEND, so an `:exact` bend (the
# default bend_model; b0 = h in the exact map, BEND = true, no drift-kick body) given a small dipole field ERROR in
# kn[1] warns about "its drift-kick body's design term" and advises "bend_model = :exact", while the same bend without
# the error is silent; does its beam live? 6922bcf vs 11fcb09-era behaviour: run on NEW and PREO4 (both 6922bcf+),
# and BASE (53aa7dc, no warning at all) for survival only.
using Octopus, Logging
const O = Octopus
using Test: TestLogger
warns(spec) = begin
    l = TestLogger()
    with_logger(l) do
        compile_runtime(spec)
    end
    [r for r in l.logs if r.level == Logging.Warn && occursin("design term", string(r.message))]
end
alive(spec, passes) = begin
    op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        compile_runtime(spec)
    end
    rep = O._contract_default_initial_rep(400, Float64)
    track!(rep, (op,), passes; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:400)
end
for (label, kw) in (("angle 1.2 k1 1.0 nst 1", (; L=1.0, angle=1.2, k1=1.0, nst=1)),
                    ("angle 0.5 k1 2.0 nst 1", (; L=1.0, angle=0.5, k1=2.0, nst=1)),
                    ("angle 0.3 L 3 k1 0.5 nst 2", (; L=3.0, angle=0.3, k1=0.5, nst=2)),
                    ("angle 1.0 nst 1 (pure dipole)", (; L=1.0, angle=1.0, nst=1)))
    for err in (0.0, 1.0e-6, -1.0e-4)
        spec = SBendSpec(; kw..., kn=(err,), integrator_order=4, bend_fringe=false)   # bend_model = :exact, the default
        op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
            compile_runtime(spec)
        end
        w = try warns(spec) catch e; ["?"] end
        msg = isempty(w) || w[1] == "?" ? "" : string(w[1].message)
        println(rpad(label, 32), " kn[1] ", rpad(err, 8), " BEND ", typeof(op).parameters[9], " warns ", length(w),
                isempty(msg) ? "" : " (says 'its drift-kick body' $(occursin("drift-kick body", msg)), advises :exact $(occursin("bend_model = :exact", msg)))",
                "  exact-model beam alive after 3 passes ", alive(spec, 3), "/400")
    end
end
