# rv3_solenoid.jl (reviewer RV3, 2026-12-13): unit S's solenoid declaration (b452b492: the pi band bounds the plain
# solenoid alone, a solenoid with multipoles a documented limit) read by the rounding reader `_rounding_read` (CPU arm,
# witness=true, every turn up to the instance's survival turns) at N particles on two families:
#   plain  <L> : the plain straight solenoid, rotation per body step `a` = ks L / 2 on a fine grid across and beside the
#                band (2.6 to 3.8 rad) and a few far angles: does the plain solenoid's A outside the band hold with
#                margin (S's scan read 0.996 at 3.5 rad, L 0.8, Float64, N 2000)?
#   nst1   <L> : a solenoid with a quadrupole of 0.2 at nst 1 (A outside the band by S's scan), inside the band: the
#                documented limit's text says "A at nst 1".
# Per instance: the declaration, the largest ratio d / (C_A(P) max(envX, 1)) over coordinates and turns with its
# coordinate, and the reader's violations.
# Usage: julia --project=<tree> --threads=4 rv3_solenoid.jl <Float64|Float32> <N> <family> <L> [<angle> ...]
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
family = ARGS[3]
L = parse(Float64, ARGS[4])
angles = length(ARGS) >= 5 ? parse.(Float64, ARGS[5:end]) :
         [2.6, 2.7, 2.8, 2.9, 2.95, 3.0, 3.03, 3.05, 3.1, 3.14, 3.2, 3.24, 3.26, 3.3, 3.35, 3.4, 3.45, 3.5, 3.55, 3.6, 3.7,
          3.8, 4.5, 6.0]
println("# pkgdir ", pkgdir(Octopus))
println("# $(T) N $(N) family $(family) L $(L), CPU arm, threads $(Threads.nthreads())")
for a in angles
    spec = family == "plain" ? SolenoidSpec(L=L, ks=2a / L) :
           family == "nst1" ? SolenoidSpec(L=L, ks=2a / (L / 2), kn=(0.0, 0.2), nst=1) : error("no family $(family)")
    el = O._cross_backend_in_precision(spec, T)
    op = only(O._rounding_compiled_ops(el))
    turns = O._rounding_survival_turns(el)
    r = with_logger(NullLogger()) do
        O._rounding_read("$(family) L $(L) a $(a)", el, T; turns=turns, arms=:cpu, n=N, witness=true)
    end
    worst = 0.0; wc = :none; wt = 0
    for row in r.rows
        isnan(row.d_cpu) && continue
        ratio = row.d_cpu / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
        ratio > worst && (worst = ratio; wc = row.c; wt = row.t)
    end
    @printf("a %.2f step %.4f turns %d declared %-5s worst ratio %.3f (%s, turn %d) violations %d\n", a,
            Float64(O._solenoid_step_angle(op)), turns, r.declared === nothing ? "none" : "band", worst, wc, wt,
            length(r.violations))
    foreach(v -> println("    RED ", first(v, 220)), r.violations)
    flush(stdout)
end
