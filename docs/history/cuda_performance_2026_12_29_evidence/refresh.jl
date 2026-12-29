# U10-9. Use both rows, separate row filling from complete refresh,
# map application and execute!. Print actual source/plan receipts.
using Octopus, Profile, SHA, Statistics
const O=Octopus
const opts=(beta1=(1.,2.,3.),beta2=(2.,1.5,3.5),alpha1=(.1,-.2,0.),alpha2=(-.3,.1,0.),
            dmu=(.3,.2,.1),eta1=(.01,.002,.003,.004),eta2=(.01,.002,.003,.004),
            zeta1=(.01,.002,.003,.004),zeta2=(.01,.002,.003,.004),
            R1=(.01,.002,.003,.004),R2=(.01,.002,.003,.004))
function optics(T,k)
    kw=NamedTuple{keys(opts)}(Tuple(ntuple(j->begin
        x=opts[a][j]
        k===:all || (a===k && j==1) ? TurnValue([x,x*1.0001];name="$(a)_$j",nominal=x) : x
    end,length(opts[a])) for a in keys(opts)))
    return (Linear6DSpec{T}(;kw...),)
end
function times(label,f,n)
    pair()=(f(0);f(1);nothing)
    sample()=for _ in 1:n; pair(); end
    sample()
    costs=[@timed(sample()) for i in 1:9]
    @assert all(c->iszero(c.compile_time),costs)
    println(join((label,minimum(c.bytes for c in costs)/2n,median(c.time for c in costs)*1e9/2n,
        join((round(Int,c.time*1e9/2n) for c in costs),','),sum(c.gctime for c in costs)),'\t'))
end
function stacks(f)
    Profile.Allocs.clear()
    Profile.Allocs.@profile sample_rate=1 f(0)
    for a in Profile.Allocs.fetch().allocs
        s=[string(v.func,"@",basename(String(v.file)),":",v.line) for v in a.stacktrace if occursin("/src/",String(v.file))]
        println("allocation ",a.size," ",join(first(s,7)," "))
    end
end
function parts(p,r,rep,label)
    O._turn_window!(p,0,2)
    @assert p.buffer.width==0
    full(i)=(O._refresh_plan!(p,r,i,nothing,nothing,rep);nothing)
    times("$label row",i->O._load_turn!(p,i,nothing),1000)
    times("$label refresh",full,500)
    stacks(full)
    O._restore_plan!(p)
end
function probe(T,k,line;ref=nothing)
    label="$T $k"
    policy=CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=0)
    make()=ref===nothing ? Phase6DRep(ntuple(i->T[sin(j+i)*1e-6 for j=1:16],6)...) :
         Beam(16,policy,T;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-6),rng_id=123)
    t=TrackingTask(line;policy,loss_report=false,reference_program=ref,record_turn_times=true)
    b=make()
    rs=execution_receipts(with_execution_audit(()->execute!(t,b;turns=2,start_turn=0)))
    a=only(r for r in rs if r.consumer===:turn_values).values
    @assert a.active && a.lookahead==0 && a.fills==2 && a.turns==2 && length(turn_timings(t))==2
    @assert any(r->r.consumer===:cpu_logical_workers && r.values.workers==1,rs)
    d=bytes2hex(sha256(reinterpret(UInt8,vcat(coordinate_arrays(b)...))))
    println("receipt ",label," ",(a.fills,a.lookahead,a.sources,a.fields,a.realisers,a.reference_program)," ",d)
    if ref===nothing
        @assert a.sources==(k===:all ? sum(length,opts) : 1)
    end
    rep=ref===nothing ? b : b.rep
    ref===nothing || O._prepare_ramp!(t.turn_streams,1,O._turn_plan(t),rep,0,2)
    parts(O._turn_plan(t),ref,rep,label)
    beams=[make() for i=0:10]
    costs=map(beams) do beam
        c=@timed execute!(t,beam;turns=2,start_turn=0)
        @assert bytes2hex(sha256(reinterpret(UInt8,vcat(coordinate_arrays(beam)...))))==d
        (c.time,c.bytes,c.gctime,c.compile_time,copy(turn_timings(t)))
    end
    println("windows ",label," ",costs[3:end])
    flush(stdout)
end
println("source=",pathof(O)," Julia=",VERSION," threads=",Threads.nthreads())
if "optics" in ARGS
    for T in (Float64,Float32), k in (:all,keys(opts)...)
        probe(T,k,optics(T,k))
    end
end
if "ring" in ARGS
    @knob perf8.E = TurnProgram([2.5e9,2.5001e9,2.5002e9,2.5003e9])
    ref=ReferenceParticle(:proton;E0=@knob_expr(perf8.E))
    for T in (Float64,Float32)
        rf=ThinRFCavitySpec{T}(;harmon=1,voltage=2e5,reference=ref)
        probe(T,:rf,(DriftSpec{T}(L=100.),rf);ref)
        station=ThinAcceleratingCavitySpec{T}(1.3e9;voltage=5e4)
        probe(T,:stations,(station,DriftSpec{T}(L=2.),station);ref)
    end
end
