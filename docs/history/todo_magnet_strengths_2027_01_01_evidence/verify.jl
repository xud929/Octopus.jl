# Lightweight transfer check. The two-turn tracking comparison runs separately.
using Octopus, Test
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")
include(abspath("test/suite_structure.jl"))
path = joinpath("test", "suite", "turn_modulation.jl")
title = "set_param! rejects construction-only magnet names before storage"
unit = only(u for u in suite_units(read(path,String); filename=path)
            if u.kind == :testset && u.name == title)
counts = Test.get_test_counts(Core.eval(Main,unit.expr))
@assert counts.passes > 0 && counts.broken == 0
println("71.3 verified")
