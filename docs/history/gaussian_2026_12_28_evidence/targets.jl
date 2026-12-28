using Octopus, CUDA
const O = Octopus
println("Julia ",VERSION," threads=",Threads.nthreads()," CUDA functional=",CUDA.functional())
@assert Threads.nthreads()==4 && CUDA.functional()
println(CUDA.name(CUDA.device()))
@assert validate_element_metadata().passed
@assert validate_configuration_metadata()
println("element and configuration metadata passed")
n=Ref(0)
for (k,m) in sort!(collect(O.ELEMENT_META_BY_KIND);by=first)
    for query in (k, m.stored_kernel_of === nothing ? m.friendly_constructor : m.spec_type)
        io=IOBuffer()
        element_help(query; io)
        @assert occursin("Element kind: :$k\n",String(take!(io))) k
        n[]+=1
    end
end
println(n[]," element help calls across ",length(O.ELEMENT_META_BY_KIND)," kinds")
solver_help(; io=devnull)
mktempdir() do dir
    path = joinpath(dir,"registry.md")
    write_registry_snapshot(path)
    @assert read(path) == read("docs/registry_snapshot.md")
    println("registry snapshot unchanged")
end
for c in (PublicConfigurationEffectivenessContract(), ElementParameterEffectivenessContract())
    println("starting ",typeof(c))
    flush(stdout)
    r=validate(c)
    println(typeof(c)," ",r.status," ",r.message)
    for k in (:beam_initialization_cpu,:beam_initialization_cuda,:machine_description)
        haskey(r.metrics,k) && println(k," ",r.metrics[k])
    end
    @assert r.status === :passed
end
for t in (GaussianPoissonSolver, GaussianPICPoissonSolver)
    solver=t()
    for q in (t,solver)
        io=IOBuffer()
        solver_help(q;io)
        @assert occursin(string(nameof(t)),String(take!(io)))
    end
    @assert !hasproperty(solver_option_schema(t),:field_evaluator)
    @assert !hasproperty(solver_configuration(solver),:field_evaluator)
    println(t, " help and installed choices checked")
end
