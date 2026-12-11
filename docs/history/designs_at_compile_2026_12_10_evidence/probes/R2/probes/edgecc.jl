# R2 addendum-2 probe: CPU against CUDA with the official readers (the class's 3 turns, 2000 particles; 10000 for SET=edges)
# after survival on the CPU. SET=twins: `:exact` bends off the curvature (b0 = f h, f != 1) with a gradient, and straight
# frames with b0 and a gradient, against the curved body's class (fix unit FX1's out-of-scope Major). SET=edges:
# drift-kick instances at fix unit FX1's new edges and between its grid points (the mismatch edge 0.001 h both sides,
# the survival edge found by bisection on instances FX1's rows do not use, the order-2 pass edge 1 rad, the order-2
# dipole-turn edge 0.05, the order-2 interior), both precisions.
using Octopus
const O = Octopus
set = get(ENV, "SET", "edges")
ns = parse.(Int, split(get(ENV, "CC_N", "2000"), ","))
function departure_k1(build, lo, hi, target)
    dep(k1) = O._dk_design_departure(compile_runtime(build(k1)), 3)
    (dep(lo) < target < dep(hi)) || return nothing
    for _ in 1:50
        mid = (lo + hi) / 2
        dep(mid) <= target ? (lo = mid) : (hi = mid)
    end
    return (lo, hi)
end
specs = Any[]
if set == "dead"
    for (order, L, a, nst, k1, kf) in ((2, 2.5, 0.15514842972932752, 9, 2.9679478205175007, 1.0008469656188312),
                                       (2, 2.5, 0.3414882051208875, 8, 3.022650460244286, 0.9997675072482544),
                                       (2, 2.5, 0.2234549056104224, 9, 2.1684030312633062, 0.999780592476087),
                                       (4, 2.5, 0.005932523564084499, 4, -1.642276764335755, 1.000529455126105),
                                       (4, 2.5, 0.01435608513209507, 6, 2.633688278904428, 1.0001687345335293),
                                       (4, 2.5, 0.4242736163870796, 8, 1.6888595074284414, 1.0008072273410928),
                                       (4, 2.5, 0.7487497930439341, 8, 3.424400181241859, 1.0008331621344169),
                                       (4, 2.5, 0.2, 8, 2.5, 1.0), (2, 2.5, 0.2, 8, 2.5, 1.0))
        h = a / L
        push!(specs, ("L2.5 o$order a$(round(a; sigdigits=4)) nst$nst k1 $(round(k1; sigdigits=4)) K0/h $(round(kf; sigdigits=6))",
                      MultipoleSpec(L=L, h=h, kn=(kf * h, k1), nst=nst, integrator_order=order)))
    end
    push!(specs, ("exact twin L2.5 o4 a0.2 nst8 k1 2.5", SBendSpec(L=2.5, angle=0.2, k1=2.5, nst=8, integrator_order=4, bend_fringe=false)))
    push!(specs, ("straight quadrupole L2.5 o4 nst8 k1 2.5", QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4)))
elseif set == "twins"
    for order in (2, 4), a in (0.3, 1.0), k1 in (1.0, -1.0, 3.0), f in (0.5, 0.95, 1.0, 1.05, 1.5)
        push!(specs, ("exact o$order a$a k1 $k1 b0/h $f", SBendSpec(L=1.0, h=a, b0=f * a, k1=k1, nst=3, integrator_order=order, bend_fringe=false)))
    end
    for order in (2, 4), k1 in (1.0, 3.0)
        push!(specs, ("straight frame b0 0.3 o$order k1 $k1", SBendSpec(L=1.0, h=0.0, b0=0.3, k1=k1, nst=3, integrator_order=order, bend_fringe=false)))
        push!(specs, ("quadrupole b0 0.05 o$order k1 $k1", QuadrupoleSpec(L=1.0, b0=0.05, k1=k1, nst=3, integrator_order=order)))
    end
