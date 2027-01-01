# Run the suite's injection test from the project root, without loading a backend.
using Test
include(joinpath(pwd(), "test", "suite_structure.jl"))
_suite_dir() = joinpath(pwd(), "test", "suite")
path = joinpath(_suite_dir(), "task_selection.jl")
title = "API migration checks the number and identity of attached beams"
block = only(u for u in suite_units(read(path, String); filename=path)
             if u.kind == :testset && u.name == title)
counts = Test.get_test_counts(Core.eval(Main, block.expr))
@assert counts.passes > 0 && counts.broken == 0
println("OCT-MIGRATION-ARITY verified")
