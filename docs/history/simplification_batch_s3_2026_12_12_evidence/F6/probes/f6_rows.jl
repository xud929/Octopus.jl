# Unit F6 (rounding simplification batch, third session, 2026-12-12), PROBE ONLY: every strong-beam row of the
# instance set in Float32 (`_rounding_instances(Float32)`: labels naming a strong beam, the cuda.jl lines and the
# composed line) and the near-round rows of reviewer R's scan the set does not hold (eta 0.03, 0.07) with a few more
# across the Float32 Faddeeva range (eta 0.04, 0.06, 0.08, 0.15), read by THE reader `_rounding_read` (both arms when
# F6_ARMS=both and CUDA works, every turn up to the row's, F6_N particles), under a Float32 Faddeeva variant or kick
# decomposition of f6_variants.jl (F6_VARIANT, installed at top level before anything is tracked).
# Per row and turn: X per arm = max over coordinates of d / (C_A(P) max(envX, 1)) (envX lazy: where the reader did not
# run it, d / C_A, an upper bound of the reading), G = max cc / (32 max(envT, 1)) (envT lazy likewise); the reader's
# violations and NAMED lines printed.
# Env: F6_VARIANT [src], F6_N [2000], F6_ARMS [both|cpu], F6_ONLY (regex on the label), F6_EXTRA [1].
# Run: F6_VARIANT=<v> numactl --cpunodebind=0 --membind=0 jl-F6 --project=. --threads=4 f6_rows.jl
using Octopus, Printf, Logging
const O = Octopus
include(joinpath(@__DIR__, "f6_variants.jl"))
include(joinpath(@__DIR__, "f6_candidates.jl"))
const VARIANT = get(ENV, "F6_VARIANT", "src")
const NPART = parse(Int, get(ENV, "F6_N", "2000"))
const ARMS = Symbol(get(ENV, "F6_ARMS", "both"))
const ONLY = get(ENV, "F6_ONLY", "")
const EXTRA = get(ENV, "F6_EXTRA", "1") == "1"
f6_install!(VARIANT)

const STRONG = r"strong beam|cuda\.jl|composed line"
function f6_row_list()
    insts = Logging.with_logger(() -> O._rounding_instances(Float32), Logging.NullLogger())
    rows = [r for r in insts if occursin(STRONG, r.label)]
    if EXTRA
        near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
            sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
        for eta in (0.03, 0.04, 0.06, 0.07, 0.08, 0.15)
            O._rounding_add!(rows, "F6 extra: strong beam near round, eta $(eta)", O._cross_backend_in_precision(near_round(eta), Float32))
        end
    end
    isempty(ONLY) || (rows = [r for r in rows if occursin(Regex(ONLY), r.label)])
    return rows
end

nan1(v) = isnan(v) ? 1.0 : max(v, 1.0)
function f6_read_all()
    cuda = nothing
    if ARMS === :both
        cuda = try
            O.CUDA.functional() ? O._contract_policy(CUDABackend) : nothing
        catch
            nothing
        end
    end
    rows = f6_row_list()
    println("F6 rows: variant ", VARIANT, ", ", length(rows), " rows, N = ", NPART, ", arms ", ARMS, ", CUDA ",
            cuda === nothing ? "off" : "on", ", threads ", Threads.nthreads())
    worst = (x=0.0, g=0.0, xl="", gl="")
    nviol = 0
    for inst in rows
        t0 = time()
        r = try
            Logging.with_logger(Logging.NullLogger()) do
                O._rounding_read(inst.label, inst.element, Float32; turns=max(inst.turns, 1),
                                 arms=(cuda === nothing ? :cpu : inst.arms), cuda=cuda, n=NPART,
                                 runtime_label=inst.runtime_label)
            end
        catch err
            println("ROW | ", inst.label, " | THREW ", first(sprint(showerror, err), 300))
            nviol += 1
            continue
        end
        for t in sort!(unique([row.t for row in r.rows]))
            rs = [row for row in r.rows if row.t == t]
            xc = maximum(row.d_cpu / (row.C_A * nan1(row.envX)) for row in rs)
            kc = rs[argmax([row.d_cpu / (row.C_A * nan1(row.envX)) for row in rs])]
            xg = all(isnan(row.d_cuda) for row in rs) ? NaN : maximum(row.d_cuda / (row.C_A * nan1(row.envX)) for row in rs if !isnan(row.d_cuda))
            g = all(isnan(row.cc) for row in rs) ? NaN : maximum(row.cc / (32 * nan1(row.envT)) for row in rs if !isnan(row.cc))
            envx = any(!isnan(row.envX) for row in rs) ? "run" : "lazy"
            dec = r.declared === nothing ? "" : " | DECLARED $(r.declared.regime) (not this unit's: X read against its bounds by the reader)"
            @printf("ROW | %-75s | t %d | X cpu %.3f (%s %.3g ulps) | X cuda %.3f | G %.3f | envX %s | %.1f s%s\n",
                    inst.label, t, xc, kc.c, kc.d_cpu, xg, g, envx, time() - t0, dec)
            if r.declared === nothing && (xc > worst.x || (!isnan(xg) && xg > worst.x))
                worst = (x=max(xc, isnan(xg) ? 0.0 : xg), g=worst.g, xl="$(inst.label) t$(t)", gl=worst.gl)
            end
            if !isnan(g) && g > worst.g
                worst = (x=worst.x, g=g, xl=worst.xl, gl="$(inst.label) t$(t)")
            end
        end
        foreach(v -> println("      RED ", v), r.violations)
        foreach(v -> println("      NAMED ", v), r.named)
        isempty(r.violations) || (nviol += 1)
        flush(stdout)
    end
    @printf("F6 WORST | variant %s | N %d | X %.3f over the undeclared rows (%s) | G %.3f (%s) | rows with violations %d\n",
            VARIANT, NPART, worst.x, worst.xl, worst.g, worst.gl, nviol)
end
f6_read_all()
