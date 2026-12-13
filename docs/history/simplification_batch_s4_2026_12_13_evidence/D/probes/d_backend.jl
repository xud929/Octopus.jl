# numactl --cpunodebind=1 --membind=1 jl-D --project=. --threads=4 d_backend.jl (unit D, 2026-12-13): the backend-consistency
# script's per-instance arm (validation/tracking_backend_consistency.jl, "Per instance of the rounding set"), at the gate's
# N (`_cross_backend_particles("gate")`), on the misaligned and declared rows of the set unit D's work reaches (a label
# naming an offset, a pitch, a tilt or roll, a misalignment, a translation, a quarter turn, F7, RV2-10, RV2-12 or many
# steps), both precisions: CPU twice bitwise and CPU against CUDA through `ElementTrackingBackendConsistencyContract`,
# as the script calls it; prints each instance's G summary or note and every violation.
using Octopus, Logging
const O = Octopus
N = O._cross_backend_particles("gate")
seed = O._cross_backend_point_rng().seed
rng_method = O._cross_backend_point_rng().method
pat = r"offset|pitch|tilt|roll|misalign|translat|quarter|F7|RV2-10|RV2-12|steps|faces 0.1 with"
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
println("# tree $(tree); N $(N); CUDA ", O.CUDA.functional() ? "functional" : "not functional")
total = 0; bad = String[]
for T in O._CROSS_BACKEND_POINT_PRECISIONS
    rows = [r for r in with_logger(() -> O._rounding_instances(T), NullLogger()) if r.arms === :both && occursin(pat, r.label)]
    base = O._contract_default_initial_rep(N, T)
    println("-- $(T): $(length(rows)) rows")
    for inst in rows
        label, element, t = inst.label, inst.element, inst.turns
        (element isa O.AbstractTrackOp || element isa ElementSpec{:phase_space_reset}) && continue
        run_on(backend) = (rep = O._contract_rep_for_backend(base, backend); set_global_rng!(seed=seed, method=rng_method);
                           O._cross_backend_track!(rep, element, O._contract_policy(backend), t);
                           backend === CUDABackend && O.CUDA.synchronize(); rep)
        a = run_on(CPUThreadsBackend); b = run_on(CPUThreadsBackend)
        pair = O._cross_backend_agreement(a, b)
        bitwise = all(k -> getfield(pair, k).bitwise, O._COORDINATE_NAMES)
        result = with_logger(NullLogger()) do
            validate(ElementTrackingBackendConsistencyContract(; line=element isa Tuple ? element : (element,), initial_rep=base,
                n_particles=N, turns=t, backend_a=CPUThreadsBackend, backend_b=CUDABackend, seed=seed, rng_method=rng_method))
        end
        judged = result.metrics[:rounding_judged] === true
        v = judged ? result.metrics[:rounding_violations] : String[]
        global total += 1
        bitwise || push!(bad, "$(label) [$(T)]: CPU/CPU not bitwise")
        append!(bad, v)
        judged || push!(bad, "$(label) [$(T)]: NOT JUDGED: " * result.metrics[:rounding_note])
        println("  ", rpad(label, 72), " t=", t, " ", bitwise ? "bitwise" : "NOT BITWISE", " ",
                judged ? result.metrics[:rounding_summary] : result.metrics[:rounding_note])
        foreach(x -> println("      VIOLATION ", first(x, 300)), v)
        flush(stdout)
    end
end
println("# $(total) instances; ", isempty(bad) ? "every one bitwise on CPU/CPU and within G (or its declared CPU-against-CUDA bound)" :
        "$(length(bad)) problem(s):\n  " * join(bad, "\n  "))
