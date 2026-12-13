# rv3_set_rows.jl (reviewer RV3, 2026-12-13): the rows of the instance set whose labels match a regex, judged as the
# suite's judge does (`rounding_suite_judge`: `_rounding_read` at the row's turns, the suite's 400 particles unless N is
# given, CUDA as the host has it, the `:cpu` rows on the CPU arm; `_rounding_verdict` with the row's turns), with the
# declaration read and its worst reading per turn. A subset of the rounding files' judge for a unit's rows, not a
# substitute for the file. Usage: julia --project=. --threads=4 rv3_set_rows.jl <Float64|Float32> <N> <regex>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
rx = Regex(ARGS[3])
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
all_labels = [r.label for r in with_logger(() -> O._rounding_instances(T), NullLogger())]
labels = filter(l -> occursin(rx, l), all_labels)
rows = with_logger(() -> O._rounding_instances(T; labels=labels), NullLogger())
println("# ", T, " N ", N, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end), ", CUDA ", cuda === nothing ? "inactive" : "active",
        ": ", length(rows), " of ", length(all_labels), " rows match ", repr(ARGS[3])); flush(stdout)
nred = 0
for r in rows
    t0 = time()
    rd = with_logger(NullLogger()) do
        O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=r.arms, cuda=cuda, n=N, runtime_label=r.runtime_label)
    end
    v = O._rounding_verdict(rd; row_turns=r.turns)
    global nred += !v.green
    worst = isempty(rd.declared_worst) ? "" : join(("t$(t) ($(round(x.d; sigdigits=4)), $(round(x.cc; sigdigits=4)))" for (t, x) in sort!(collect(rd.declared_worst); by=first)), ", ")
    @printf("%s %-100s %d turns %.1f s%s\n", v.green ? "ok " : "RED", first(r.label, 100), r.turns, time() - t0,
            rd.declared === nothing ? "" : " [declared: $(join((c.regime for c in O._declared_causes(rd.declared)), " || ")); worst $(worst)]")
    foreach(x -> println("    RED ", first(x, 300)), v.reasons)
    flush(stdout)
end
println("# ", nred, " of ", length(rows), " rows red")
