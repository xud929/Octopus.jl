# Every refusal I can produce, and its printed remedy followed to the letter. `>` lines are the remedy.
include(joinpath(@__DIR__, "lib.jl"))
const M = 938.27208816e6
T = typeof(D(1.0, 1.0)); P = O._primal
m = D(M, 1.0); d = D(0.01, 1.0); t = D(0.0, 1.0)
tv(x; n=x) = TurnValue([x]; name="v", nominal=n)
ref = ReferenceParticle(; charge=1.0, mc2=1e9, E0=3e9)
say(name, l; kw...) = (r = first(go(l; kw...)); println(rpad(name, 74), " ", short(r)); flush(stdout); r)
safe(f) = try f() catch e; println("    BUILD ERROR ", first(sprint(showerror, e), 260)); nothing end
println("== the message"); println(first(go((acc(d, 0.31), ring(P(g1(acc(d, 0.31))); numeric_type=T)))))
println("== after an accelerating cavity")
for (name, s) in (("strength", acc(d, 0.31)), ("voltage, mc2 seeded", vacc(1e7, 0.31; e0=3.3m, mc2=m)), ("zero crossing", acc(d, pi/2)), ("200 pi", acc(0.01, D(200pi, 1.0))),

                  ("live phase", acc(d, tv(0.31))), ("live strength", acc(tv(0.01), D(0.31, 1.0); numeric_type=T)), ("Float32 given gamma0", acc(d, 0.31; g=3.3f0)))
    safe() do
        c = compile_runtime(s); g = hasproperty(c, :base) ? c.base.gamma1 : c.gamma1
        say("$name: plain", (s, ring(P(g); numeric_type=T))); say("  > gamma0 = gamma1", (s, ring(g)))
        say("  > e0 = gamma0*mc2, plain mc2", (s, vring(g*M, M))); say("  > e0 = gamma0*mc2, seeded mc2", (s, vring(g*m, m)))
        say("  > the same with a PTC cavity", (s, RFCavitySpec(; L=0.25, frequency=F, voltage=1e7, e0=g*m, mc2=m)))
        say("  > the next station by voltage, then its own exit", (q = vacc(1e6, 0.1; e0=g*m, mc2=m); (s, q, ring(g1(q)))))
    end
end
println("== after a ring cavity: \"that is the same gamma0\"")
for (name, mk) in (("thin ring by voltage", (e, c; kw...) -> vring(e, c; kw...)), ("PTC ring by voltage", (e, c; kw...) -> RFCavitySpec(; L=0.25, frequency=F, voltage=1e7, e0=e, mc2=c, kw...)),
                   ("thin ring by voltage, live phase", (e, c; kw...) -> vring(e, c; phase=tv(0.2), kw...)), ("thin ring by voltage, offset", (e, c; kw...) -> vring(e, c; x_offset=1e-3, kw...)))
    safe() do
        r = mk(293.1m, m)
        say("$name, e0 = 293.1*mc2, then gamma0 = 293.1", (r, ring(293.1; numeric_type=T)))
        say("  > the same gamma0, written 293.1 (the letter of the message)", (r, ring(293.1; numeric_type=T)))
        say("  > the same e0 and mc2 beside a voltage", (r, vring(293.1m, m)))
        safe(() -> say("  > gamma0 = compile_runtime(ring).gamma0", (r, ring(compile_runtime(r).gamma0))))
        safe(() -> say("  > gamma0 = compile_runtime(ring).base.gamma0", (r, ring(compile_runtime(r).base.gamma0))))
        say("  > gamma0 = e0/mc2 of the ring", (r, ring((293.1m)/m)))
    end
end
bad = count(g -> !all(w -> w.agree, walk((vring(g*m, m), ring(g; numeric_type=T)))), (20:3000) ./ 10)
println("ring by voltage then the plain number: refused $bad of 2981")
say("ring gamma0 = 3.3f0, then e0 = 3.3*mc2", (ring(3.3f0; numeric_type=T), vring(3.3m, m)))
say("  > e0 = 3.3f0*mc2", (ring(3.3f0; numeric_type=T), vring(3.3f0*m, m)))
println("== a live ring over two turns")
two = TurnValue([3.0, 4.0]; name="g", nominal=3.0)
say("live plain gamma0 beside a seeded strength", (ring(two; a=d), ring(two; a=2d)); turns=2)
say("live e0 and seeded mc2, then the live gamma0", (ElementSpec{:rf_cavity}(; L=0.25, frequency=F, voltage=1e7, e0=TurnValue([3.0M, 4.0M]; name="e", nominal=3.0M), mc2=m, charge=1), ring(two; numeric_type=T)); turns=2)
println("== entry link, a reference in scope")
r1 = say("dual gamma0", (ring(D(3.0, 1.0)),); context=ref); println("   ", r1)
say("  > a fixed gamma0", (ring(3.0; a=d),); context=ref); say("  > the coordinates alone", (ring(D(3.0, 1.0)),))
r2 = say("seeded mc2", (vring(3.0*D(1e9, 1.0), D(1e9, 1.0)),); context=ref); println("   ", first(r2, 420)); say("  > the coordinates alone", (vring(3.0*D(1e9, 1.0), D(1e9, 1.0)),))
e0z = 3.0*D(1e9, 0.0); say("zero partials", (vring(e0z, D(1e9, 0.0)),); context=ref)
r3 = say("dual station, reference in scope", (acc(d, 0.31), ring(g1(acc(d, 0.31)))); context=ref); println("   ", r3); say("  > the coordinates alone", (acc(d, 0.31), ring(g1(acc(d, 0.31)))))
r4 = say("live dual station whose nominal gain is zero, last in the line", (acc(tv(0.01; n=0.0), D(0.31, 1.0); numeric_type=T),); context=ref); println("   ", first(r4, 300))
println("== a real Beam as first link")
beam(TT; E0=3e9) = Beam(Phase6DRep(map(v -> [TT(v)], GEN)...), CPUThreadsBackend; reference=ReferenceParticle(; charge=1.0, mc2=1e9, E0=E0))
function onbeam(l, TT)
    b = beam(TT); try execute!(TrackingTask(l), b); "ACCEPTED pz'=$(FD.partials(b.rep.pz[1])[1])" catch e; first(sprint(showerror, e), 330) end
end
println("dual strength: ", onbeam((ring(3.0; a=d),), T)); println("dual gamma0: ", onbeam((ring(D(3.0, 1.0)),), T)); println("e0 seeded 1 eV: ", onbeam((vring(D(3e9, 1.0), 1e9),), T))
println("e0 seeded 1e-25 eV: ", onbeam((vring(D(3e9, 1e-25), 1e9),), T)); println("dual station: ", onbeam((acc(d, 0.31),), T))
println("== Float32 and its numeric twin")
T32 = FD.Dual{Nothing,Float32,1}
for g in (3.0303f0, 3.1f0)
    n = first(go((acc(0.01f0, 0.31f0; g=3f0, numeric_type=Float32), ring(g; a=0.02f0, phase=0.2f0, numeric_type=Float32)))); q = first(go((acc(T32(0.01f0), 0.31f0; g=3f0, numeric_type=T32), ring(g; a=0.02f0, phase=0.2f0, numeric_type=T32))))
    println("same text as the numeric line at gamma0=$g: ", n == q); n == q || println("   numeric ", first(n, 330), "\n   dual    ", first(q, 330))
end
