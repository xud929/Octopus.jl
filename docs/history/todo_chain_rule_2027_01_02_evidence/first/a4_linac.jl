# False acceptance in Float64 on an ordinary electron linac. Ten stations on crest, 500 MV each, 2.856 GHz,
# e0 = 100 MeV. Seed = time t in seconds: every phase is 2 pi f t (zero at t = 0) and every voltage drifts as
# V (1 + r t). Behind it a ring cavity by voltage whose e0 is a PLAIN number. Particle on the RF phase (z = 0).
include("lib.jl")
const ME, E1, V0, FS = 0.51099895e6, 1e8, 5e8, 2.856e9
function line(t, r, follow; w=2pi*FS)
    TT = typeof(t); e = E1 + zero(t); s = Any[]
    for _ in 1:10
        v, p = V0*(1 + r*t), w*t
        push!(s, ThinAcceleratingCavitySpec(FS; voltage=v, e0=e, mc2=ME, phase=p, numeric_type=TT))
        e = e + v*cos(p)
    end
    push!(s, ThinRFCavitySpec(FS; voltage=5e8, e0=follow ? e : O._primal(e), mc2=ME, phase=0.2, numeric_type=TT))
    return Tuple(s)
end
U = (1e-4, 1e-6, -1e-4, -3e-6, 0.0, 1e-3)
for r in (1e-5, 3e-5, 5e-5, 1e-4, 1e-3)
    t = D(0.0, 1.0)
    w = walk(line(t, r, false))[end]
    p, y = go(line(t, r, false); u=U); f, x = go(line(t, r, true); u=U)
    h = 1e-3/r
    n(s) = last(go(line(s, r, true; w=0.0); u=U))
    num = (n(h) .- n(-h))./2h
    @printf("r=%-7.3g/s dgamma/dt=%-9.4g 16epsS=%-9.4g follow: %s pz'=%.7g px'=%.5g | plain: %s pz'=%.7g px'=%.5g | numeric (phases held) pz'=%.7g px'=%.5g | error of accepted pz' %.3g %%\n", r, FD.partials(w.b)[1], 16eps()*FD.partials(w.S)[1],
        short(f), FD.partials(x[6])[1], FD.partials(x[2])[1], short(p), FD.partials(y[6])[1], FD.partials(y[2])[1], num[6], num[2], 100abs(FD.partials(y[6])[1]/num[6] - 1))
end
