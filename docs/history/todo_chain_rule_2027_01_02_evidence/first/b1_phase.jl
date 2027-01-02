# False refusal: the station phase carries whole periods. The partial of the exit is the roundoff of 2 pi n.
include("lib.jl")
T = typeof(D(1.0, 1.0))
function summary(name, mk, num)
    bad = Int[]
    for n in 0:400
        w = walk(mk(n))
        all(x -> x.agree, w) || push!(bad, n)
    end
    println(rpad(name, 60), " refused for ", length(bad), " of 401 whole periods, first ", first(bad, 6))
    isempty(bad) && return
    for n in bad[[1, end]]
        w = walk(mk(n))[end]
        txt, _ = go(mk(n))
        numeric = [short(first(go(num(n, h)))) for h in (0.0, 1e-7, 1e-6, 1e-5)]
        println("   n=$n task: $(short(txt))  exit partial $(comps(w.b)[2:end]) S $(comps(w.S)[2:end]) residue/eps/S $(maximum(abs, filter(isfinite, comps(w.d)[2:end]./comps(w.S)[2:end]))/eps())  numeric line at seed steps 0,1e-7,1e-6,1e-5: $numeric")
    end
end
# a) on crest, phase seeded in radians, plain next energy
summary("crest, phase seed, plain next gamma0", n -> (s = acc(0.01, D(2pi*n, 1.0)); (s, ring(O._primal(g1(s)); numeric_type=T))),
        (n, h) -> (acc(0.01, 2pi*n + h), ring(g1(acc(0.01, 2pi*n)))))
# b) zero crossing, strength seeded, plain next energy 3.0
summary("zero crossing, strength seed, plain next gamma0 = 3.0", n -> (acc(D(0.01, 1.0), pi/2 + 2pi*n), ring(3.0; numeric_type=T)),
        (n, h) -> (acc(0.01 + h, pi/2 + 2pi*n), ring(3.0)))
# c) phase written 2 pi F t0 with F t0 whole, seeded in t0 (seconds)
summary("crest, phase = 2 pi F t0, t0 seeded in s", n -> (s = acc(0.01, 2pi*F*D(n/F, 1.0)); (s, ring(O._primal(g1(s)); numeric_type=T))),
        (n, h) -> (acc(0.01, 2pi*F*(n/F + h/F/6)), ring(g1(acc(0.01, 2pi*F*(n/F))))))
# d) the same crest seeded in the RF frequency (Hz)
summary("crest, phase = 2 pi f t0, f seeded in Hz", n -> (s = acc(0.01, 2pi*D(F, 1.0)*(n/F)); (s, ring(O._primal(g1(s)); numeric_type=T))),
        (n, h) -> (acc(0.01, 2pi*(F + h*100)*(n/F)), ring(g1(acc(0.01, 2pi*F*(n/F))))))
# e) the bump of two stations half a period apart, strength seeded (voltage route)
M = 938.27208816e6; e0 = 3M
summary("volts +V then phase pi + 2 pi n, V seeded, plain next", n -> (v = D(1e7, 1e7); s = vacc(v, 0.0; e0=e0, mc2=M); (s, vacc(v, pi + 2pi*n; e0=e0 + v, mc2=M), vring(e0, M; numeric_type=T))),
        (n, h) -> (v = 1e7*(1+h); (vacc(v, 0.0; e0=e0, mc2=M), vacc(v, pi + 2pi*n; e0=e0 + v, mc2=M), vring(e0, M))))
# f) the printed remedy
s = acc(0.01, D(2pi*100, 1.0)); println("remedy gamma0 = compile_runtime(spec).gamma1 at n=100: ", short(first(go((s, ring(g1(s)))))))