else
    dk2(; kw...) = MultipoleSpec(; L=1.0, nst=3, kw...)
    for order in (2, 4), s in (-1, 1), m in (0.0009, 0.0011)
        push!(specs, ("mismatch o$order K0 = h(1 $(s > 0 ? "+" : "-") $m) a0.45 k1 1.5", dk2(h=0.45, kn=(0.45 * (1 + s * m), 1.5), integrator_order=order)))
    end
    push!(specs, ("mismatch o4 K0 = h(1 - 0.0009) a0.9 nst5 k1 -1.2", MultipoleSpec(L=1.0, h=0.9, kn=(0.9 * (1 - 0.0009), -1.2), nst=5, integrator_order=4)))
    push!(specs, ("mismatch o2 K0 = h(1 + 0.0009) a0.9 nst5 k1 -1.2", MultipoleSpec(L=1.0, h=0.9, kn=(0.9 * (1 + 0.0009), -1.2), nst=5)))
    # survival edge on instances the rows do not use: order 4 angle 0.6 nst 2, order 2 angle 0.8 nst 3 (defocusing k1)
    for (order, a, nst) in ((4, 0.6, 2), (2, 0.8, 3), (4, 1.1, 3))
        build(k1) = SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=order, bend_model=:drift_kick)
        br = departure_k1(build, 0.0, -5.0, 0.4)
        br === nothing && (println("no survival-edge bracket for order ", order, " angle ", a, " nst ", nst); continue)
        k_in = br[1] * (1 - 0.0) ; k_out = br[2]
        # 1e-3 relative inside/outside the edge in k1
        push!(specs, ("survival edge inside o$order a$a nst$nst k1 $(round(k_in * 0.999; sigdigits=6))", build(k_in * 0.999)))
        push!(specs, ("survival edge outside o$order a$a nst$nst k1 $(round(k_out * 1.001; sigdigits=6))", build(k_out * 1.001)))
    end
    for a in (0.999, 1.001), k1 in (0.8, -0.8)
        push!(specs, ("order-2 pass edge a$a nst3 k1 $k1", SBendSpec(L=1.0, angle=a, k1=k1, nst=3, bend_model=:drift_kick)))
    end
    for a in (0.0999, 0.1001)
        push!(specs, ("order-2 dipole turn edge a$a nst1", SBendSpec(L=1.0, angle=a, nst=1, bend_model=:drift_kick)))
    end
    push!(specs, ("order-2 interior a0.35 nst5 k1 2.2", SBendSpec(L=1.0, angle=0.35, k1=2.2, nst=5, bend_model=:drift_kick)))
    push!(specs, ("order-2 interior a0.7 nst7 k1 -1.7", SBendSpec(L=1.0, angle=0.7, k1=-1.7, nst=7, bend_model=:drift_kick)))
    push!(specs, ("order-2 interior L2.5 a0.6 nst5 k1 0.4", SBendSpec(L=2.5, angle=0.6, k1=0.4, nst=5, bend_model=:drift_kick)))
    push!(specs, ("order-2 interior a0.95 nst2 k1 0.9", SBendSpec(L=1.0, angle=0.95, k1=0.9, nst=2, bend_model=:drift_kick)))
    push!(specs, ("order-2 interior L<0 h0.3 K0 h k1 1.5 nst3", MultipoleSpec(L=-1.0, h=0.3, kn=(0.3, 1.5), nst=3)))
    push!(specs, ("order-4 interior a0.45 nst2 k1 3 (FX1's F32 worst)", SBendSpec(L=1.0, angle=0.45, k1=3.0, nst=2, integrator_order=4, bend_model=:drift_kick)))
    push!(specs, ("order-4 interior a0.5 nst2 k1 2.7", SBendSpec(L=1.0, angle=0.5, k1=2.7, nst=2, integrator_order=4, bend_model=:drift_kick)))
end
njudged = 0; nviol = 0; ndead = 0
for (label, spec) in specs, T in (Float64, Float32), n in ns
    specT = O._cross_backend_in_precision(spec, T)
    op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        compile_runtime(specT)
    end
    cls = O._tracked_rounding_class(op)
    base = O._contract_default_initial_rep(n, T)
    cpu = deepcopy(base)
    track!(cpu, (op,), cls.turns; policy=CPUThreadsExecutionPolicy())
    arr = coordinate_arrays(cpu)
    alive = count(i -> all(k -> isfinite(arr[k][i]), 1:6), 1:n)
    dev = O._contract_rep_for_backend(base, CUDABackend)
    track!(dev, (op,), cls.turns; policy=CUDAExecutionPolicy())
    ag = O._cross_backend_agreement(cpu, dev)
    v = O._cross_backend_violations(cls, ag; label=label)
    wk = argmax(k -> ag[k].ulps_of_scale, collect(keys(ag)))
    inner = op; while inner isa O.MisalignedElement || inner isa O.RefTilted; inner = inner.inner; end
    route = inner isa O.LatticeMagnet ? typeof(inner).parameters[9] : :na
    dep = inner isa O.LatticeMagnet && route === :drift_kick ? round(O._dk_design_departure(inner, 3); sigdigits=3) : "-"
    if cls.measured
        global njudged += 1
        isempty(v) || (global nviol += 1)
        alive < n && (global ndead += 1)
    end
    println(rpad(label, 52), " ", rpad(T, 7), " n ", rpad(n, 5), " route ", route, " dep ", dep, " measured ", cls.measured,
            " bound ", O._cross_backend_bound(cls, T), " alive ", alive, "/", n, " worst ", wk, " ", round(ag[wk].ulps_of_scale; digits=1),
            isempty(v) ? "" : "  VIOLATION", "  [", first(cls.regime, 50), "]")
    flush(stdout)
end
println("SET ", set, ": judged ", njudged, " violations ", nviol, " measured-but-dead ", ndead)
