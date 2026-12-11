# R2 probe: the order-4 drift-kick body's class (unit O4: `_DK_ORDER4_BOUND` 8192 / 4096, the 0.07 dipole-turn edge,
# the extra-content edge 0) CPU against CUDA on instances BETWEEN unit O4's grid points (angle 0.03/0.1/0.3/0.6/1.2,
# nst 1/2/3/6, k1 -3..3, L = 1) and at the edges: L != 1, L < 0, h < 0, K0 != h, nst 4/5/7/8, k1 beyond 3, q at its
# edge, |g| hstep^2 at its edge, the pass turn at its edge, q = 0 with a large turn (g = k1 + h K0 = 0). Survival
# first (the CPU arm alive at every particle), then the official readers (`_tracked_rounding_class`,
# `_cross_backend_agreement`, `_cross_backend_violations`), the class's 3 turns, 2000 and 10000 particles.
using Octopus
const O = Octopus
dk(; kw...) = SBendSpec(; integrator_order=4, bend_model=:drift_kick, bend_fringe=false, kw...)
specs = Any[]
for (a, nst, k1) in ((0.1, 1, 3.0), (0.3, 6, 1.0), (1.2, 6, 3.0), (0.3, 3, 1.0), (1.2, 3, 3.0), (0.1, 1, 1.0), (0.3, 1, 3.0))
    push!(specs, ("o2 a$a nst$nst k1 $k1", SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, bend_model=:drift_kick, bend_fringe=false)))
end
specs = specs[[true for _ in specs]
]
ns = parse.(Int, split(get(ENV, "CC_N", "2000,10000"), ","))
nviol = 0; njudged = 0; nnot = 0; ndead = 0
for (label, spec) in specs, T in (Float64, Float32), n in ns
    specT = O._cross_backend_in_precision(spec, T)
    op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        compile_runtime(specT)
    end
    cls = O._tracked_rounding_class(op)
    q = Float64(O._dk_design_term(op)); sf = Float64(O._dk_step_focusing(op))
    base = O._contract_default_initial_rep(n, T)
    cpu = deepcopy(base)
    track!(cpu, (op,), cls.turns; policy=CPUThreadsExecutionPolicy())
    arr = coordinate_arrays(cpu)
    alive = count(i -> all(k -> isfinite(arr[k][i]), 1:6), 1:n)
    dev = O._contract_rep_for_backend(base, CUDABackend)
    track!(dev, (op,), cls.turns; policy=CUDAExecutionPolicy())
    ag = O._cross_backend_agreement(cpu, dev)
    v = O._cross_backend_violations(cls, ag; label=label)
    worst = maximum(r -> r.ulps_of_scale, values(ag))
    wk = argmax(k -> ag[k].ulps_of_scale, collect(keys(ag)))
    lost = sum(r -> r.lost_one_backend, values(ag))
    if cls.measured
        global njudged += 1
        isempty(v) || (global nviol += 1)
        alive < n && (global ndead += 1)
    else
        global nnot += 1
    end
    println(rpad(label, 44), " ", rpad(T, 7), " n ", rpad(n, 5), " route ", typeof(op).parameters[9], " q ", round(q; sigdigits=3),
            " sf ", round(sf; sigdigits=3), " measured ", cls.measured, " bound ", O._cross_backend_bound(cls, T),
            " alive ", alive, "/", n, " worst ", wk, " ", round(worst; digits=1), " lost1 ", lost, isempty(v) ? "" : "  VIOLATION")
    flush(stdout)
end
println("JUDGED ", njudged, " violations ", nviol, " measured-but-dead ", ndead, " not judged ", nnot)
