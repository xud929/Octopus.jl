# rv3_solenoid_band.jl (reviewer RV3, 2026-12-13): unit S's widened solenoid band (4ca610d3: the pi-band declaration
# for the plain solenoid and for a solenoid with multipoles at nst 1, from 0.13 rad below pi to 0.16 above it, its exact
# bound 16384 on px and py) read at its edges and at its largest reading by the rounding reader (`_rounding_read`, CPU
# arm, witness=true, every turn up to the survival turns, N particles): the plain straight solenoid and a solenoid with a
# quadrupole of 0.2 at nst 1, L 0.1 / 0.3 / 0.8 / 2.0 m, at rotations per body step on both sides of each edge and at
# pi; and shorter plain solenoids at pi (L 0.05, 0.03), where the band's largest reading (L 0.1, 3012 ulps) set the
# bound. Per instance: the declaration, the largest ratio d / (C_A(P) max(envX, 1)) with its coordinate, the largest
# px / py distance in ulps of their scale, and the reader's violations.
# Usage: julia --project=<tree> --threads=4 rv3_solenoid_band.jl <Float64|Float32> <N>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
println("# pkgdir ", pkgdir(Octopus), "; ", T, " N ", N, ", CPU arm, threads ", Threads.nthreads())
angles = (3.0, 3.01, 3.02, 3.1416, 3.29, 3.30, 3.31, 3.32, 3.33, 3.35)
cases = Tuple{String,Float64,Any}[]
for L in (0.1, 0.3, 0.8, 2.0), a in angles
    push!(cases, ("plain L $(L)", a, SolenoidSpec(L=L, ks=2a / L)))
    push!(cases, ("nst 1 kn 0.2 L $(L)", a, SolenoidSpec(L=L, ks=2a / (L / 2), kn=(0.0, 0.2), nst=1)))
end
for L in (0.05, 0.03)
    push!(cases, ("plain L $(L)", 3.1416, SolenoidSpec(L=L, ks=2 * 3.1416 / L)))
end
for (label, a, spec) in cases
    el = O._cross_backend_in_precision(spec, T)
    op = only(O._rounding_compiled_ops(el))
    turns = O._rounding_survival_turns(el)
    turns < 1 && (@printf("%-20s a %.4f: survives no pass\n", label, a); continue)
    r = with_logger(NullLogger()) do
        O._rounding_read("$(label) a $(a)", el, T; turns=turns, arms=:cpu, n=N, witness=true)
    end
    worst = 0.0; wc = :none; pq = 0.0
    for row in r.rows
        isnan(row.d_cpu) && continue
        ratio = row.d_cpu / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
        ratio > worst && (worst = ratio; wc = row.c)
        row.c in (:px, :py) && (pq = max(pq, row.d_cpu))
    end
    @printf("%-20s a %.4f (step %.4f): %d turns, declared %-5s worst ratio %6.3f (%s), px/py %8.1f ulps, %d violations\n", label,
            a, Float64(O._solenoid_step_angle(op)), turns, r.declared === nothing ? "none" : "band", worst, wc, pq,
            length(r.violations))
    foreach(v -> println("    RED ", first(v, 240)), r.violations)
    flush(stdout)
end
