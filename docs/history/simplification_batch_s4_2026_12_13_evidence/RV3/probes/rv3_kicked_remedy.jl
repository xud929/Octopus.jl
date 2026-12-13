# rv3_kicked_remedy.jl (reviewer RV3, 2026-12-13): unit D's documented limit of the kicked curved body (8b0be643: "B
# already from 0.8 rad per step with 16 steps ...; more body steps, to 0.6 rad per step or less, read A, at most 0.93 of
# C_A max(envX, 1)"), its remedy applied: a magnet that reads B (D's kicked sector bend, L 1 m, k1 0.1, order 2, b0 = h,
# rotation `a` per body step = h L / (2 nst)) re-stepped at the SAME h with more steps, down to 0.6 rad per step and
# below; and the step angles 0.4 and 0.6 at 32 and 64 steps (D's scan stops at 16). Read by the rounding reader
# (witness=true, CPU arm, every turn up to the survival turns), N particles: per instance the largest ratio d / (C_A(P)
# max(envX, 1)) with its coordinate, and the violations' count. Usage: julia --project=<tree> --threads=4
# rv3_kicked_remedy.jl <Float64|Float32> <N>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", CPU arm, threads ", Threads.nthreads())
bend(h, nst) = SBendSpec(L=1.0, h=h, b0=h, k1=0.1, nst=nst)
cases = Tuple{String,Float64,Int}[]
for (a0, n0, ns) in ((0.8, 16, (16, 22, 32, 64, 128)), (1.3, 8, (8, 18, 26, 52, 104)), (1.553, 4, (4, 11, 16, 32, 64)))
    h = a0 * 2 * n0              # L = 1
    for n in ns
        push!(cases, ("the magnet reading B at $(a0) rad x $(n0) steps (h $(h)), re-stepped", h, n))
    end
end
for a in (0.4, 0.6), n in (32, 64)
    push!(cases, ("step angle $(a) at $(n) steps", a * 2 * n, n))
end
for (label, h, n) in cases
    el = O._cross_backend_in_precision(bend(h, n), T)
    turns = O._rounding_survival_turns(el)
    a = h * 1.0 / (2 * n)
    if turns < 1
        @printf("%-62s nst %4d: %.3f rad per body step: survives no pass\n", label, n, a)
        continue
    end
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, T; turns=turns, arms=:cpu, n=N, witness=true)
    end
    worst = 0.0; wc = :none; wt = 0
    for row in r.rows
        isnan(row.d_cpu) && continue
        ratio = row.d_cpu / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
        ratio > worst && (worst = ratio; wc = row.c; wt = row.t)
    end
    @printf("%-62s nst %4d: %.3f rad per body step, %d turns, declared %s, worst ratio %.3f (%s, turn %d), %d violations\n",
            label, n, a, turns, r.declared === nothing ? "none" :
                "\"" * join((c.regime for c in O._declared_causes(r.declared)), " || ") * "\" on " * join(r.declared.coordinates, ","),
            worst, wc, wt, length(r.violations))
    flush(stdout)
end
