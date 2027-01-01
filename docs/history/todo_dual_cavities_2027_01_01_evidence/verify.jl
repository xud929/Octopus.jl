# The plan invokes the main project, where ForwardDiff is a test dependency.
# Resolve it from the local depot only, leaving the checkout untouched.
using Octopus, Test, Pkg
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")
if Base.find_package("ForwardDiff") === nothing
    Pkg.offline(true)
    isempty(Pkg.Registry.reachable_registries()) && error("need a local registry and the test dependencies")
    env = mktempdir(first(DEPOT_PATH))
    Pkg.activate(env)
    withenv("JULIA_PKG_PRECOMPILE_AUTO" => "0") do
        Pkg.add(PackageSpec(name="ForwardDiff", version="1"))
    end
    Pkg.activate(".")
    push!(LOAD_PATH, env)
end
using ForwardDiff
@assert Base.get_extension(Octopus, :OctopusForwardDiffExt) !== nothing
include(abspath("test/suite_structure.jl"))
path = joinpath("test", "suite", "turn_modulation.jl")
units = suite_units(read(path,String); filename=path)
for title in ("The arc survey accepts fixed dual lengths and refuses length derivatives",
              "Thin cavity tasks retain a static derivative beside a live phase")
    unit = only(u for u in units if u.kind == :testset && u.name == title)
    counts = Test.get_test_counts(Core.eval(Main, unit.expr))
    @assert counts.passes > 0 && counts.broken == 0
end
println("71.6 verified")
