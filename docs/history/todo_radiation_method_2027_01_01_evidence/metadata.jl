using Octopus, Test
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")

@testset "Radiation method metadata" begin
    println("Julia ", VERSION, " / ", Threads.nthreads(), " threads")
    # The separate machine-description block runs validate_element_metadata.
    @test required_contracts(LumpedRadSpec) == [ElementTrackingBackendConsistencyContract]
    for query in (LumpedRadSpec, :lumped_radiation)
        help = sprint(element_help, query)
        @test occursin("lumped_radiation", help)
        @test occursin("tracking_method", help)
        methods_line = only(filter(s -> startswith(s, "Supported tracking methods:"), split(help, '\n')))
        println(query, " ", methods_line)
        @test all(M -> occursin(string(nameof(M)), methods_line), supported_tracking_methods(LumpedRadSpec))
    end
    mktempdir() do dir
        path = write_registry_snapshot(joinpath(dir, "registry_snapshot.md"))
        @test read(path) == read("docs/registry_snapshot.md")
    end
    println("Contracts ", required_contracts(LumpedRadSpec))
end

# Existing PTC rejection contract (test/suite/contracts_metadata.jl).
# Membership follows the runtime owners. These methods still fail at compile.
@testset "Non-radiation PTC method selection" begin
    owners = Set(Base.unwrap_unionall(m.sig).parameters[2] for m in methods(Octopus._ptc_body_kick))
    seen = Set{Any}()
    for T in registered_element_specs()
        runtime = runtime_type(T, Symplectic6DMap)
        runtime in owners || continue
        push!(seen, runtime)
        s = example_spec(T)
        @test compile_runtime(s).method === Symplectic6DMap()
        invalid = element_meta(T).friendly_constructor(; params(s)..., tracking_method=NonSymplectic6DMap())
        @test_throws MethodError compile_runtime(invalid)
    end
    @test !isempty(seen) && seen == owners
end
