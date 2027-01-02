# False acceptance at first and second order with a line that composes for every t. Voltage route, seed = time in
# seconds. Two bunchers at opposite zero crossings, phases +pi/2 + w t and -pi/2 + w t, equal volts: the energy
# returns to e0 for every t. Station 3 on crest has V (1 + c(t)). Then a ring at a PLAIN energy.
include("lib.jl")
const M, V0, E = 938.27208816e6, 1e7, 3*938.27208816e6
second(x) = FD.partials(FD.partials(x)[1])[1]
function line(t, c, follow; w=2pi*F)
    p1, p2 = pi/2 + w*t, -pi/2 + w*t
    e1 = E + V0*cos(p1)
    e2 = e1 + V0*cos(p2)
    v3 = V0*(1 + c(t))
    e3 = e2 + v3*cos(0.31)
    e = follow ? e3 : O._primal(e3)
    T = typeof(t)
    return (vacc(V0, p1; e0=E, mc2=M, numeric_type=T), vacc(V0, p2; e0=e1, mc2=M, numeric_type=T), vacc(v3, 0.31; e0=e2, mc2=M, numeric_type=T),
            vring(e, M; numeric_type=T))
end
println("first order, c = t/tau")
for tau in (1e-3, 1.0, 1e3, 1e4, 2e4, 3e4, 1e5)
    t = D(0.0, 1.0)
    f, x = go(line(t, s -> s/tau, true); u=AT0); p, y = go(line(t, s -> s/tau, false); u=AT0)
    h = 1e-3tau
    n(s) = last(go(line(s, q -> q/tau, true; w=0.0); u=AT0))[6]
    w = walk(line(t, s -> s/tau, false))[end]
    @printf("tau=%-7.3g dgamma/dt=%-11.4g 16epsS=%-9.3g follow %s pz'=%.6g  plain next %s pz'=%.6g  numeric %.6g\n", tau, FD.partials(w.b)[1], 16eps()*FD.partials(w.S)[1],
        short(f), FD.partials(x[6])[1], short(p), FD.partials(y[6])[1], (n(h) - n(-h))/2h)
end
println("second order, c = (t/tau)^2/2")
for tau in (1e-5, 1e-3, 3e-3, 6e-3, 8e-3, 2e-2, 1e-1)
    t = D(D(0.0, 1.0), D(1.0, 0.0))
    c(s) = (s/tau)^2/2
    f, x = go(line(t, c, true); u=AT0); p, y = go(line(t, c, false); u=AT0)
    n(s) = last(go(line(s, c, true; w=0.0); u=AT0))[6]
    h = tau/16
    w = walk(line(t, c, false))[end]
    @printf("tau=%-7.3g d2gamma/dt2=%-11.4g 16epsS=%-9.3g follow %s pz''=%.6g  plain next %s pz''=%.6g  numeric %.6g\n", tau, second(w.b), 16eps()*second(w.S),
        short(f), second(x[6]), short(p), second(y[6]), (n(h) - 2n(0.0) + n(-h))/h^2)
end
