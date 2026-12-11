# Measures (pinned): the per-magnet cost of the proposed warning criterion C3o (section 7 of the note): the off-axis probe
# (1e-4, 0, 1e-4, 0, 0, 0) tracked by `track_particle` through the drift-kick magnet for up to 30 passes and, when it is
# lost at pass k, through its `:exact` twin for up to 2k passes (at most 60); and the compile of the twin it needs, fresh
# (the design memo reset) and at a memo hit; beside the magnet's own fresh compile. Median of repeated timings after a
# warm-up, one thread, CPU, tree 634d7d3.
# Run (from the repository root; pinned, as every timing of this note):
#   numactl --physcpubind=40-47 --membind=0 result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=1 \
#       /tmp/claude-octopus-sn/N/probes/warn_cost_pinned.jl > /tmp/claude-octopus-sn/N/probes/warn_cost_pinned.out 2>&1
using Octopus, Logging, Printf, Statistics
const O = Octopus
quiet(f) = with_logger(f, NullLogger())
build(spec) = quiet(() -> compile_runtime(spec))
pass(op, v) = O.track_particle(op.method, op, v...)
lost(v) = any(x -> !isfinite(x), v) || abs(v[1]) > 1 || abs(v[3]) > 1
# C3o as proposed: lost under the drift-kick model at k <= n while the twin keeps it through 2k passes
function c3o(op, tw; n=30, m=2, amp=1.0e-4)
    v = (amp, 0.0, amp, 0.0, 0.0, 0.0)
    a = v; k = 0
    for j in 1:n
        a = pass(op, a)
        lost(a) && (k = j; break)
    end
    k == 0 && return false
    b = v
    for _ in 1:(m * k)
        b = pass(tw, b)
        lost(b) && return false
    end
    return true
end
med(f, reps) = (f(); median([(@elapsed f()) for _ in 1:reps]))
println("# ", join(ARGS, " "), " threads ", Threads.nthreads(), " julia ", VERSION)
cases = (("SBend L 1, angle 0.6, k1 0.3, nst 4 (kept 30 passes)",
          SBendSpec(L=1.0, angle=0.6, k1=0.3, nst=4, integrator_order=4, bend_model=:drift_kick),
          SBendSpec(L=1.0, angle=0.6, k1=0.3, nst=4, integrator_order=4)),
         ("SBend L 1, angle 0.1, k1 1, nst 8 (kept 30 passes)",
          SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=8, integrator_order=4, bend_model=:drift_kick),
          SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=8, integrator_order=4)),
         ("SBend L 1, angle 1.2, k1 0, nst 1 (R1-1's case)",
          SBendSpec(L=1.0, angle=1.2, nst=1, integrator_order=4, bend_model=:drift_kick),
          SBendSpec(L=1.0, angle=1.2, nst=1, integrator_order=4)))
for (label, spec, twin) in cases
    op, tw = build(spec), build(twin)
    verdict = c3o(op, tw)
    t_c3o = med(() -> c3o(op, tw), 200)
    t_hit = med(() -> build(twin), 50)
    fresh(s) = med(() -> (O._design_memo_reset!(); build(s)), 30)
    t_fresh_twin = fresh(twin)
    t_fresh_dk = fresh(spec)
    println(@sprintf("%-52s C3o %-5s %8.1f us | twin compile: memo hit %8.1f us, fresh %8.1f us | the magnet's fresh compile %8.1f us",
                     label, string(verdict), 1e6 * t_c3o, 1e6 * t_hit, 1e6 * t_fresh_twin, 1e6 * t_fresh_dk))
end
