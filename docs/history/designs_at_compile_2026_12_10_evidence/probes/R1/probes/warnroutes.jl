# R1 probe: the warning through the curved potential (k2: NC > 0) and a MAD-X translation at method 4, nst 1.
using Octopus, Test, Logging
const O = Octopus
nw(f) = count(l -> l.level == Logging.Warn && occursin("design term", string(l.message)), Test.collect_test_logs(f)[1])
s = SBendSpec(L=1.0, angle=0.8, k1=0.3, k2=2.0, nst=1, integrator_order=4, bend_model=:drift_kick)
op = compile_runtime(s)
println("curved potential: NC ", typeof(op).parameters[7], " BEND ", typeof(op).parameters[9], " q ", O._dk_design_term(op), " warns ", nw(() -> compile_runtime(s)))
work = mktempdir()
tr = translate_madx("/tmp/claude-octopus-s9d/R1/madx/big.madx"; output=joinpath(work, "big.jl"), nst=1, integrator_order=4, sequence="ring")
line = tr.lattice.line
n = nw(() -> [compile_runtime(e) for e in line])
ops = [compile_runtime(e) for e in line]
for op in ops
    op isa O.LatticeMagnet && typeof(op).parameters[3] > 0 && println("madx: BEND ", typeof(op).parameters[9], " ORDER ", typeof(op).parameters[4], " q ", O._dk_design_term(op))
end
println("madx translation compile warns ", n)
n2 = nw(() -> execute!(TrackingTask(tr.lattice; loss_report=false), Phase6DRep([1e-4], [0.0], [1e-4], [0.0], [0.0], [0.0]); turns=1))
println("madx through a TrackingTask warns ", n2)
