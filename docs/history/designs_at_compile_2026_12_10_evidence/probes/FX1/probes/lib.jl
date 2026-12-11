# FX1 probe library: the drift-kick body's instances (a curved multipole in the route window), its class, the
# class point's survival per turn (CPU), the `:exact` twin's survival, and CPU against CUDA with the official
# readers (`_tracked_rounding_class`, `_cross_backend_agreement`, `_cross_backend_violations`) at every turn
# count up to the class's turns.
using Octopus
const O = Octopus

# a drift-kick instance: frame curvature h = angle / L, kick dipole K0 = kfac h, gradient k1
dkspec(; angle, nst, k1=0.0, kfac=1.0, order=2, L=1.0, k2=0.0) = begin
    h = angle / L
    kn = k2 != 0 ? (kfac * h, k1, k2) : (k1 == 0 ? (kfac * h,) : (kfac * h, k1))
    MultipoleSpec(L=L, h=h, kn=kn, nst=nst, integrator_order=order)
end
exactspec(; angle, nst, k1=0.0, kfac=1.0, order=2, L=1.0, k2=0.0) = begin
    h = angle / L
    kn = k2 != 0 ? (0.0, k1, k2) : (k1 == 0 ? () : (0.0, k1))
    MultipoleSpec(L=L, h=h, b0=kfac * h, kn=kn, nst=nst, integrator_order=order)
end

quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
compile(spec, T) = quiet(() -> compile_runtime(O._cross_backend_in_precision(spec, T)))
route(op) = typeof(op).parameters[9]
alive_count(rep, n) = (a = coordinate_arrays(rep); count(i -> all(k -> isfinite(a[k][i]), 1:6), 1:n))

# alive after each of `turns` turns on the first n particles of the contract's beam, CPU
function survival(op, n, T, turns)
    rep = O._contract_default_initial_rep(n, T)
    out = Int[]
    for t in 1:turns
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy())
        push!(out, alive_count(rep, n))
    end
    return out
end

# CPU against CUDA at every turn count 1..turns: the worst ulps of scale over the turns, its coordinate and turn,
# and whether the class (if measured) is violated at any turn count
function crossbackend(op, cls, n, T)
    base = O._contract_default_initial_rep(n, T)
    cpu = deepcopy(base)
    dev = O._contract_rep_for_backend(base, O.CUDABackend)
    worst = 0.0; wk = :none; wt = 0; viol = false; lost = 0
    for t in 1:cls.turns
        track!(cpu, (op,), 1; policy=CPUThreadsExecutionPolicy())
        track!(dev, (op,), 1; policy=O.CUDAExecutionPolicy())
        ag = O._cross_backend_agreement(cpu, dev)
        for (k, r) in pairs(ag)
            if r.ulps_of_scale > worst
                worst = r.ulps_of_scale; wk = k; wt = t
            end
            lost += r.lost_one_backend
        end
        if cls.measured
            v = O._cross_backend_violations(cls, ag; label="x")
            isempty(v) || (viol = true)
        end
    end
    alive = alive_count(cpu, n)
    return (; worst, wk, wt, viol, lost, alive)
end

# the class with its turns (the measurement reads turns only)
merge_turns(cls) = cls
