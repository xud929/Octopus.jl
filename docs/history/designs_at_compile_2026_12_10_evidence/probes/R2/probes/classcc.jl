# R2 probe: the order-4 drift-kick body's class (unit O4: `_DK_ORDER4_BOUND` 8192 / 4096, the 0.07 dipole-turn edge,
# the extra-content edge 0) CPU against CUDA on instances BETWEEN unit O4's grid points (angle 0.03/0.1/0.3/0.6/1.2,
# nst 1/2/3/6, k1 -3..3, L = 1) and at the edges: L != 1, L < 0, h < 0, K0 != h, nst 4/5/7/8, k1 beyond 3, q at its
# edge, |g| hstep^2 at its edge, the pass turn at its edge, q = 0 with a large turn (g = k1 + h K0 = 0). Survival
# first (the CPU arm alive at every particle), then the official readers (`_tracked_rounding_class`,
# `_cross_backend_agreement`, `_cross_backend_violations`), the class's 3 turns, 2000 and 10000 particles.
using Octopus
const O = Octopus
dk(; kw...) = SBendSpec(; integrator_order=4, bend_model=:drift_kick, bend_fringe=false, kw...)
specs = Any[
  ("a0.2 k1 2.0 nst4", dk(L=1.0, angle=0.2, k1=2.0, nst=4)),
  ("a0.45 k1 -2.0 nst2", dk(L=1.0, angle=0.45, k1=-2.0, nst=2)),
  ("a0.9 k1 0.6 nst5", dk(L=1.0, angle=0.9, k1=0.6, nst=5)),
  ("a1.19 k1 2.9 nst7", dk(L=1.0, angle=1.19, k1=2.9, nst=7)),
  ("a1.19 k1 -2.9 nst4", dk(L=1.0, angle=1.19, k1=-2.9, nst=4)),
  ("a0.05 k1 2.9 nst2", dk(L=1.0, angle=0.05, k1=2.9, nst=2)),
  ("a0.6 k1 -0.6 nst1", dk(L=1.0, angle=0.6, k1=-0.6, nst=1)),
  ("a0.9 k1 -0.81 nst1 (g = 0, q = 0)", dk(L=1.0, angle=0.9, k1=-0.81, nst=1)),
  ("a1.0 k1 -1.0 nst1 (g = 0, q = 0)", dk(L=1.0, angle=1.0, k1=-1.0, nst=1)),
  ("a1.19 k1 -1.4161 nst1 (g = 0, q = 0)", dk(L=1.0, angle=1.19, k1=-1.4161, nst=1)),
  ("L2.5 a0.5 k1 0.4 nst8", dk(L=2.5, angle=0.5, k1=0.4, nst=8)),
  ("L0.4 a0.3 k1 -2.5 nst1", dk(L=0.4, angle=0.3, k1=-2.5, nst=1)),
  ("L<0 h0.3 K0 h k1 1.5 nst3", MultipoleSpec(L=-1.0, h=0.3, kn=(0.3, 1.5), nst=3, integrator_order=4)),
  ("h<0 a-0.7 k1 1.2 nst3", dk(L=1.0, angle=-0.7, k1=1.2, nst=3)),
  ("K0 0.6h h0.5 k1 0.8 nst3", MultipoleSpec(L=1.0, h=0.5, kn=(0.3, 0.8), nst=3, integrator_order=4)),
  ("K0 1.45h h0.5 k1 -0.8 nst3", MultipoleSpec(L=1.0, h=0.5, kn=(0.725, -0.8), nst=3, integrator_order=4)),
  ("q edge: a1.2 nst2 k1 0.22663", dk(L=1.0, angle=1.2, k1=1.66663 - 1.44, nst=2)),
  ("sf edge: a0.4 nst2 k1 3.8399", dk(L=1.0, angle=0.4, k1=3.8399, nst=2)),
  ("pass edge: a1.1999 nst6 k1 -2.5", dk(L=1.0, angle=1.1999, k1=-2.5, nst=6)),
  ("dipole turn 0.0699: L3 h0.17245 nst5", dk(L=3.0, angle=3 * 0.17245, nst=5)),
  ("dipole turn 0.0701: L3 h0.17295 nst5", dk(L=3.0, angle=3 * 0.17295, nst=5)),
  ("pure dipole a0.6 nst1 (0.405 per body step)", dk(L=1.0, angle=0.6, nst=1)),
  ("pure dipole a1.19 nst3", dk(L=1.0, angle=1.19, nst=3)),
  ("beyond q: a1.2 nst2 k1 0.3", dk(L=1.0, angle=1.2, k1=0.3, nst=2)),
  ("beyond sf: a0.2 nst1 k1 2.0", dk(L=1.0, angle=0.2, k1=2.0, nst=1)),
  ("k2 3 a0.45 nst3 (UNMEASURED)", dk(L=1.0, angle=0.45, k2=3.0, nst=3)),
  ("k1 1 k2 -10 a0.2 nst4 (UNMEASURED)", dk(L=1.0, angle=0.2, k1=1.0, k2=-10.0, nst=4)),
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
