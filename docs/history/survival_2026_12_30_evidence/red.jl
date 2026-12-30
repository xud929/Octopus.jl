# Run at the trial revision against the activated baseline source export.
using Octopus, Test
suite = Meta.parseall(read("test/suite/common.jl", String))
helper = only(x for x in suite.args if Meta.isexpr(x, :function) &&
              occursin("rounding_suite_survival(", string(x.args[1])))
Core.eval(@__MODULE__, helper)
@testset "Survival" begin
    for T in (Float32, Float64)
        @testset "$T" begin
            rounding_suite_survival(T)
        end
    end
end
