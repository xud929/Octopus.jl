# FX2 probe: every stored design number of a random grid of bends, as bits, one line per element; run on two
# trees and `cmp` the outputs (the memo and the converged series must store the same bits as 2f4c92c).
# Grid: 1500 exact bends (h, b0, kn content, L, nst, order, single step or not) and 1500 drift-kick bodies (the pure
# dipole and the curved potential, both orders), each in Float64 and Float32, plus straight-frame (h = 0) and
# signed-zero cases; the memo is exercised (each element compiled twice, the second read must equal the first).
using Octopus, Random
const O = Octopus
rng = Random.Xoshiro(20261210)
bitsof(x::Union{Tuple,NamedTuple}) = join(map(bitsof, Tuple(x)), " ")
bitsof(x::Float64) = string(reinterpret(UInt64, x), base=16)
bitsof(x::Float32) = string(reinterpret(UInt32, x), base=16)
specs = Any[]
for i in 1:1500
    L = rand(rng, (0.3, 0.5, 1.0, 2.0, 3.7)) * (1 + 0.1 * rand(rng))
    ang = (rand(rng) < 0.5 ? 1 : -1) * 10.0^(-3 + 3 * rand(rng))
    h = ang / L
    r = rand(rng)
    b0 = r < 0.3 ? h : r < 0.5 ? h * (0.5 + 2 * rand(rng)) : r < 0.6 ? 2h * (1 + 0.05 * randn(rng)) : h * rand(rng)
    k1 = rand(rng) < 0.5 ? 0.0 : randn(rng)
    nst = rand(rng, 1:6); order = rand(rng, (2, 4))
    push!(specs, SBendSpec(L=L, h=h, b0=b0, k1=k1, nst=nst, integrator_order=order, bend_fringe=false))
end
for i in 1:1500
    L = rand(rng, (0.3, 0.5, 1.0, 2.0)) * (1 + 0.1 * rand(rng))
    ang = (rand(rng) < 0.5 ? 1 : -1) * 10.0^(-3 + 2.5 * rand(rng))
    nst = rand(rng, 2:8); order = rand(rng, (2, 4))
    k = rand(rng) < 0.5 ? (;) : (k1=randn(rng) * 0.3, k2=rand(rng) < 0.5 ? 0.0 : randn(rng))
    push!(specs, SBendSpec(; L=L, angle=ang, nst=nst, integrator_order=order, bend_model=:drift_kick, bend_fringe=false, k...))
end
for L in (0.5, 1.0), b0 in (0.1, -0.1, 1.0e-9), order in (2, 4)
    push!(specs, SBendSpec(L=L, h=0.0, b0=b0, k1=0.2, nst=2, integrator_order=order))
    push!(specs, SBendSpec(L=L, h=-0.0, b0=b0, nst=2, integrator_order=order))
end
n = 0
for (i, spec) in enumerate(specs), T in (Float64, Float32)
    s = O._cross_backend_in_precision(spec, T)
    op = try
        compile_runtime(s)
    catch e
        println(i, " ", T, " refused ", typeof(e)); continue
    end
    op isa O.LatticeMagnet || (op = op.inner)
    op.design === nothing && (println(i, " ", T, " no design"); continue)
    again = compile_runtime(s)
    again isa O.LatticeMagnet || (again = again.inner)
    isequal(again.design, op.design) || println(i, " ", T, " MEMO READ DIFFERS")
    println(i, " ", T, " ", typeof(op).parameters[9], " ", bitsof(op.design))
    global n += 1
end
println(stderr, "designs dumped: ", n)
isdefined(O, :_design_memo_stats) && println(stderr, O._design_memo_stats())
