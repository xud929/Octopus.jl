# Original repeat.jl point. Each task owns its cache. Time complete turns
# with no artifact, use separate memory-artifact runs to read luminosity.
using Octopus, Statistics, SHA
import CUDA
const dir = "docs/history/float32_solver_on_float64_beams_2026_12_24_evidence"
include_string(Main,first(split(read(joinpath(dir,"probe.jl"),String),"println(\"== time per turn")))
const N=1_000_000
const SPAN=5
const PREP=10
function context(T,art=nothing)
    s=PICPoissonSolver{T}(;slicing=slicing(15),grid=(128,128),longitudinal_kick=true)
    ip=StrongStrongCollision(:ip;poisson_solver=s)
    task=StrongStrongTask((ip,),(ip,);policy=pol,artifact=art,
                          diagnostics=StrongStrongDiagnostics(record_turn_times=true))
    bs=(beam(ele,N,Float64,1),beam(pro,N,Float64,2))
    @assert all(b->length(b.rep)==N && eltype(b.rep.x)===Float64,bs)
    return (;task,bs,s)
end
snap(bs)=map(b->map(Array,coordinate_arrays(b)),bs)
digest(coords)=map(a->bytes2hex(sha256(reinterpret(UInt8,vcat(a...)))),coords)
function audit(T)
    art=RunArtifact(;storage=:memory)
    (;bs,s,task)=context(T,art)
    println("initial ",T," ",digest(snap(bs)))
    nt=PREP+SPAN
    rs=execution_receipts(with_execution_audit(()->execute!(task,bs...;turns=nt)))
    function valuesof(key)
        hit=[r for r in rs if r.consumer===key]
        @assert length(hit)==nt && all(r->r.backend===CUDABackend,hit)
        println(key," ",first(hit).values)
        getproperty.(hit,:values)
    end
    hits=valuesof(:strong_strong_collision)
    @assert [r.turn for r in hits]==0:nt-1
    @assert all(h->h.numeric_type===T && h.beam_type===Float64 && h.slice_ordered,hits)
    @assert all(r->r.configuration==solver_configuration(s),valuesof(:solver_runtime))
    @assert all(r->r.pairs==225 && r.batches==29,valuesof(:pic_pair_schedule))
    @assert all(r->r.batch_mode===:wavefront && !r.detailed_timing,valuesof(:cuda_pic_algorithm))
    lum=read(TaskOutput(art),:luminosity;name="ip")
    @assert lum.turn==0:nt-1 && all(>(0),lum.value) && all(isfinite,lum.value)
    state=snap(bs)
    @assert all(b->count_dead(b)==0,bs)
    println("lum ",T," ",lum.value," digest ",digest(state))
    flush(stdout)
    (;state,lum=lum.value)
end
function compare(tag,x,y)
    d=map(x,y) do left,right
        map((a,b)->(maximum(abs,a.-b),sqrt(sum(abs2,a.-b)/sum(abs2,b))),left,right)
    end
    @assert all(z->all(p->all(isfinite,p),z),d)
    println("comparison ",tag," (max absolute, relative rms) ",d)
end
function merged(starts,stops)
    out=Tuple{Float64,Float64}[]
    for i in sortperm(starts)
        a,b=starts[i],stops[i]
        @assert b>=a
        if isempty(out) || a>out[end][2]
            push!(out,(a,b))
        else
            out[end]=(out[end][1],max(b,out[end][2]))
        end
    end
    out
end
function overlap(spans,host)
    j=1
    value=0.0
    for (a,b) in spans
        while j<=length(host) && host[j][2]<=a; j+=1; end
        k=j
        while k<=length(host) && host[k][1]<b
            value+=max(0,min(b,host[k][2])-max(a,host[k][1]))
            k+=1
        end
    end
    value
end
function summarize(p)
    h,d=p.host,p.device
    @assert !isempty(h.start) && !isempty(d.start)
    device=merged(d.start,d.stop)
    host=merged(h.start,h.stop)
    gaps=[(device[i][2],device[i+1][1]) for i=1:length(device)-1]
    sumspan(x)=sum(b-a for (a,b) in x;init=0.0)
    span=last(device)[2]-first(device)[1]
    @assert isapprox(span,sumspan(device)+sumspan(gaps);rtol=1e-9)
    api=overlap(gaps,host)
    scale=1000/SPAN
    println("profile ms/turn ",(;span=span*scale,busy=sumspan(device)*scale,
            idle=sumspan(gaps)*scale,host_cuda_in_idle=api*scale,
            nonapi_in_idle=(sumspan(gaps)-api)*scale,ngaps=length(gaps),nops=length(d.start),
            nhost=length(h.start),duration_quantiles_us=quantile([1e6*(b-a) for (a,b) in gaps],[.5,.95,.99,1.])))
    # Exclusive by next device operation, independent of API overlap.
    labels=Dict(d.start[i]=>first(replace(string(d.name[i]),r"^julia_|_\d+$"=>""),72) for i in eachindex(d.start))
    totals=Dict{String,Tuple{Int,Float64,Float64}}()
    for (a,b) in gaps
        key=labels[b]
        count,t,worst=get(totals,key,(0,0.,0.))
        totals[key]=(count+1,t+(b-a)*scale,max(worst,1e6*(b-a)))
    end
    for (k,v) in first(sort(collect(totals);by=x->-last(x)[2]),12)
        println("before (count,ms/turn,max_us) ",v," ",k)
    end
    for name in unique(h.name)
        ix=findall(isequal(name),h.name)
        t=overlap(gaps,merged(h.start[ix],h.stop[ix]))*scale
        t>0.01 && println("host API overlap ms/turn ",name," ",t," count ",length(ix))
    end
end
function clockrun(T,i)
    (;task,bs)=context(T)
    a=@timed execute!(task,bs...;turns=60)
    tt=turn_timings(task)
    @assert length(tt)==60 && all(b->count_dead(b)==0,bs)
    println("clock ",(T,i,a.time,a.bytes,a.gctime,a.compile_time,median(tt[20:end])), " ",digest(snap(bs))," ",tt)
    flush(stdout)
end
function diagnostic(trace,i,reference)
    (;task,bs)=context(Float32)
    execute!(task,bs...;turns=PREP)
    step()=execute!(task,bs...;turns=SPAN)
    if trace
        p=CUDA.@profile step()
        summarize(p)
    else
        c=@timed step()
        println("no trace ",(i,c.time,c.bytes,c.gctime,c.compile_time))
    end
    @assert length(turn_timings(task))==SPAN
    x=snap(bs)
    println("window ",(trace,i)," ",turn_timings(task)," ",digest(x))
    compare("audit -> window",x,reference)
    flush(stdout)
end
function run()
    set_global_rng!(seed=123456789,method=:philox)
    println(pathof(O)," ",VERSION," ",Threads.nthreads()," ",CUDA.name(CUDA.device()))
    @assert merged([0.,2.,1.],[1.,4.,3.])==[(0.,4.)]
    @assert overlap([(0.,1.),(3.,4.)],[(.5,3.5)])==1.
    a,b,c=audit(Float32),audit(Float64),audit(Float32)
    for (name,other) in (("repeat",c),("Float64",b))
        compare(name,a.state,other.state)
        println(name," lum rel ",maximum(abs,(a.lum.-other.lum)./other.lum))
    end
    for i=1:5, T in (isodd(i) ? (Float32,Float64) : (Float64,Float32))
        clockrun(T,i)
    end
    for i=1:4, trace in (isodd(i) ? (false,true) : (true,false))
        diagnostic(trace,i,a.state)
    end
end
run()
