using Octopus,Test,LinearAlgebra
expressions=Meta.parseall(read("test/suite/large_lattice_execution.jl",String)).args
for expression in expressions
    expression isa Expr && expression.head==:macrocall && expression.args[1]==Symbol("@testset") && break
    Core.eval(Main,expression)
end
red_failure=false
for expression in expressions
    if expression isa Expr && expression.head==:macrocall && length(expression.args)>=3 &&
            expression.args[3]=="Large gather views preserve repeated-index particle stores"
        try
            Core.eval(Main,expression)
        catch error
            error isa Test.TestSetException || rethrow()
            global red_failure=true
        end
    end
end
red_failure || error("the repeated-index red control did not expose its defect")
println("REPEATED-INDEX RED CONTROL FAILED AS EXPECTED")
flush(stdout)
include("/tmp/octopus-small-line-perf-probe-long.jl")
