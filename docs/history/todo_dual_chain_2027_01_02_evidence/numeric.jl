# Bitwise record of numeric chains: coordinates as hex, refusals as text. Compare the two trees with diff.
using Octopus
const O = Octopus
const F, G = 394e6, 3.0
const u = (.003, .002, -.0001, -.0003, .035, .002)
const ref = ReferenceParticle(; charge=1., mc2=1e9, E0=3e9)
hex(x) = string(reinterpret(x isa Float32 ? UInt32 : UInt64, x), base=16)
n = 0
function record(label, specs...; T=Float64, turns=2, beam=false, scoped=false)
    global n += 1
    r = Phase6DRep(map(v -> T[v, -v/3, 2v], u)...)
    obj = beam ? Beam(r, CPUThreadsExecutionPolicy(); reference=ref) : r
    go() = (t = TrackingTask(specs; policy=CPUThreadsExecutionPolicy(threads=4)); execute!(t, obj; turns); execute!(t, obj; turns=1, start_turn=0))
    out = try
        scoped ? Base.ScopedValues.with(go, O._REFERENCE_CONTEXT => ref) : go()
        join((hex(x) for a in coordinate_arrays(r) for x in a), " ") * (beam ? " E0 " * hex(obj.reference.E0) : "")
    catch err
        string(typeof(err), ": ", sprint(showerror, err), " | ", join((hex(x) for a in coordinate_arrays(r) for x in a), " "))
    end
    println(n, " ", label, " ", T, " beam=", beam, " scoped=", scoped, " => ", replace(out, "\n" => " "))
    flush(stdout)
end
exitg(s, g=G, p=.31) = last(O._accelerating_exit_pair(s, p, O._beta_from_gamma(g), g))
tab(x...; nominal=x[1], name="t") = TurnValue([x...]; nominal, name)
for T in (Float64, Float32), beam in (false, true)
    ring(s; g=G, phase=.31, kw...) = ThinRFCavitySpec{T}(F; strength=s, gamma0=g, phase, kw...)
    acc(s; g=G, phase=.31, kw...) = ThinAcceleratingCavitySpec{T}(F; strength=s, gamma0=g, phase, kw...)
    ptc(s; g=G, kw...) = RFCavitySpec{T}(; L=.5, frequency=F, strength=s, gamma0=g, kw...)
    rv(v; kw...) = ThinRFCavitySpec{T}(F; voltage=v, phase=.2, kw...)
    record("ring", ring(.01); T, beam)
    record("ring ring", ring(.01), ring(.02); T, beam)
    record("ring ring L", ring(.01; L=.6), ring(.02; L=.3); T, beam)
    record("ring ring live", ring(.01; phase=tab(.1, .2, .3)), ring(.02; phase=tab(.1, .2, .3)); T, beam)
    record("ring ring mismatch", ring(.01), ring(.02; g=3.1); T, beam)
    record("ring ring near", ring(.01), ring(.02; g=3*(1+5e-11)); T, beam)
    record("ring ring just over", ring(.01), ring(.02; g=3*(1+2e-10)); T, beam)
    record("ring ring live gamma", ring(.01; g=tab(3., 3., 3.)), ring(.02); T, beam)
    record("ring ring live gamma breaks", ring(.01; g=tab(3., 3.1, 3.)), ring(.02); T, beam)
    record("acc", acc(.01); T, beam, turns=1)
    record("acc ring", acc(.01), ring(.02; g=exitg(.01)); T, beam, turns=1)
    record("acc acc ring", acc(.01), acc(-.02; g=exitg(.01)), ring(.02; g=exitg(-.02, exitg(.01))); T, beam, turns=1)
    record("acc ring mismatch", acc(.01), ring(.02); T, beam, turns=1)
    record("acc ring live", acc(.01; phase=tab(.31)), ring(.02; g=exitg(.01)); T, beam, turns=1)
    record("acc ring live breaks", acc(.01; phase=tab(.4; nominal=.31)), ring(.02; g=exitg(.01)); T, beam, turns=1)
    record("acc physical", acc(.01), rv(1e6); T, beam, turns=1)
    record("acc live physical", acc(tab(.012; nominal=.01)), rv(1e6); T, beam, turns=1)
    record("acc live physical ptc", acc(tab(.012; nominal=.01)), ptc(.01; g=exitg(.01)); T, beam, turns=1)
    record("ptc ptc", ptc(.01), ptc(.02); T, beam)
    record("ptc ring", ptc(.01), ring(.02); T, beam)
    record("ring ptc mismatch", ring(.01), ptc(.02; g=3.1); T, beam)
    record("voltage", rv(1e6; e0=3e9, mc2=1e9), rv(2e6; e0=3e9, mc2=1e9); T, beam)
    record("voltage species", rv(1e6; e0=6e9, mc2=2e9), rv(2e6; e0=6e9, mc2=2e9); T, beam)
    record("voltage energy", rv(1e6; e0=3.3e9, mc2=1e9); T, beam)
    record("ptc voltage live", RFCavitySpec{T}(; L=.5, frequency=F, voltage=1e6, e0=tab(3e9, 3e9), mc2=1e9), ring(.01); T, beam)
    record("particle", ThinRFCavitySpec{T}(F; strength=.01, reference=ref), ThinRFCavitySpec{T}(F; strength=.01, reference=ref); T, beam)
end
# the untyped all-Float32 voltage route
record("untyped narrow", ThinRFCavitySpec(394f6; voltage=1f6, e0=3.1f9, mc2=1.1f9), ThinRFCavitySpec(394f6; voltage=1f6, e0=3.1f9, mc2=1.1f9))
println("cases ", n)
