using Octopus
function gather(n)
    ids=collect(1:n)
    fresh()=view(zeros(n),ids)
    m=compile_runtime(MarkerSpec())
    ops=(compile_runtime(HKickerSpec(hkick=2.0^-20)),ntuple(_->m,Octopus._HOST_FUSION_LIMIT)...)
    for workers in (1,4,4)
        shared=zeros(1)
        rep=Phase6DRep(fresh(),view(shared,ones(Int,n)),ntuple(_->fresh(),4)...)
        audit=with_execution_audit(()->track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=workers),context=TrackingContext()))
        @show workers shared[1] n*2.0^-20
        println([r.values for r in execution_receipts(audit) if r.consumer===:cpu_tracking_plan])
    end
end
gather(2048)
