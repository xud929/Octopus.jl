# Correct spellings of a last energy that the strict rule refuses, each beside the remedy. Real tasks. A refused line must
# pass once every energy is the exit of the cavity before it.
include(joinpath(@__DIR__, "lib.jl"))
const M = 938.27208816e6
pl = O._primal
one_(V) = D(zero(V), one(V)); two_(V) = D(D(zero(V), one(V)), D(one(V), zero(V)))
ex(s) = (op = compile_runtime(s); op isa O.ThinAcceleratingCavity ? op.gamma1 : op.gamma0)
T_(l) = promote_type(map(numeric_type, l)...)
tell(l) = (t = first(go(l; u=AT0)); t == "ACCEPTED" ? "passes" : occursin("derivatives differ", t) ? "refused" : first(t, 150))
report(name, own, remedy) = println(rpad(name, 78), " ", rpad(tell(own), 8), " remedy ", tell(remedy), "   left ", @sprintf("%.2g", maximum(abs, comps(ex(own[end-1]))[2:end])))
for (V, ord) in ((Float64, 1), (Float32, 1), (Float64, 2), (Float32, 2))
    t = ord == 1 ? one_(V) : two_(V); T = typeof(t); kw = (; numeric_type=T)
    println("== $V, order $ord")
    s = V(0.01) + t; g = V(3); p = V(pi)/2
    strong(st, name) = (e = ex(st[end]); report(name, (st..., ring(pl(e); kw...)), (st..., ring(e; kw...))))
    strong((acc(s, p; g, kw...),), "plain energy behind a zero crossing, its strength seeded")
    strong((acc(V(0.01), t; g, kw...),), "plain energy on crest, phase exactly 0 and seeded")
    strong((acc(V(0.01), V(200pi) + t; g, kw...),), "plain energy behind whole periods, phase 200 pi and seeded")
    a1 = acc(s, V(0.31); g, kw...); g1_ = ex(a1)
    a2 = acc((g/g1_ - 1)/(O._beta_from_gamma(g1_)*cos(V(0.4))), V(0.4); g=g1_, kw...)
    strong((a1, a2), "plain energy behind a closed bump")
    # by voltage
    m = V(M); E0 = V(3e9); w = V(2pi*F)
    function line(pairs, own; e0=E0, mass=m)
        e = e0 + zero(t); u = e; out = Any[]
        for (v, ph) in pairs
            push!(out, vacc(v, ph; e0=own ? u : e, mc2=mass, kw...)); u = u + v*cos(ph); e = ex(out[end])*mass
        end
        return (out..., vring(own ? u : e, mass; v=V(1e6), kw...))
    end
    both(name, pairs; kws...) = report(name, line(pairs, true; kws...), line(pairs, false; kws...))
    v = V(1e7)
    both("own sum e0 + V cos(phase), voltage seeded, one station", ((v*(1 + t), V(0.31)),))
    both("own sum, voltage of the first of three stations seeded", ((v*(1 + t), V(0.31)), (v, V(0.2)), (v, V(0.2))))
    both("own sum, time seeded, three stations off crest", ((v, V(0.31) + w*t), (v, V(0.2) + w*t), (v, V(0.2) + w*t)))
    both("own sum, time seeded, energy given back (two up, two down)", ((v, V(0.35) + w*t), (v, V(0.35) + w*t), (-v, V(0.35) + w*t), (-v, V(0.35) + w*t)))
    both("own sum, time seeded, two bunchers of opposite phase", ((v, p + w*t), (v, -p + w*t)))
    both("own sum, mass seeded, fixed e0 and voltage", ((v, V(0.31)), (v, V(0.2))); mass=m + t)
    both("own sum, mass seeded, e0 and voltages proportional to it", ((V(0.01)*(m + t), V(0.31)), (V(0.02)*(m + t), V(0.2))); mass=m + t, e0=V(3.2)*(m + t))
    # own formula in gamma
    for G in (V(3), V(5870.9))
        q = acc(V(0.01), V(0.31); g=G*(1 + t), kw...); gg = G*(1 + t)
        report("own formula g(1 + a beta cos(phase)) at gamma = $G, energy seeded", (q, ring(gg*(1 + V(0.01)*sqrt(1 - 1/gg^2)*cos(V(0.31))); kw...)), (q, ring(ex(q); kw...)))
    end
    # a mass seed cancels in e0/mc2
    mm = m + t; n = count(k -> !iszero(comps(ex(vring(V(k/10)*mm, mm; kw...)))[2]), 20:3000)
    k = something(findfirst(k -> !iszero(comps(ex(vring(V(k/10)*mm, mm; kw...)))[2]), 20:3000), 274) + 19; G = V(k/10); q = vring(G*mm, mm; kw...)
    report("plain gamma0 behind a ring with e0 = gamma0*mc2, mass seeded ($n of 2981)", (q, ring(G; kw...)), (q, ring(ex(q); kw...)))
    report("the other order, plain gamma0 first and e0 = gamma0*mc2 behind it", (ring(G; kw...), q), (ring(G; kw...), q))
    e_ = V(3.2)*mm + V(1e6)*t; q = vring(e_, mm; kw...)
    report("gamma0 = e0/mc2 by hand behind a ring by voltage", (q, ring(e_/mm; kw...)), (q, ring(ex(q); kw...)))
    q = vacc(v, V(0.31); e0=e_, mc2=mm, kw...)
    report("gamma0 = (e0 + V cos(phase))/mc2 by hand behind a station by voltage", (q, ring((e_ + v*cos(V(0.31)))/mm; kw...)), (q, ring(ex(q); kw...)))
end
println("== two precisions in one line, every cavity compiled in Float64")
m = D(M, 1.0); T = typeof(m)
for G in (3.0, 3.3, 293.1)
    r = ring(Float32(G); numeric_type=T)
    report("gamma0 = $(G)f0, then e0 = $G*mc2, mass seeded", (r, vring(G*m, m)), (r, vring(ex(r)*m, m)))
    r = vring(Float32(G)*m, m)
    report("e0 = $(G)f0*mc2, then e0 = $G*mc2, mass seeded", (r, vring(G*m, m)), (r, vring(ex(r)*m, m)))
end
