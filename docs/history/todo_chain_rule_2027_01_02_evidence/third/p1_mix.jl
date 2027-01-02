# The eV alternative. What can hide in it, and can the mixture of both comparisons pass a wrong derivative?
include(joinpath(@__DIR__, "lib.jl"))
setprecision(BigFloat, 256)
const M = 938.27208816e6
T1 = typeof(D(1.0, 1.0))
ok(l) = all(w -> w.ok && w.agree, walk(l))
p1(x) = Float64(FD.partials(x)[1])
m = D(M, M)                                     # seed: the relative mass
println("1. Energies that differ within the tolerance of the values, e0' = exit*mc2' repeated exactly")
for off in (0.0, 1e-15, 1e-12, 5e-11, 0.99e-10, 1.01e-10)
    g = 3.0; e = D(g*(1 + off)*M, g*M)
    l = (ring(g; numeric_type=T1), vring(e, m)); w = walk(l)[1]
    println("  offset $off: accepted ", w.ok && w.agree, ", dgamma0/dlog(mc2) = ", p1(w.a), " against 0")
end
println("2. First order, exit equal to the bit: largest accepted partial, in units of eps*gamma*|mc2'|/mc2")
for (V, mm) in ((Float64, m), (Float32, FD.Dual{Nothing}(Float32(M), Float32(M)))), g in (1.02, 3.0, 293.1, 5871.0)
    gg = V(g); top = 0.0
    for k in 0:4:400
        u = k/20; e = gg*mm + FD.Dual{Nothing}(V(0), V(u*eps(V)*g*M))
        l = (ring(gg; numeric_type=typeof(mm)), vring(e, mm; v=V(1e6), phase=V(0.2), numeric_type=typeof(mm)))
        ok(l) && (top = max(top, abs(p1(walk(l)[1].a))/(eps(V)*g)))
    end
    println("  $V gamma0=$g: $top")
end
println("3. Cross derivative in time (s) and relative mass. The exit has a slope 2 pi f in time and no mass in it (strength route).")
mixed(x) = FD.partials(FD.partials(x)[1])[1]
t = D(D(0.0, 0.0), D(1.0, 0.0)); mm = D(D(M, M), D(0.0, 0.0)); T2 = typeof(t)
for phi in (0.0, 0.3, 1.5), wrong in (1e-10, 1e-9, 1e-8, 1e-7, 1e-6)
    s = acc(0.01, phi + 2pi*F*t; numeric_type=T2); x = g1(s)
    lost = D(D(0.0, 0.0), D(0.0, wrong))                 # what the next energy gets wrong in d2/dt dlog(m)
    w = walk((s, vring((x + lost)*mm, mm)))[1]; r = walk((s, ring(x + lost)))[1]
    w.agree || r.agree ? println("  phase $phi: dx/dt=$(FD.value(FD.partials(x)[1])), wrong cross partial $wrong against exact $(mixed(x)): beside a voltage accepted $(w.agree), beside a strength $(r.agree)") : nothing
end
println("4. Random search over the two clauses. e0 = exit*mc2 in 256 bits, one component moved; exit with cancelled components.")
each(f, x::FD.Dual{Q}) where {Q} = FD.Dual{Q}(each(f, FD.value(x)), FD.Partials(map(y -> each(f, y), FD.partials(x).values)))
each(f, x) = f(x)
function nested(rng, v, ord, wide; zero_=0.4)
    r() = rand(rng) < zero_ ? 0.0 : v*randn(rng)*10.0^(wide*(2rand(rng) - 1))
    ord == 1 && return D(v, r(), r())
    a, b, c, d, e = r(), r(), r(), r(), r()
    ord == 2 && return D(D(v, a, b), D(a, c, d), D(b, d, e))
    return D(D(D(v, a), D(a, b)), D(D(a, b), D(b, c)))
end
function terms(e, m)        # sizes of the products that make each component of e/m
    em, mm_ = each(abs, e), each(abs, m); em/(2O._primal(mm_) - mm_)
end
function search(ord, V, lines; shared=false)
    rng = MersenneTwister(99ord + (V === Float32)); top = Dict(:rel => 0.0, :terms => 0.0); n = 0; acc_ = 0; seen = nothing
    for _ in 1:lines
        mass = each(V, nested(rng, M, ord, 1)); x = each(V, nested(rng, 1 + 10.0^(4rand(rng) - 2), ord, shared ? 9 : 3))
        rand(rng) < 0.3 && (x = each(V, each(Float64, each(BigFloat, x)/each(BigFloat, mass))*V(M)))          # exit whose eV partial cancels
        c = comps(x); k = rand(rng, 2:length(c)); delta = 10.0^(-18 + 14rand(rng))*(rand(rng, Bool) ? 1 : -1)
        e = each(BigFloat, x)*each(BigFloat, mass); sz_ = comps(terms(each(Float64, e), each(Float64, mass)))
        i = Ref(0); moved = each(y -> (i[] += 1; i[] == order_index(k, ord) ? y + delta*sz_[k]*M : y), e)
        ev = each(V, moved)
        g = O._reference_pair_fold(ev, mass)[2]
        abs(O._primal(g) - O._primal(x)) <= O._cavity_reference_rtol(eps(V), eps(V))*O._primal(x) || continue
        n += 1
        O._chain_derivatives_agree(g, x, (e0=ev, mc2=mass), Float64(eps(V)), Float64(eps(V))) || continue
        acc_ += 1
        exact = comps(each(Float64, each(BigFloat, ev)/each(BigFloat, mass) - each(BigFloat, x))); gs = comps(g)
        for j in 2:length(c)
            exact[j] == 0 && continue
            a = abs(exact[j]); rel = a/(abs(gs[j]) + abs(c[j]))
            if rel > 3e-10 + 10eps(V) && a/sz_[j] > top[:terms]; top[:terms] = a/sz_[j]; seen = (j, gs[j], c[j], sz_[j]); end
            top[:rel] = max(top[:rel], rel)
        end
    end
    println("  order $ord $V$(shared ? ", slopes up to 1e9" : ""): $acc_ of $n accepted, largest relative error $(round(top[:rel]; sigdigits=3)); largest error outside the tolerance of the values: $(round(top[:terms]/eps(V); sigdigits=3)) eps of the terms of e0/mc2, at (component, gamma0, exit, terms) $seen")
end
order_index(k, ord) = k         # `each` and `comps` walk a dual in the same order for one tag level
for V in (Float64, Float32), ord in (1, 2, 3), shared in (false, true); search(ord, V, 20000; shared); end
println("5. Mixed precision, charge, and a live energy")
g = 293.1
for (name, l) in (("Float32 mc2 dual, Float64 product", (ring(g; numeric_type=T1), vring(g*D(Float32(M), 1f0), D(Float32(M), 1f0)))),
                  ("Float64 mc2 dual, Float32 energy literal", (ring(Float32(g); numeric_type=T1), vring(Float32(g)*m, m))),
                  ("charge seeded", (ring(g; numeric_type=T1), ThinRFCavitySpec(F; voltage=1e7, e0=g*M, mc2=M, charge=D(1.0, 1.0), phase=0.2))),
                  ("charge and mc2 seeded", (ring(g; numeric_type=T1), ThinRFCavitySpec(F; voltage=1e7, e0=g*m, mc2=m, charge=D(1.0, 1.0), phase=0.2))))
    println("  $name: ", short(first(go(l))))
end
