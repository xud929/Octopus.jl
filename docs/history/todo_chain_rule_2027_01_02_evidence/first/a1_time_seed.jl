# False acceptance: seed = time in seconds. Station 1 on crest with phase 2 pi F t, station 2 has strength
# 0.01 (1 + r t), then a ring with a PLAIN gamma0. Same line as lead U2-R1. The particle has z = 0.
include("lib.jl")
function case(::Type{V}, r; gammaV=V) where {V}
    T = FD.Dual{Nothing,V,1}
    t = T(zero(V), FD.Partials((one(V),)))
    kw = (; numeric_type=T)
    a = acc(V(0.01), V(2pi*F)*t; g=gammaV(3), kw...)
    b = acc(V(0.01)*(1 + V(r)*t), zero(V); g=g1(a), kw...)
    g = g1(b)
    follow, x = go((a, b, ring(g; a=V(0.02), phase=V(0.2), kw...)); u=AT0)
    plain, y = go((a, b, ring(FD.value(g); a=V(0.02), phase=V(0.2), kw...)); u=AT0)
    p, q = FD.partials(x[6])[1], FD.partials(y[6])[1]
    # numeric central difference in Float64, the phase of station 1 held (its own derivative is zero at z = 0)
    n(s) = (c = acc(0.01*(1 + r*s), 0.0; g=g1(acc(0.01, 0.0))); last(go((acc(0.01, 0.0), c, ring(g1(c)))  ; u=AT0))[6])
    h = min(2.0^-10, 1e-3/r)
    num = (n(h) - n(-h))/2h
    w = walk((a, b, ring(FD.value(g); a=V(0.02), phase=V(0.2), kw...)))[end]
    @printf("%-8s gamma0 given in %-8s r=%-9.3g dgamma/dt=%-12.5g 16 eps S=%-10.3g | follow %s pz'=%.6g | plain next: %-30s pz'=%.6g  numeric=%.6g  error %.3g %%\n",
        V, gammaV, r, FD.partials(g)[1], 16*w.e*FD.partials(w.S)[1], short(follow), p, short(plain), q, num, 100*abs(q - num)/abs(num))
end
for r in (0.1, 0.2, 10.0, 1000.0, 4000.0, 5000.0); case(Float32, r); end
for r in (1e-6, 5e-6, 8.5e-6, 9e-6, 0.1); case(Float64, r); end
# every field is Float64 except that station 1 is given gamma0 = 3.0f0 (an exact number)
