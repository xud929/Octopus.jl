# Numeric beams only: every bit of what execute!(task, beam) produced, in a diffable form.
using Octopus
const O = Octopus
bits(x::Float64) = string(reinterpret(UInt64, x); base=16)
bits(x::Float32) = string(reinterpret(UInt32, x); base=16)
bits(x::Union{Tuple,NamedTuple,AbstractArray}) = join(map(bits, collect(values(x))), ",")
bits(x) = repr(x)
const N = 64
coords(T) = Phase6DRep(ntuple(k -> T[1e-3 * (k in (1,3,5) ? 1.0 : 0.3) * sin(k * 1.7 + i * 0.37) for i in 1:N], 6)...)
const ref = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9 + 13)
const low = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=3.0e9)
carriers(r) = ("bare" => T -> coords(T),
    "coordinate" => T -> Beam(coords(T), CPUThreadsBackend; npart=0.6881e11),
    "flat" => T -> Beam(coords(T), CPUThreadsBackend; charge=r.charge, mc2=r.mc2, E0=r.E0, npart=0.6881e11),
    "referenced" => T -> Beam(coords(T), CPUThreadsBackend; reference=r, npart=0.6881e11))
strong(T; kw...) = GaussianStrongBeamSpec{T}(; beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6), ns=7, sigz=0.007, kw...)
physics(T) = strong(T; charge=-1.0, npart=1.7203e11)
live(v, n) = TurnValue(v; nominal=n, name="v")
lines(T) = (
    ("ring", low, 3, 0, () -> (ThinRFCavitySpec{T}(394.0e6; strength=0.01, gamma0=3.0, phase=0.31, L=0.5),)),
    ("ring live", low, 2, 0, () -> (ThinRFCavitySpec{T}(394.0e6; strength=0.01, gamma0=3.0, phase=live([0.3, 0.2], 0.1)),)),
    ("ring voltage", low, 2, 0, () -> (ThinRFCavitySpec{T}(394.0e6; voltage=1.0e6, phase=0.31),)),
    ("accelerating", low, 1, 0, () -> (ThinAcceleratingCavitySpec{T}(394.0e6; strength=0.01, gamma0=3.0, phase=0.31),)),
    ("accelerating live", low, 1, 0, () -> (ThinAcceleratingCavitySpec{T}(394.0e6; strength=live([0.02], 0.01), gamma0=3.0, phase=0.31),)),
    ("accelerating voltage twice", low, 1, 0, () -> (ThinAcceleratingCavitySpec{T}(394.0e6; voltage=3.0e7, phase=0.31), ThinAcceleratingCavitySpec{T}(394.0e6; voltage=2.0e7))),
    ("accelerating, strong", low, 1, 0, () -> (physics(T), ThinAcceleratingCavitySpec{T}(394.0e6; voltage=3.0e7, phase=0.31), physics(T), ThinRFCavitySpec{T}(394.0e6; voltage=1.0e6))),
    ("accelerating live, strong", low, 1, 0, () -> (physics(T), ThinAcceleratingCavitySpec{T}(394.0e6; voltage=live([3.0e7], 1.0e7), phase=0.31), physics(T))),
    ("crab", ref, 2, 0, () -> (ThinCrabCavitySpec{1,T}(394.0e6; strengthX=(0.01,), phase=(0.31,)),)),
    ("PTC rf", low, 2, 0, () -> (RFCavitySpec{T}(; L=0.5, frequency=394.0e6, strength=0.01, gamma0=3.0),)),
    ("strong physics", ref, 2, 0, () -> (physics(T),)),
    ("strong live", ref, 2, 0, () -> (strong(T; charge=-1.0, npart=live([1.7e11, 1.5e11], 1.6e11)),)),
)
for T in (Float64, Float32), (name, r, turns, _, make) in lines(T), (cname, build) in carriers(r)
    label = "$T | $name | $cname | "
    obj = build(T)
    obj isa Beam && println(label, "factors ", map(bits, O._strong_beam_factors(obj)))
    try
        task = TrackingTask(make(); policy=CPUThreadsExecutionPolicy(threads=1))
        audit = with_execution_audit(() -> execute!(task, obj; turns))
        rep = obj isa Beam ? obj.rep : obj
        println(label, "x ", string(hash(map(a -> bits(a), coordinate_arrays(rep))); base=16), " pz1 ", bits(rep.pz[1]))
        obj isa Beam && obj.reference !== nothing && println(label, "reference ", bits(obj.reference.E0), " ", bits(obj.reference.gamma0))
        for s in execution_receipts(audit)
            s.consumer === :strong_beam_scale && println(label, "scale ", s.values.weak === nothing ? nothing : bits(s.values.weak), " ",
                join((bits(e.kbb) * "/" * bits(e.klum) for e in s.values.elements), ";"))
        end
        # the second execution reads the compile cache
        before = task.runtime_entries_cache[]
        obj2 = build(T)
        execute!(task, obj2; turns, start_turn=0)
        println(label, "cached ", task.runtime_entries_cache[] === before, " same ", coordinate_arrays(obj2 isa Beam ? obj2.rep : obj2) == coordinate_arrays(rep))
    catch err
        println(label, nameof(typeof(err)), " ", first(split(sprint(showerror, err), '\n')))
    end
end
b = Beam(coords(Float64), CPUThreadsBackend; reference=ref)
f(b) = (O._strong_beam_factors(b); nothing)
f(b); println("factors allocate ", minimum(@allocated(f(b)) for _ in 1:5))
println("factors return type ", only(Base.return_types(O._strong_beam_factors, (typeof(b),))))
