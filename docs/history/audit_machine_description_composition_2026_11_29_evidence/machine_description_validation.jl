using Octopus, Test

@testset "Machine description metadata and effectiveness" begin
    @test validate_element_metadata(; throw_on_error=true).passed
    @test validate_configuration_metadata()
    by_kind = sprint(io -> element_help(:line; io=io))
    by_type = sprint(io -> element_help(BeamLine; io=io))
    @test occursin("expand=false", by_kind)
    @test occursin("expand=false", by_type)
    result = validate(PublicConfigurationEffectivenessContract())
    println("PUBLIC CONFIGURATION: ", result.message)
    println("PUBLIC CONFIGURATION METRICS: ", result.metrics)
    if get(result.metrics, :cuda_status, nothing) === :skipped
        @test !result.passed && result.status === :skipped
        @test startswith(result.message, "CPU configuration checks passed;")
        @test_skip false # CUDA effectiveness is explicitly unrun.
    else
        @test result.passed
    end
    @test result.metrics[:machine_description][:checked] == 4
end
include(joinpath(pwd(), "validation", "tracking_backend_consistency.jl"))
