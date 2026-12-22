using Octopus
import CUDA
O=Octopus
println("julia=",VERSION," default threads=",Threads.nthreads(:default)," path=",pathof(O))
@assert CUDA.functional()
println("GPU=",CUDA.name(CUDA.device()))
@assert validate_configuration_metadata()
@assert validate_element_metadata().passed
@assert O._reference_program_effectiveness()
println("metadata and reference_program passed")
a=b=0
for S in registered_element_specs()
    meta=element_meta(S)
    k=kind(S)
    element_help(k;io=devnull)
    element_help(meta.stored_kernel_of === nothing ? meta.friendly_constructor : example_spec(S); io=devnull)
    fields = filter(key->O._turn_field_allowed(example_spec(S),key),keys(parameter_schema(S)))
    if !isempty(fields)
        body = filter(key -> !(key in O._PLACEMENT_PARAM_KEYS),fields)
        @assert isempty(body) || !isempty(methods(O._turn_realiser,Tuple{Any,S,Any,Any,Any}))
        global a+=1
        global b+=length(fields)
    end
    println("help ",k," both forms, eligible ",length(fields)," ", join(fields,','))
end
println(a, " kinds ", b," eligible metadata fields")
mktempdir() do dir
    path=joinpath(dir,"snapshot.md")
    write_registry_snapshot(path)
    @assert read(path)==read("docs/registry_snapshot.md")
end
println("snapshot matches")
for c in (KnobEffectivenessContract(),ElementParameterEffectivenessContract(),PublicConfigurationEffectivenessContract(),SymplecticityContract())
    println("running ",nameof(typeof(c)))
    flush(stdout)
    r=validate(c)
    @show r.status r.message
    @assert r.passed
    flush(stdout)
end
