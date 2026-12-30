# Reuse the registry plan, point, reset and PTXAS tools. From the root,
# set OCTOPUS_SURVEY_OUT for the summary. Pass the scratch directory for PTX.
using Octopus
const survey_file=abspath("profiling/gpu_element_survey.jl")
include_string(Main,first(split(read(survey_file,String),"report_survey(run_survey())")),survey_file)
function rowset()
    rows,excluded=survey_plan()
    coverage_tripwire(rows,excluded)
    filter(r->r.kind in (:patch,:linear6d),rows)
end
function buildarm(label,ops,cut,arch)
    policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=cut ? MaxSegment(elements=4) : :auto))
    t=TrackingTask((PhaseSpaceResetSpec(),ops...);policy,record_turn_times=true,loss_report=true)
    b=survey_beam(SURVEY.n)
    buf=IOBuffer()
    c=@timed CUDA.@device_code_ptx io=buf dump_module=true execute!(t,b;turns=1,start_turn=0)
    CUDA.synchronize()
    modules=track_kernel_modules(String(take!(buf)))
    readings=[analyze_module(m,joinpath(ARGS[1],_slug(label)*string(cut,i)),arch) for (i,m) in enumerate(modules)]
    log=with_execution_audit(()->execute!(t,b;turns=2))
    receipts=[r.values for r in execution_receipts(log) if r.consumer===:cuda_fused_launch]
    @assert length(receipts)==2 && allequal(receipts)
    @assert first(receipts).segments==(cut ? cld(length(ops),4) : 1)
    @assert first(receipts).particles==SURVEY.n && first(receipts).threads==256
    @assert count_dead(b)==0
    fingerprint=coordinate_digest(b)
    println("prepared ",label," cut=",cut," ",(c.time,c.compile_time,c.bytes)," ",first(receipts),
        " new compiled modules ",readings," digest ",fingerprint)
    flush(stdout)
    (;t,b,fingerprint)
end
function compare(label,ops,arch)
    a,b=map(cut->buildarm(label,ops,cut,arch),(false,true))
    states=map(x->map(Array,coordinate_arrays(x.b)),(a,b))
    diff=map((x,y)->maximum(abs,x.-y),states...)
    @assert all(isfinite,diff)
    println("max_abs ",label," ",diff)
    for j=0:7
        for i in (iseven(j) ? (1,2) : (2,1))
            x=(a,b)[i]
            c=@timed execute!(x.t,x.b;turns=10)
            ts=turn_timings(x.t)
            @assert length(ts)==10
            @assert coordinate_digest(x.b)==x.fingerprint
            println(join(("cost",label,j,i,c.time,c.bytes,c.gctime,c.compile_time,median(ts),join(ts,',')),'\t'))
        end
    end
    flush(stdout)
end
function study()
    rows=rowset()
    @assert !isempty(rows) && count(r->r.kind==:linear6d,rows)>=2
    println("source ",pathof(Octopus)," ",VERSION," ",SURVEY)
    println("inputs ",getproperty.(rows,:label))
    SURVEY.backend===:cpu && return
    dir=only(ARGS)
    mkpath(dir)
    arch="sm_"*join(split(string(CUDA.capability(CUDA.device())),'.')[1:2])
    println("device ",CUDA.name(CUDA.device())," ",arch)
    drift=DriftSpec(L=2.)
    compare("matched drift",ntuple(_->drift,16),arch)
    for row in rows
        for mixed in (false,true)
            probes=row.make(mixed ? 8 : 16)
            ops=mixed ? ntuple(i->isodd(i) ? drift : probes[i÷2],16) : probes
            compare(row.label*(mixed ? " with drift" : " alone"),ops,arch)
        end
    end
end
study()
