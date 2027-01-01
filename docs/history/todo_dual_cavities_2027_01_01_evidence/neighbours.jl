using Octopus, ForwardDiff
const O = Octopus
const F = ForwardDiff
const d = F.Dual(0.01,1.0)
const ref = ReferenceParticle(charge=1, mc2=1e9, E0=3e9)
const phases = (0.2, TurnValue([0.2]; nominal=0.1, name="phase"))
@assert only(ARGS) in ("before","after")
function readlength(x)
    try
        O.total_length(BeamLine("probe",x))
    catch err
        err isa MethodError && err.f === Float64 && return :conversion
        err isa ArgumentError && occursin("survey requires a fixed L",err.msg) && return :refused
        rethrow()
    end
end
function grid()
    rows = Dict{Symbol,Int}()
    for C in (ThinRFCavitySpec, ThinAcceleratingCavitySpec), ctor in (C,C{typeof(d)}),
        kw in ((;strength=d,gamma0=3.),(;voltage=d*1e9),(;voltage=d*1e9, reference=ref)),
        phase in phases, len in ((;),(;L=0.25))
        s = ctor(4e8; kw...,phase,len...)
        l = get(len,:L,0.)
        @assert s.L === typeof(d)(l)
        op = length(kw) == 1 ? compile_runtime(s; reference=ref) : compile_runtime(s)
        base = phase isa Real ? op : op.base
        @assert base.L === s.L
        a = base.strength
        @assert a === (haskey(kw,:strength) ? d : F.Dual(0.0035355339059327372,0.35355339059327373))
        for (obj,name) in ((s,:spec),(op,:runtime))
            v = readlength(obj)
            key = Symbol(name,:_,v === l ? :ok : v)
            rows[key] = get(rows,key,0)+1
        end
    end
    @show sort!(collect(rows))
    expected = only(ARGS) == "before" ? :conversion : :ok
    @assert rows == Dict(Symbol(name,:_,expected) => 48 for name in (:spec,:runtime))
    for (C,K) in ((ThinRFCavitySpec,:thin_rf_cavity),(ThinAcceleratingCavitySpec,:thin_accelerating_cavity)),
        phase in phases,len in ((;),(;L=0.25))
        raw = ElementSpec{K}(;frequency=4e8,strength=d,gamma0=3.,phase,len...)
        @assert readlength(raw) === get(len,:L,0.)
        for kw in ((;strength=0.01,gamma0=3.),(;voltage=1e7),(;voltage=1e7,reference=ref))
            @assert readlength(C(4e8;kw...,phase,len...)) === get(len,:L,0.)
            L = F.Dual(get(len,:L,0.),1.)
            active = C(4e8;kw...,phase,L)
            @assert readlength(active) === (ARGS[1] == "before" ? :conversion : :refused)
        end
    end
    println("8 raw, 24 ordinary, 24 active")
end
grid()
for spec in (DriftSpec{typeof(d)}(L=.25), SolenoidSpec{typeof(d)}(L=.25,ks=.02),
        RFCavitySpec{typeof(d)}(L=.25,frequency=4e8,strength=d,gamma0=3.),
        ThinCrabCavitySpec{1}(4e8;strengthX=(d,)))
    a, b = readlength(spec), readlength(compile_runtime(spec))
    println(O.kind(spec)," spec=",a," runtime=",b)
    expected = O.kind(spec) === :thin_crab_cavity ? 0.0 : only(ARGS) == "before" ? :conversion : 0.25
    @assert a === b === expected
end
