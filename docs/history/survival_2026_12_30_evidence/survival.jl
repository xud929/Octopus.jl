# From the repository root with either source revision activated:
# julia --project=. --threads=4 survival.jl
# Diagnostic replay. Exercise the CPU reader and print measured values, including
# red controls. The permanent suite owns the acceptance assertions.
using Octopus
const O = Octopus
const edge_label = only(filter(s -> occursin("just beyond the survival threshold", s),
                               keys(O._ROUNDING_ROW_TURNS)))

# Rebuild the five straight-body probes explicitly. No member walker or
# survival selector participates in measuring the actual compiled operator.
function peak(op, T, turns)
    worst = 0.0
    for (x, y) in ((0, 0), (1e-4, 0), (-1e-4, 0), (0, 8e-5), (0, -8e-5))
        point = T.((x, 0, y, 0, 0, 0))
        for _ in 1:turns
            point = op(point...)
            all(isfinite, point) || return Inf
            worst = max(worst, abs(point[2]), abs(point[4]))
        end
    end
    return worst
end

function report(T)
    P(s) = O._cross_backend_in_precision(s, T)
    events = Tuple{T,Int,Float64}[]
    function observe(m, t)
        v = O._lattice_survives(m, t)
        push!(events, (m.kn[2], t, v))
        return v
    end
    edge = Base.ScopedValues.with(O._ROUNDING_SURVIVAL => observe) do
        only(O._rounding_instances(T; labels=[edge_label]))
    end
    stages = copy(events)
    empty!(events)
    turn = Base.ScopedValues.with(O._ROUNDING_SURVIVAL => observe) do
        O._rounding_survival_turns(edge.element)
    end
    @assert turn == edge.turns && last(stages, length(events)) == events
    println("edge ", T, " k1=", only(O._rounding_compiled_ops(edge.element)).kn[2],
            " turns=", turn, " search=", length(stages)-length(events),
            " selection=", length(events), " trace=", events)
    args = (L=2.5, k1=2.5, nst=8, integrator_order=4)
    off = (x_offset=0.45e-3, y_offset=0.45e-3)
    q = QuadrupoleSpec(; args...)
    for (name, spec) in (("bare", q), ("direct", QuadrupoleSpec(; args..., off...)),
                         ("single", BeamLine("q", q; off...)),
                         ("marked", BeamLine("qm", q, MarkerSpec(); off...)),
                         ("drift", BeamLine("qd", q, DriftSpec(L=0.01); off...)),
                         ("pair", BeamLine("qq", q, QuadrupoleSpec(L=0.01, k1=1.0); off...)),
                         ("rolled", BeamLine("roll", q; off..., ref_tilt=0.03)))
        el = P(spec)
        op = only(O._rounding_compiled_ops(el))
        probes = [peak(op, T, t) for t in 1:3]
        println("placement ", T, " ", name, " selected=", O._rounding_survival_turns(el),
                " peaks=", probes, " declared=", [O._declared_class(op,t) !== nothing for t in 1:3])
        for n in (400, 2000)
            snapshots = O._rounding_series(el, O._contract_policy(CPUThreadsBackend),
                                           O._contract_default_initial_rep(n, T), 3)
            println("  n=", n, " live=", [O._rounding_alive(snapshots[t]) for t in 1:3])
        end
    end
    pitch = P(QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.01, y_pitch=0.01))
    println("pitch ", T, " selected=", O._rounding_survival_turns(pitch))
    for (name, el, t, build) in (("pitch", pitch, 3, nothing), ("live", pitch, 1, nothing),
            ("narrow", P(DriftSpec(L=0.35)), 1, () -> compile_runtime(DriftSpec(L=0.35))),
            ("empty", P(ApertureSpec(shape=:ellipse, x_limit=1e-9, y_limit=1e-9)), 1, nothing))
        r = O._rounding_read(name, el, T; turns=t, n=2000, arms=:cpu, exact_build=build)
        println(name, " ", T, " alive=", [r.alive[i] for i in 1:t],
                " verified=", r.verified, " green=", O._rounding_verdict(r).green,
                " ", r.reference_check, " ", r.violations)
    end
end
for T in (Float32, Float64)
    report(T)
end
