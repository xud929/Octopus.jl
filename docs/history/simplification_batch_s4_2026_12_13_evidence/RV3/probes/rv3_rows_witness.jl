# rv3_rows_witness.jl (reviewer RV3, 2026-12-13): named rows of the instance set read as the declarations' testset reads
# a witness (`_rounding_read(...; witness=true)`, the row's turns, the suite's N = 400 or a given N, CUDA as the host
# has it): its declaration, its witness ratio (the largest d / (C_A(P) max(envX, 1)) on a declared coordinate: above 1
# the declaration is needed), the verdict and its reasons. RV3_PRELUDE=<file> includes a prelude first (an `@eval`, this
# process only). Usage: julia --project=. --threads=4 rv3_rows_witness.jl <Float64|Float32> <N> <label> [<label> ...]
using Octopus, Logging, Printf
const O = Octopus
haskey(ENV, "RV3_PRELUDE") && (include(ENV["RV3_PRELUDE"]); println("# prelude: ", ENV["RV3_PRELUDE"]))
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
labels = ARGS[3:end]
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
rows = with_logger(() -> O._rounding_instances(T; labels=labels), NullLogger())
println("# ", T, " N ", N, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end), ", CUDA ", cuda === nothing ? "inactive" : "active")
for r in rows
    t0 = time()
    rd = with_logger(NullLogger()) do
        O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=r.arms, cuda=cuda, n=N, runtime_label=r.runtime_label, witness=true)
    end
    v = O._rounding_verdict(rd; row_turns=r.turns)
    w = rd.witness
    @printf("%s %-90s %d turns %.1f s\n    declared: %s\n    witness %.4f (%s %s, %d turns, envX %.3g, %.4g ulps)\n", v.green ? "ok " : "RED", r.label, r.turns, time() - t0,
            rd.declared === nothing ? "none" : join((c.regime for c in O._declared_causes(rd.declared)), " || "),
            w.ratio, w.arm, w.coordinate, w.turn, w.envX, w.ulps)
    foreach(x -> println("    RED ", first(x, 300)), v.reasons)
    flush(stdout)
end
