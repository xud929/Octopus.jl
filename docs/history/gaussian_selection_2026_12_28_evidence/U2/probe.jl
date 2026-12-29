# Baseline captured with Octopus 0ca058ed from the project root, Julia 1.12.
using Octopus
const O = Octopus
const q = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
const E = "docs/history/gaussian_2026_12_28_evidence"
const K = ElementSpec{:gaussian_strong_beam}
probe=O._effectiveness_probe(ElementParameterEffectivenessContract(),K,O._element_meta_or_nothing(K))
kernel(r)=O._thin_strong_beam_spec(kbb=1e-4, beta=(1.,1.),sigma=(r*2e-3,2e-3))
println("effectiveness ",probe)
println("schema ",keys(parameter_schema(K)))
function controls()
    for thin in (probe[:thin], kernel(sqrt(1.005/.995)))
        g=GaussianStrongBeamSpec(; merge(probe,Dict(:thin=>thin))...)
        b=compile_runtime(g)
        println("eta=", (b.inner.thin.moments.a0-b.inner.thin.moments.d0)/(b.inner.thin.moments.a0+b.inner.thin.moments.d0)," q=", b(q...))
        for request in (:quadrature, :unsupported)
            try
                s=GaussianStrongBeamSpec(;merge(probe,Dict(:thin=>thin,:field_evaluator=>request))...)
                println("  request ",request," spec ",get(params(s),:field_evaluator,:absent)," equal ",isequal(b(q...),compile_runtime(s)(q...)))
            catch e
                println("  ",request," ",sprint(showerror,e))
            end
        end
    end
end
controls()
s=GaussianStrongBeamSpec(;thin=kernel(1.005),ns=1)
b=compile_runtime(s)
for t in (b.thin,params(s)[:thin])
    log=Any[]
    z=Base.ScopedValues.with(O._STRONG_BEAM_SCALE_LOG=>log) do
        compile_runtime(GaussianStrongBeamSpec(;thin=t,ns=1))
    end
    println(nameof(typeof(t))," scale log ",length(log)," comparison ",b(q...)==z(q...))
end
Base.include(O,joinpath(pwd(),E,"candidate.jl"))
Base.include(O,joinpath(pwd(),E,"live","response_variant.jl"))
println("experimental GL24")
Base.invokelatest(controls)
width = TurnValue(Float32[0.001, 0.002]; name="sx", nominal=0.001)
dynamic = GaussianStrongBeamSpec(;name="G", kbb=1.0e-6, ns=3,sigz=0.1,
                                beta=(1.,1.),sigma=(width,2.e-3))
record = param(dynamic,:_turn_inputs)
println("record ",keys(record))
t = Dict{String,Any}()
dumped = machine_toml(Machine(Lattice(BeamLine("D",dynamic))),t)
@assert machine_toml(parse_machine(dumped;tables=t))==dumped
println("roundtrip preserved, incompatible after unconditional key insertion ",
        keys(record) != keys(merge(record,(;field_evaluator=:standard))))
