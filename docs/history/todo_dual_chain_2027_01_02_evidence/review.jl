# Replay of the two reviewers' leads through public calls. usage: julia ... review.jl GROUP
using Octopus, ForwardDiff
const O, FD, F = Octopus, ForwardDiff, 394e6
const U = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
const M = 938.27208816e6
D(x, d=1.0) = FD.Dual(x, d)
ring(a, g; kw...) = ThinRFCavitySpec(F; strength=a, gamma0=g, phase=0.2, kw...)
acc(a, phi=0.31; g=3.0, kw...) = ThinAcceleratingCavitySpec(F; strength=a, gamma0=g, phase=phi, L=0.25, kw...)
volt(e, m; v=1e7, kw...) = ThinRFCavitySpec(F; voltage=v, e0=e, mc2=m, phase=0.2, kw...)
gamma1(spec) = compile_runtime(spec).gamma1
function go(line; turns=1, ctx=nothing, kw...)
    r = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], U)...)
    f() = execute!(TrackingTask(line; kw...), r; turns)
    ctx === nothing ? f() : Base.ScopedValues.with(f, O._REFERENCE_CONTEXT => ctx)
    return r[1]
end
function say(label, f)
    out = try x = f(); x isa Tuple ? "accepted, pz = $(x[6])" : string(x) catch e; replace(sprint(showerror, e), r"\s+" => " ") end
    println(rpad(label, 46), " ", first(out, 520)); flush(stdout)
end
T = typeof(D(1.0)); d = D(0.01)
group = only(ARGS)
if group == "scale"
    m = D(M)
    say("U2-1 e0=293.1*m after gamma0=293.1", () -> go((ring(0.01, 293.1; numeric_type=T), volt(293.1m, m))))
    say("U2-1 the same numeric line, mc2+1e9", () -> go((ring(0.01, 293.1), volt(293.1*(M+1e9), M+1e9))))
    refused = count(k -> (g = k/10; try go((ring(0.01, g; numeric_type=T), volt(g*m, m))); false catch; true end), 20:10:3000)
    println("U2-1 refused of 299 gamma0 from 2 to 300: ", refused)
    z = acc(d, pi/2); g = gamma1(z); plain(a=0.02) = ring(a, 3.0; numeric_type=T)
    say("U2-2 station, plain, plain", () -> go((z, plain(), plain())))
    say("U2-2 station, gamma1, plain", () -> go((z, ring(0.02, g), plain())))
    say("U2-2 station, plain, gamma1", () -> go((z, plain(), ring(0.02, g))))
    say("U2-2 station, station at gamma1, plain exit", () -> go((z, acc(0.01, 0.2; g), ring(0.02, gamma1(acc(0.01, 0.2)); numeric_type=T))))
    say("U2-6 infinite partial beside a plain gamma0", () -> go((ring(0.01, D(3.0, Inf)), ring(0.01, 3.0; numeric_type=T))))
    say("U2-6 NaN partial beside a plain gamma0", () -> go((ring(0.01, D(3.0, NaN)), ring(0.01, 3.0; numeric_type=T))))
elseif group == "remedies"
    for kw in ((; x_offset=1e-3), (; ref_tilt=0.1))
        say("U2-3 gamma1 of a station with $(only(keys(kw)))", () -> gamma1(acc(d; kw...)))
        say("U2-3 gamma1 of the same cavity unplaced", () -> go((acc(d; kw...), ring(0.02, gamma1(acc(d))))))
    end
    live(nominal) = acc(d, TurnValue([0.31]; name="p", nominal))
    base(s) = compile_runtime(s).base.gamma1
    say("U2-4 nominal 0.19, turn 0.31, printed remedy", () -> go((live(0.19), ring(0.02, base(live(0.19))))))
    say("U2-4 nominal equal to the turn", () -> go((live(0.31), ring(0.02, base(live(0.31))))))
    energy = O._knob_define!(gensym(:energy), TurnProgram([3.0e9, 3.01e9, 3.02e9]))
    mass = O._knob_define!(gensym(:mass), T, nothing, nothing); set_knob!(mass, D(1e9, 1e9))
    program = ReferenceParticle(; charge=1.0, mc2=1e9, E0=energy)
    say("U2-5 active mc2 under a reference_program", () -> go((volt(energy, mass),); reference_program=program))
    say("U2-8 integer dual gamma0, thin", () -> go((ring(0.01, FD.Dual(3, 1)),)))
    say("U2-8 integer dual gamma0, PTC", () -> go((RFCavitySpec(; L=0.25, frequency=F, strength=0.01, gamma0=FD.Dual(3, 1)),)))
    say("U2-11 wide dual with a zero partial", () -> O._chain_plain(FD.Dual(big"0.1", big"0"), "refused"))
elseif group == "neighbours"
    D32 = FD.Dual{Nothing,Float32,1}; m32 = D32(Float32(M), FD.Partials((0f0,)))
    beam = ReferenceParticle(; charge=1.0, mc2=M, E0=3M)
    steady = TurnValue([3.0]; name="g", nominal=3.0)
    one(m, g) = (ThinRFCavitySpec(F; strength=d, gamma0=g, mc2=m, charge=1),)
    say("U2-7 dual Float32 mc2, live gamma0", () -> go(one(m32, steady); ctx=beam))
    say("U2-7 plain Float32 mc2, live gamma0", () -> go(one(Float32(M), steady); ctx=beam))
    say("U2-7 dual Float32 mc2, static gamma0", () -> go(one(m32, 3.0); ctx=beam))
    say("U2-8 removed beta0 spelling, dual", () -> ThinRFCavitySpec(F; strength=0.01, beta0=D(0.9)))
    say("U2-8 removed beta0 spelling, plain", () -> ThinRFCavitySpec(F; strength=0.01, beta0=0.9))
    say("U2-8 ReferenceParticle, dual E0", () -> ReferenceParticle(; charge=1.0, mc2=1e9, E0=D(3e9)))
    say("U2-8 typed Float64 cavity, dual gamma0", () -> go((ThinRFCavitySpec{Float64}(F; strength=0.01, gamma0=D(3.0)),)))
    say("complex strength, ring", () -> go((ring(0.01 + 1e-30im, 3.0),)))
    say("complex strength, accelerating", () -> go((acc(0.01 + 1e-30im),)))
    say("complex strength, finite RF", () -> go((RFCavitySpec(; L=0.25, frequency=F, strength=0.01 + 1e-30im, gamma0=3.0),)))
end
