using Octopus, TOML
const REPO = "/cfs/ad/dxu/Library/Julia/Octopus"
function metrics(f,n)
    for _ in 1:20; f(); end
    GC.gc()
    run=@timed for _ in 1:n; f(); end
    return (seconds=run.time,bytes=run.bytes,bytes_per_call=run.bytes/n,seconds_per_call=run.time/n)
end
function setup()
    line=BeamLine("hot_small",QuadrupoleSpec(L=.1,k1=.7),DriftSpec(L=.2),
        QuadrupoleSpec(L=.1,k1=-.7),DriftSpec(L=.2))
    ops=compile_runtime(line).ops
    rep=Phase6DRep(ntuple(_->zeros(1),6)...)
    task=TrackingTask(line;policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false)
    ctx=TrackingContext(turn=0,seed=54)
    resolved=Octopus.ResolvedCPUExecutionPolicy(1)
    return (admitted=()->Octopus._track_admitted!(rep,ops,1,resolved,ctx),
        track=()->track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=1),context=ctx),
        execute=()->execute!(task,rep;turns=1))
end
function name_of(sig)
    sig.head in (:where,:(::)) && return name_of(sig.args[1])
    return sig isa Expr && sig.head==:call ? sig.args[1] : nothing
end
function restore_originals()
    for (file,names) in (("src/track/phase6d_track.jl",Set((:_track_admitted!,:track!))),
            ("src/tasks/Tasks.jl",Set((:_execute_tracking_window!,:_execute_tracking_task!,:_execute_fast_tracking_turns!))))
        source=read(`git -C $REPO show HEAD:$file`,String)
        for expression in Meta.parseall(source).args
            expression isa Expr && expression.head==:function || continue
            name_of(expression.args[1]) in names || continue
            signature=string(expression.args[1])
            if file=="src/track/phase6d_track.jl"
                occursin("ResolvedCPUExecutionPolicy",signature) || continue
            end
            Core.eval(Octopus,expression)
        end
    end
end
current=setup()
for label in (:admitted,:track,:execute)
    println("CURRENT ",label," ",metrics(getfield(current,label),200_000));flush(stdout)
end
restore_originals()
Base.invokelatest() do
    baseline=setup()
    for label in (:admitted,:track,:execute)
        println("BASELINE ",label," ",metrics(getfield(baseline,label),200_000));flush(stdout)
    end
end
