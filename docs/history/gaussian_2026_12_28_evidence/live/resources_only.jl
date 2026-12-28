# Same configuration and module setup as consumers.jl, with both executions
# explicitly skipped. The measurement here is one live CUDA turn per case.
# julia --project=. -t4 resources_only.jl cuda path/to/candidate.jl
const omitted=Set{Symbol}()
function skip_executions(ex)
    if ex==:(main()) || ex==:(verify_addback(arms))
        push!(omitted,ex.args[1])
        return nothing
    end
    ex
end
Base.include(skip_executions,Main,joinpath(@__DIR__,"consumers.jl"))
@assert omitted==Set([:main,:verify_addback])
include("consumer_resources.jl")
