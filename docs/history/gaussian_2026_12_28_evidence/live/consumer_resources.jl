# Optional CUDA diagnostics, invoked after the timed study in the same session:
# julia --project=. -t4 -e 'include("consumers.jl"); include("consumer_resources.jl")' cuda /path/to/candidate.jl
# The hooks are process-local. Nothing after them contributes to timings.
cfg.cuda || error("The resource pass requires the CUDA study.")
for M in arms
    Base.include(M.O,joinpath(@__DIR__,"consumer_resource_hook.jl"))
end
function inspect_kernels()
    for regime in (:near,:flat)
        data=Standard.initial(regime)
        for (arm,M) in pairs(arms), kind in (:gaussian,:hybrid)
            (;task,pair)=M.setup(kind,data,false)
            empty!(M.O.u3_launch_records)
            M.O.execute!(task,pair...;turns=1)
            M.C.synchronize()
            records=M.O.u3_launch_records
            @assert !isempty(records)
            lanes=sum(r.lanes for r in records)
            @assert lanes==(kind===:gaussian ? 2 : 4)*cfg.n*cfg.nslices
            @assert all(r -> r.threads%32==0,records)
            println("kick resources ",(;arm,regime,kind,launches=length(records),lanes,
                  selected=sum(r.selected for r in records),
                  warps=sum(r.warps for r in records),mixed=sum(r.mixed for r in records),
                  launch_shapes=unique((r.threads,r.blocks) for r in records),
                  resource=unique(r.resource for r in records)))
            flush(stdout)
        end
    end
end
inspect_kernels()
