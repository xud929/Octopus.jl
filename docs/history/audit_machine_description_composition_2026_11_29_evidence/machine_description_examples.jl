using Octopus
write_registry_snapshot()
include(joinpath(pwd(), "examples", "machine_description.jl"))
write_machine("examples/machine_description.toml", variant)
write_machine("examples/machine_description_bundle.toml", variant; split=:section)
@assert isempty(machine_diff("examples/machine_description.toml", "examples/machine_description_bundle.toml"))
println("COMMITTED-EXAMPLE-OUTPUT-PASS standalone and section bundle")
include(joinpath(pwd(), "examples", "weak_strong_machine_description.jl"))
