# R1 probe: is the ESR "kept-whole CompositeLine refused on both trees" a user route? Through a TrackingTask
# (the line expanded at admission) the physics line's segment plan, base vs new, exact and dk, F64/F32.
using Octopus
const O = Octopus
work = mktempdir()
tr = translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output=joinpath(work, "esr.jl"),
                    nst=8, integrator_order=4, sequence="ring")
for T in (Float64, Float32)
    lat = T === Float64 ? tr.lattice.line : O._cross_backend_in_precision(tr.lattice.line, T)
    task = TrackingTask(lat; loss_report=false)
    ents = O._runtime_entries(task)
    ops = O._physics_line(ents)
    n = ops isa Tuple ? length(ops) : 1
    rep = O._contract_rep_for_backend(Phase6DRep((T[0.0] for _ in 1:6)...), CUDABackend)
    plan = O._cuda_segment_plan(O.ResolvedCUDAExecutionPolicy(0, 256, :auto), rep, ops, nothing)
    println("ESR task route ", T, ": physics ops ", n, " (first ", nameof(typeof(ops isa Tuple ? ops[1] : ops)), "), segments ", length(plan.starts),
            ", total bytes ", sum(plan.bytes), ", max segment ", maximum(plan.bytes))
end
