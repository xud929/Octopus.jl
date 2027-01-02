# The four roundings of a cavity that declares e0 and mc2. 1. How far own spellings of e0 = gamma0*mc2 lie from
# exit*mc2, in units of eps of the two partials, when the last cavity holds the same energy and nothing cancels.
# 2. The largest derivative of gamma0 the four roundings can hide, in units of eps*gamma*|mc2'|/mc2, by bisection
# on the mismatch a cavity still passes. 3. Seeds in seconds with a plain mass gain nothing.
include(joinpath(@__DIR__, "lib.jl"))
nest(V, ::Val{1}, v, s) = D(V(v), V(s[1]))
nest(V, ::Val{2}, v, s) = D(D(V(v), V(s[1])), D(V(s[1]), V(s[2])))
nest(V, ::Val{3}, v, s) = D(nest(V, Val(2), v, s[1:2]), nest(V, Val(2), s[1], s[2:3]))
agree(g, x, e, m, ep, pe=ep) = O._chain_derivatives_agree(g, x, (e0=e, mc2=m), ep, pe)
spell = ["g*m" => (g, m) -> g*m, "m + (g-1)*m" => (g, m) -> m + (g - 1)*m, "sqrt(p^2+m^2)" => (g, m) -> sqrt((sqrt((g - 1)*(g + 1))*m)^2 + m^2),
         "m/sqrt(1-b^2)" => (g, m) -> (b = sqrt((g - 1)*(g + 1))/g; m/sqrt((1 - b)*(1 + b))), "sum of ten" => (g, m) -> foldl(+, fill((g/10)*m, 10)),
         "v0 + V cos" => (g, m) -> (g*0.9f0)*m + ((g - g*0.9f0)/cos(0.31f0))*m*cos(0.31f0), "A*931.5*g" => (g, m) -> (m/931494102.42f0)*931494102.42f0*g]
for V in (Float64, Float32), ord in 1:3
    rng = MersenneTwister(10ord); ep = Float64(eps(V)); most = zeros(length(spell)); over = zeros(Int, length(spell)); n = 20000; refused = zeros(Int, length(spell))
    for _ in 1:n
        M = rand(rng, (938.27208816e6, 0.51099895e6, 1.0e9*(1 + rand(rng)))); g = V(1 + 10.0^(4rand(rng) - 2))
        m = nest(V, Val(ord), M, [M*randn(rng)*10.0^(6rand(rng) - 3) for _ in 1:ord])
        for (k, (_, f)) in enumerate(spell)
            e = f(g, m); x, y = comps(e), comps(g*m)
            # the value of the energy has its own check
            abs(x[1] - y[1]) <= 4ep*y[1] || continue
            q = maximum(a == b ? 0.0 : abs(a - b)/(abs(a) + abs(b))/ep for (a, b) in zip(x[2:end], y[2:end]))
            most[k] = max(most[k], q); over[k] += q > 4; refused[k] += !agree(e/m, g, e, m, ep)
        end
    end
    println("$V order $ord, $n energies: ", join(("$(first(s)) $(round(q; digits=2)) eps, over four $o, refused $r" for (s, q, o, r) in zip(spell, most, over, refused)), " | "))
end
println("the largest derivative hidden, in eps*gamma*|mc2'|/mc2")
for V in (Float64, Float32), ord in 1:2
    rng = MersenneTwister(77); ep = Float64(eps(V)); worst = 0.0
    for _ in 1:4000
        M = rand(rng, (938.27208816e6, 0.51099895e6)); g = V(1 + 10.0^(5rand(rng) - 2)); dm = M*10.0^(12rand(rng) - 6)
        m = nest(V, Val(ord), M, [dm, 0.0][1:ord]); e0 = g*m
        for k in 1:40                                   # a wrong partial of k half units
            w = V(k*ep/2*g*dm); e = e0 + nest(V, Val(ord), 0.0, [w, 0.0][1:ord])
            # what is hidden, exactly: the partial of e/m against that of a plain g
            hidden = abs(BigFloat(comps(e)[2])/M - BigFloat(comps(e)[1])*BigFloat(comps(m)[2])/BigFloat(comps(m)[1])^2)
            (agree(e/m, g, e, m, ep) && hidden > 1e-10*0) && (worst = max(worst, Float64(hidden/(ep*g*dm/M))))
        end
    end
    println("  $V order $ord: $(round(worst; digits=2))")
end
println("a seed in seconds beside a plain mass: smallest relative drift of e0 that is refused")
for V in (Float64, Float32)
    M = V(938.27208816e6); w = V(2pi*2.856e9); g = V(3.0)
    drift = 10.0 .^ (-30:0.5:6)
    k = findfirst(r -> (e = D(g*M, V(r)*g*M); !agree(e/D(M, zero(V)), g, e, D(M, zero(V)), Float64(eps(V)))), drift)
    println("  $V: $(drift[k]) /s on a plain exit")
    x = D(g, w*g); k = findfirst(r -> (e = x*M*D(one(V), V(r)); !agree(e/D(M, zero(V)), x, e, D(M, zero(V)), Float64(eps(V)))), drift)
    println("  $V: $(drift[k]) /s beside the phase slope 2 pi f = $w /s, $(drift[k]/w) of it")
end
