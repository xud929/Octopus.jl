using Octopus, Test, LinearAlgebra, ForwardDiff, Symbolics, SHA, TOML
@assert Threads.nthreads(:default) == 4
@assert Octopus.CUDA.functional()
println("ROOT CUDA ", Octopus.CUDA.device())
# The contract reserves its fixture stream IDs before metadata examples can
# auto-allocate them (Contracts.jl documents the ordering requirement).
configuration = validate(PublicConfigurationEffectivenessContract())
println("PUBLIC_CONFIGURATION ", configuration)
@assert configuration.passed
metadata = validate_element_metadata(; throw_on_error=true)
println("ELEMENT_METADATA ", metadata)
@assert metadata.passed
@assert validate_configuration_metadata() === true
println("CONFIGURATION_METADATA PASS")
snapshot = write_registry_snapshot()
@assert read(snapshot,String) == registry_snapshot_markdown()
println("REGISTRY_SNAPSHOT PASS ",bytes2hex(sha256(read(snapshot))))
directory=joinpath(pwd(),"docs","history","audit_madx_translation_2026_11_29_evidence")
open(joinpath(directory,"root_configuration_receipt.toml"),"w") do io
    TOML.print(io,Dict("julia_version"=>string(VERSION),"threads"=>Threads.nthreads(:default),
        "cuda_active"=>Octopus.CUDA.functional(),"device"=>string(Octopus.CUDA.device()),
        "public_configuration_passed"=>configuration.passed,
        "element_metadata_passed"=>metadata.passed,"configuration_metadata_passed"=>true,
        "registry_sha256"=>bytes2hex(sha256(read(snapshot))),
        "madx_effectiveness_metrics"=>repr(configuration.metrics[:madx_translation])) ;sorted=true)
end
println("ROOT_CONFIGURATION_FINAL_PASS")
