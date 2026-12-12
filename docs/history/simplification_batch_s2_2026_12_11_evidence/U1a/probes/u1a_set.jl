# jl-U1a --project=. --threads=4 u1a_set.jl <Float64|Float32> [label substring...] (unit U1a, 2026-12-11): the reader over
# the instance set in one precision, as the suite's rounding file runs it (N 400, CUDA when functional), one line per
# instance flushed as it ends, every RED and NAMED sentence, a declared instance's worst per turn beside its bounds.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
want = ARGS[2:end]
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
inst = with_logger(() -> O._rounding_instances(T), NullLogger())
println("# $(T): $(length(inst)) instances, CUDA ", cuda === nothing ? "inactive" : "active"); flush(stdout)
t_all = time(); nred = 0
for r in inst
    isempty(want) || any(w -> occursin(w, r.label), want) || continue
    t0 = time()
    res = try
        with_logger(NullLogger()) do
            O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=r.arms, cuda=cuda, runtime_label=r.runtime_label)
        end
    catch err
        println("RED  ", r.label, " THREW: ", first(sprint(showerror, err), 400)); global nred += 1; flush(stdout)
        continue
    end
    dying = r.aperture ? Int[] : sort!([t for (t, a) in res.alive if a != res.n])
    red = !isempty(res.violations) || !isempty(dying) || !res.verified || r.turns < 1
    global nred += red
    @printf("%s %-72s %d turns %6.1f s%s\n", red ? "RED " : "ok  ", r.label, r.turns, time() - t0,
            res.declared === nothing ? "" : " [declared]")
    foreach(v -> println("      NAMED ", v), res.named)
    foreach(v -> println("      RED ", v), res.violations)
    isempty(dying) || println("      RED dying at turns $(dying)")
    if res.declared !== nothing
        k = T === Float64 ? 1 : 2
        println("      DECLARED worst (exact, CPU-CUDA): ", join(("t$(t) ($(round(v.d; sigdigits=4)), $(round(v.cc; sigdigits=4)))"
                for (t, v) in sort!(collect(res.declared_worst); by=first)), ", "),
                "; bounds exact $(res.declared.exact_bound[k]), CPU-CUDA $(res.declared.cpu_cuda_bound[k]) [$(res.declared.regime)]")
    end
    flush(stdout)
end
@printf("# %d red, %.2f min\n", nred, (time() - t_all) / 60)
