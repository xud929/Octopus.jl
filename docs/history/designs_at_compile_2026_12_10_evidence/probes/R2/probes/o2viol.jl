# R2 probe: the order-2 drift-kick body with a gradient against its declared class (the curved body's 128):
# CPU against CUDA (the official readers, 2000 particles, the class's turns) for the drift-kick body, its `:exact` twin
# (b0 = h in the exact map) and the plain body (the same fields with BEND = false); and each backend's distance from the
# 256-bit result (ulps of each coordinate's scale), so a violation is attributed to the body, not to the class.
using Octopus
const O = Octopus
plain(op) = begin
    P = typeof(op).parameters
    O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false,Nothing}(
        (getfield(op, f) for f in fieldnames(typeof(op)) if f !== :design)..., nothing)
end
inst = (("a0.3 nst6 k1 1.0", (; L=1.0, angle=0.3, k1=1.0, nst=6)),
        ("a0.3 nst3 k1 1.0", (; L=1.0, angle=0.3, k1=1.0, nst=3)),
        ("a1.2 nst6 k1 3.0", (; L=1.0, angle=1.2, k1=3.0, nst=6)),
        ("a0.1 nst3 k1 1.0", (; L=1.0, angle=0.1, k1=1.0, nst=3)))
n = 2000
function measure(label, op, T)
    cls = O._tracked_rounding_class(op)
    base = O._contract_default_initial_rep(n, T)
    cpu = deepcopy(base)
    track!(cpu, (op,), cls.turns; policy=CPUThreadsExecutionPolicy())
    dev = O._contract_rep_for_backend(base, CUDABackend)
    track!(dev, (op,), cls.turns; policy=CUDAExecutionPolicy())
    ag = O._cross_backend_agreement(cpu, dev)
    wk = argmax(k -> ag[k].ulps_of_scale, collect(keys(ag)))
    # distance from the 256-bit result, each backend
    arrs = coordinate_arrays(base)
    opB = setprecision(BigFloat, 256) do
        op isa O.LatticeMagnet && typeof(op).parameters[9] === false && T !== BigFloat ? nothing : nothing
    end
    print(rpad(label, 40), " ", rpad(T, 8), " route ", typeof(op).parameters[9], " class ", cls.measured, "/", O._cross_backend_bound(cls, T),
          " CPU-CUDA worst ", wk, " ", round(ag[wk].ulps_of_scale; digits=1), isempty(O._cross_backend_violations(cls, ag)) ? "" : " VIOLATION")
    return cpu, dev, cls.turns
end
for (label, kw) in inst, T in (Float64, Float32)
    dks = O._cross_backend_in_precision(SBendSpec(; kw..., bend_model=:drift_kick, bend_fringe=false), T)
    exs = O._cross_backend_in_precision(SBendSpec(; kw..., bend_fringe=false), T)
    op = compile_runtime(dks)
    # the 256-bit reference of the same instance
    ref = setprecision(BigFloat, 256) do
        opB = compile_runtime(O._cross_backend_in_precision(dks, BigFloat))
        a = coordinate_arrays(O._contract_default_initial_rep(n, T))
        r = Vector{NTuple{6,BigFloat}}(undef, n)
        for i in 1:n
            p = Tuple(BigFloat(c[i]) for c in a)
            for _ in 1:3
                p = opB(p...)
            end
            r[i] = p
        end
        r
    end
    fromexact(rep) = begin
        x = [Array(c) for c in coordinate_arrays(rep)]
        maximum(1:6) do k
            scale = maximum(i -> abs(Float64(ref[i][k])), 1:n)
            d = maximum(i -> abs(BigFloat(x[k][i]) - ref[i][k]), 1:n)
            scale == 0 ? 0.0 : Float64(d / BigFloat(eps(T(scale))))
        end
    end
    for (lab, o) in (("dk " * label, op), ("plain " * label, plain(op)), ("exact " * label, compile_runtime(exs)))
        cpu, dev, turns = measure(lab, o, T)
        println("  from 256-bit (3 turns, dk's reference) CPU ", round(fromexact(cpu); digits=1), " CUDA ", round(fromexact(dev); digits=1))
    end
end
