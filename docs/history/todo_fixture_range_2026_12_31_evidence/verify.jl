# Run the suite's boundary cases on real constructors without compiling tracking.
using Octopus, Test
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")
include(abspath("test/suite_structure.jl"))
path = joinpath("test", "suite", "contracts_metadata.jl")
units = suite_units(read(path, String); filename=path)
unit(name) = only(u.expr for u in units if u.name == name)
Core.eval(Main, unit("_with_fixture_registry"))
counts = Test.get_test_counts(Core.eval(Main, unit("Fixture stream groups match the free UInt64 range")))
@assert counts.passes > 0 && counts.broken == 0
println("OCT-FIXTURE-RANGE verified")
