# rv3_kicked_point.jl (reviewer RV3, 2026-12-13): D's kicked sector bend (L 1 m, b0 = h, k1 0.1, order 2) at one h and
# the step counts given, read by the rounding reader (witness=true, CPU arm, every turn up to the survival turns, N
# particles): per step count the rotation per body step h L / (2 nst), the declaration, the largest ratio d / (C_A(P)
# max(envX, 1)) with its coordinate and turn, and the reader's violations. A narrower companion of rv3_kicked_remedy.jl.
# Usage: julia --project=<tree> --threads=4 rv3_kicked_point.jl <Float64|Float32> <N> <h> <nst> [<nst> ...]
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
h = parse(Float64, ARGS[3])
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", h ", h, ", CPU arm, threads ", Threads.nthreads())
for n in parse.(Int, ARGS[4:end])
    el = O._cross_backend_in_precision(SBendSpec(L=1.0, h=h, b0=h, k1=0.1, nst=n), T)
    turns = O._rounding_survival_turns(el)
    a = h / (2 * n)
    turns < 1 && (@printf("nst %4d: %.4f rad per body step: survives no pass\n", n, a); continue)
    r = with_logger(NullLogger()) do
        O._rounding_read("kicked bend h $(h) nst $(n)", el, T; turns=turns, arms=:cpu, n=N, witness=true)
    end
    worst = 0.0; wc = :none; wt = 0
    for row in r.rows
        isnan(row.d_cpu) && continue
        ratio = row.d_cpu / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
        ratio > worst && (worst = ratio; wc = row.c; wt = row.t)
    end
    @printf("nst %4d: %.4f rad per body step, %d turns, declared %s, worst ratio %.3f (%s, turn %d), %d violations\n", n, a,
            turns, r.declared === nothing ? "none" : join((c.regime for c in O._declared_causes(r.declared)), " || "),
            worst, wc, wt, length(r.violations))
    foreach(v -> println("    RED ", first(v, 260)), r.violations)
    flush(stdout)
end
