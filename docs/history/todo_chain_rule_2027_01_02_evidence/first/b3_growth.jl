# False refusal: the residue of a cancelled partial grows with the energy, the carried size does not.
# A zero crossing seeded in its strength, then N unseeded stations that follow with the printed remedy
# (gamma0 = compile_runtime(previous).gamma1), then a ring with the plain number. The true partial is zero.
include("lib.jl")
T = typeof(D(1.0, 1.0))
function chain(x, n, a; last_=:plain, g=3.0, phi=pi/2)
    specs = Any[acc(x, phi; g)]
    for _ in 1:n
        push!(specs, acc(a, 0.0; g=g1(specs[end])))
    end
    e = g1(specs[end])
    push!(specs, ring(last_ === :plain ? O._primal(e) : e; numeric_type=typeof(x)))
    return Tuple(specs)
end
for (a, n) in ((0.5, 2), (0.5, 5), (0.5, 8), (0.5, 12), (0.5, 20), (0.1, 30), (0.1, 60), (0.02, 200))
    w = walk(chain(D(0.01, 1.0), n, a))[end]
    println("a=$a n=$n gamma end=$(O._primal(w.b)) exit partial=$(FD.partials(w.b)[1]) S=$(FD.partials(w.S)[1]) |d|/(eps S)=$(abs(FD.partials(w.d)[1])/FD.partials(w.S)[1]/eps()) agree=$(w.agree)")
end
for (a, n) in ((0.5, 5), (0.5, 8), (0.5, 12))
    l = chain(D(0.01, 1.0), n, a)
    num = [short(first(go((base = chain(0.01, n, a); (acc(0.01 + h, pi/2), base[2:end]...))))) for h in (0.0, 1e-3, 0.1, 0.5)]
    println("task a=$a n=$n: dual ", short(first(go(l))), " | dual, remedy ", short(first(go(chain(D(0.01, 1.0), n, a; last_=:follow)))), " | numeric, only the first strength moved by 0, 1e-3, 0.1, 0.5: ", num)
end
# the same with the residue of e0/mc2 (mc2 seeded) in front of a linac on the strength route
M = D(938.27208816e6, 1.0)
for n in (2, 5, 8, 12)
    r0 = vring(4.1*M, M)
    specs = Any[r0]
    push!(specs, acc(0.5, 0.0; g=compile_runtime(r0).gamma0))
    for _ in 2:n; push!(specs, acc(0.5, 0.0; g=g1(specs[end]))); end
    push!(specs, ring(O._primal(g1(specs[end])); numeric_type=T))
    w = walk(Tuple(specs))[end]
    println("mc2 seeded, n=$n gamma end=$(O._primal(w.b)) exit partial=$(FD.partials(w.b)[1]) S=$(FD.partials(w.S)[1]) ratio=$(abs(FD.partials(w.d)[1])/FD.partials(w.S)[1]/eps()) agree=$(w.agree)", n in (5, 8) ? "  task: " * short(first(go(Tuple(specs)))) : "")
end
