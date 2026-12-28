# U2. Matched weak-strong launch, illumination and ordering controls.
# From the repository root:
# julia -t4 --project=. probe.jl cpu|cuda N repeats turns 32|64|both candidate.jl [all|survey|ring]
# The candidate file supplies campaign_response(kbb,s1,s2,x,y,standard)
# and campaign_inside(v,eta,x,y). Logs go to stdout. No source edits.
#
# Survey rows use the 275 GeV survey input and its explicit flat-crossing
# strength, 7 slices and offsets. Factorial controls change only the IP
# aspect ratio, crossing angle and input order. "round" is round at the IP,
# with the SAME beta pair as flat. Ring rows use BBSCL W's physical scales,
# both boosts and Linear6D. The round control changes only sigma_y.
# A sample starts from the same copied six arrays, restoring outside timing.
# Each isolated ring pass launches a boost, the real Gaussian kernel, then
# reverse boost + map. Fusion uses the existing wrapped-beam device view
# directly as a probe on CUDA, and existing fused luminous route on CPU.
# No public CUDA fused-option support is implied.
#
# Record all timing samples. Do not rank an apparent gain smaller than
# the larger arm's max-min spread. The isolated/fused check uses G on
# these runs. CPU luminosity must be identical, device luminosity within
# 64 eps relative in this short window. No particle may be lost.
using Octopus, Statistics, SHA
const O = Octopus
const CU = O.CUDA
length(ARGS) in (6,7) || error("need backend, N, repeats, turns, precision, candidate, [arm]")
const GPU = Dict("cpu"=>false,"cuda"=>true)[ARGS[1]]
const N, REPS, TURNS = parse.(Int, ARGS[2:4])
const TYPES = Dict("32"=>(Float32,), "64"=>(Float64,), "both"=>(Float64,Float32))[ARGS[5]]
const MODE = length(ARGS)==7 ? Symbol(ARGS[7]) : :all
@assert N>0 && REPS>0 && TURNS>0 && MODE in (:all,:ring,:survey)
GPU && !CU.functional() && error("cuda requested, no device")
include(abspath(ARGS[6]))
const THREADS=256
const BLOCKS=O._cuda_coverage_blocks(N,THREADS)
const POLICY = GPU ? CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=THREADS,blocks=BLOCKS)) :
    CPUThreadsExecutionPolicy(threads=Threads.nthreads())
const SEED=123456789
const NS=7
sync() = GPU && CU.synchronize()
host(rep) = Phase6DRep(map(Array, coordinate_arrays(rep))...)
copyrep(rep) = Phase6DRep(map(copy, coordinate_arrays(rep))...)
todev(rep) = GPU ? Phase6DRep(map(CU.CuArray, coordinate_arrays(rep))...) : copyrep(rep)
function restore!(rep, base)
    foreach(copyto!, coordinate_arrays(rep), coordinate_arrays(base))
    sync()
    nothing
end
function digest(arrays)
    s=SHA.SHA2_256_CTX()
    for a in arrays
        SHA.update!(s,reinterpret(UInt8,a))
    end
    bytes2hex(SHA.digest!(s))
end
digest(rep::Phase6DRep)=digest(coordinate_arrays(rep))

# Scratch-only specialization. Reuse the production uncoupled branches
# verbatim except the field call. Routing by a new tag keeps both arms
# compiled side by side, with no hot swapping of methods between samples.
@inline function eval_axes(standard, kbb, sx, sy, x, y)
    if sx >= sy
        kx,ky,hx,hy,_=campaign_response(kbb,sx,sy,x,y,standard)
    else
        ky,kx,hy,hx,_=campaign_response(kbb,sy,sx,y,x,standard)
    end
    kx,ky,hx,hy
end
@inline function O._cp_covariance_kick(m::O.StrongTransverseMoments{T,:u2},kbb,
        s,xx,yy,x,px,y,py,z,pz) where T
    a,_,d,au,_,du=O._transport_transverse_moments(m,s)
    (a<=0 || d<=0) && return x,px,y,py,z,pz,zero(x)
    sx,sy=sqrt(a),sqrt(d)
    kx,ky,hx,hy=eval_axes(O._gaussian_beambeam_kick_response_principal,kbb,sx,sy,xx,yy)
    rho=exp(-T(0.5)*(xx*xx/(sx*sx)+yy*yy/(sy*sy)))
    x,px+kx*kbb,y,py+ky*kbb,z,pz+T(0.25)*(hx*au+hy*du),rho/T(O.TWOPI)/sx/sy
end
@inline function O._cuda_cp_covariance_kick(m::O.StrongTransverseMoments{T,:u2},kbb,
        s,xx,yy,x,px,y,py,z,pz) where T
    a,_,d,au,_,du=O._transport_transverse_moments(m,s)
    (a<=0 || d<=0) && return x,px,y,py,z,pz,zero(x)
    sx,sy=sqrt(a),sqrt(d)
    kx,ky,hx,hy=eval_axes(O._cuda_gaussian_beambeam_kick_response_principal,kbb,sx,sy,xx,yy)
    rho=exp(-T(0.5)*(xx*xx/a+yy*yy/d))
    x,px+kbb*kx,y,py+kbb*ky,z,pz+T(0.25)*(hx*au+hy*du),rho/(T(O.TWOPI)*sx*sy)
end
function alternate(g::O.GaussianStrongBeam{M,T,P,D,A}) where {M,T,P,D,A}
    t=g.thin
    @assert O._xy_uncoupled(t.moments)
    m=O._moment_tag(t.moments,Val(:u2))
    b=O.ThinStrongBeam(t.method,m,t.kbb,t.klum,t.xo,t.yo,t.zo,t.pxo,t.pyo,t.pzo,
                       t.ppxo,t.ppyo,t.ppzo,t.virtual_drift,t.last_luminosity)
    O.GaussianStrongBeam{M,T,typeof(m),D,A}(g.method,g.ns,copy(g.slice_center),copy(g.slice_weight),
        copy(g.slice_hoffset),copy(g.slice_voffset),copy(g.slice_pxoffset),copy(g.slice_pyoffset),
        b,g.last_luminosity)
end

function fixture(::Type{T},ring,flat,cross) where T
    beta=ring ? (0.8,0.072,0.06/6.6e-4) : (10.0,10.0,90.0)
    emit=ring ? ((95e-6)^2/0.8,(8.5e-6)^2/0.072,0.06*6.6e-4) :
                (1e-8,1e-8,0.06*6.6e-4)
    optics=LinearOptics(;beta)
    set_global_rng!(seed=SEED,method=:philox)
    beam=Beam(N,CPUThreadsExecutionPolicy(),T; optics,emit,cutoff=5.0,rng_id=ring ? 1 : 99,
              charge=1.0,mc2=PMASS_EV,E0=275e9,npart=ring ? 0.6881e11 : 1e11)
    kbb,klum=ring ? O._derived_strong_beam_scales(-1.0,1.7203e11,T,"W",O._strong_beam_factors(beam)) :
                    (T(2e-9),T(1))
    sx=ring ? 95e-6 : 3.16e-4
    sy=flat ? (ring ? 8.5e-6 : 3.16e-5) : sx
    phi=cross ? 0.0125 : 0.0
    spec=GaussianStrongBeamSpec{T}(;kbb,klum,beta=ring ? (0.55,0.056) : (10.0,1.0),
        sigma=(sx,sy), angle=(ring ? 0.0 : phi,0.0,0.0), virtual_drift=:hirata,
        ns=NS,sigz=ring ? 0.007 : 0.06,slice_method=ring ? :equal_area : :sqrt_density)
    specs=ring ? (LorentzBoostSpec{T}(phi), spec, RevLorentzBoostSpec{T}(phi),
                Linear6DSpec{T}(optics,optics;dmu=2pi.*(0.228,0.210,-0.01))) : (spec,)
    beam.rep,specs
end

# Sort by increasing transverse radius entering the first strong beam.
# Only the permutation changes. Count first-slice branch masks in host
# arithmetic as an input diagnostic, not a hardware divergence counter.
function ordering(rep,ops,ring,sorted)
    g=ops[ring ? 2 : 1]
    t=g.thin
    @assert g.ns==NS && !O._has_slice_angles(g)
    radius=Vector{Float64}(undef,N)
    inside=falses(N)
    for i in 1:N
        c=ring ? ops[1](rep[i]...) : rep[i]
        x,px,y,py,z,pz,s=O._forward_virtual_drift(t.virtual_drift,c...,t.zo+g.slice_center[end])
        x=x-t.xo+t.pxo*s
        y=y-t.yo+t.pyo*s
        a,_,d,_,_,_=O._transport_transverse_moments(t.moments,s)
        ax,ay=sqrt(a),sqrt(d)
        v=(ax*ax+ay*ay)/2
        eta=abs(ax*ax-ay*ay)/(2v)
        radius[i]=(x*x+y*y)/v
        inside[i]=campaign_inside(v,eta,x,y)
    end
    p=sorted ? sortperm(radius) : (1:N)
    masks=inside[p]
    mixed=count(1:32:N) do i
        span=@view masks[i:min(i+31,N)]
        any(span) && !all(span)
    end
    initial=Phase6DRep(map(x->x[p],coordinate_arrays(rep))...)
    (;initial,inside=count(inside),mixed,warps=cld(N,32))
end

function prepare(specs,base,candidate,fused)
    ops=map(compile_runtime,specs)
    ring=length(ops)>1
    idx=ring ? 2 : 1
    candidate && (ops=Base.setindex(ops,alternate(ops[idx]),idx))
    g=ops[idx]
    T=eltype(base.x)
    @assert eltype(g.slice_center) === T && typeof(g.thin.kbb) === T
    @assert (g.thin.moments isa O.StrongTransverseMoments{T,:u2}) == candidate
    line=O.CompositeLine(ops)
    beams=O._strong_beams_of(ops)
    @assert only(beams) === g
    rep=copyrep(base)
    policy=O._resolve_execution_policy(POLICY,rep)
    (;ops,line,beams,g,rep,policy,candidate,fused,ring)
end

@inline function pass!(arm,ctx)
    r,ops,pol=arm.rep,arm.ops,arm.policy
    if arm.fused
        if GPU
            O._track_cuda_wrapped_strong_beam!(r,arm.line,pol,ctx,nothing)
        else
            O._track_fused_luminous!(r,ops,arm.beams,pol,ctx)
        end
    elseif !arm.ring
        # The isolated task segment's luminous track! route on both backends.
        track!(r,arm.g,1,pol)
    elseif GPU
        track!(r,ops,1,pol,ctx)
    else
        track!(r,(ops[1],),1,pol,ctx)
        track!(r,arm.g,1,pol)
        track!(r,(ops[3],ops[4]),1,pol,ctx)
    end
    nothing
end
function run!(arm,out)
    O._with_execution_policy(arm.policy) do
        ctx=TrackingContext()
        for i in eachindex(out)
            pass!(arm,O.with_turn(ctx,Int64(i-1)))
            out[i]=arm.g.last_luminosity
        end
        sync()
    end
end


function audit_pass!(a,base)
    restore!(a.rep,base)
    a.g.last_luminosity=-one(eltype(a.rep.x))
    out=zeros(eltype(a.rep.x),1)
    audit=with_execution_audit() do
        run!(a,out)
    end
    @assert isfinite(only(out)) && only(out)>0 && only(out)===a.g.last_luminosity
    if GPU
        rc=filter(r -> r.consumer in (:cuda_weak_strong_launch,:cuda_fused_launch),
                  execution_receipts(audit))
        @assert all(r -> r.values.threads==THREADS && r.values.blocks==BLOCKS &&
                         r.values.stream===:default && get(r.values,:segments,1)==1,rc)
        @assert length(rc)==(a.ring && !a.fused ? 3 : 1)
        weak=only(filter(r -> r.consumer===:cuda_weak_strong_launch,rc))
        @assert weak.values.element===(a.fused ? :wrapped : :gaussian)
        if a.fused
            @assert weak.values.wrapper===:CompositeLine && weak.values.strong_beams==1
        end
        return length(rc)
    end
    0
end

# Pure device control. The executable's scalar reduction, uploads per
# turn and host dispatch are included in wall samples below, not here.
function kernel_set(a)
    ctx=TrackingContext()
    if a.fused
        k,bs,ls,view,mask=O._cuda_wrapped_strong_beam_kernel(a.rep,a.line,ctx)
        @assert only(bs)===a.g
        return ((k,(a.rep,ls,view,mask,ctx)),)
    end
    k,args,ws=O._cuda_strong_beam_kernel(a.rep,a.g,1)
    O._refresh_gaussian_slice_buffers!(ws,a.g)
    a.ring || return ((k,args),)
    segment(ops)=begin
        segment_args=(a.rep,ops,1,ctx)
        kernel=CU.@cuda launch=false O.cuda_track_kernel!(segment_args...)
        (kernel,segment_args)
    end
    (segment((a.ops[1],)),(k,args),segment((a.ops[3],a.ops[4])))
end
@inline function launchall!(ks)
    foreach(ks) do (kernel,args)
        kernel(args...;threads=THREADS,blocks=BLOCKS)
    end
end
function device_time(ks,turns)
    CU.@elapsed begin
        for _=1:turns
            launchall!(ks)
        end
    end
end

# Static ptxas spill reports as in profiling/gpu_element_survey.jl.
function spills(io)
    modlist=split(String(take!(io)),r"(?m)^(?=// PTX CompilerJob of MethodInstance for )")
    jll=only(m for m in Base.loaded_modules_array() if nameof(m)===:CUDA_Compiler_jll)
    ptxas=Base.invokelatest(getfield(jll,:get_ptxas_path))
    arch="sm_"*join(split(string(CU.capability(CU.device())),'.')[1:2])
    for p in modlist
        header=first(split(p,'\n';limit=2))
        occursin(r"cuda_track_\w*kernel",header) || continue
        mktempdir() do path
            f=joinpath(path,"kernel.ptx")
            write(f,p)
            log=IOBuffer()
            run(pipeline(`$ptxas -v -O3 --gpu-name $arch $f -o $path/kernel.cubin`;
                         stdout=log,stderr=log))
            summary=String(take!(log))
            total(re)=sum((parse(Int,m.captures[1]) for m in eachmatch(re,summary));init=0)
            println("# compile ",first(header,135)," stores_B=",total(r"(\d+) bytes spill stores"),
                " loads_B=",total(r"(\d+) bytes spill loads"))
        end
    end
end

function instrument!(a,base,name)
    io=IOBuffer()
    count=if GPU
        n=Ref(0)
        CU.@device_code_ptx io=io dump_module=true n[]=audit_pass!(a,base)
        spills(io)
        n[]
    else
        audit_pass!(a,base)
    end
    ks=GPU ? kernel_set(a) : ()
    @assert length(ks)==count
    if GPU
        println("# kernel ",name," launches=",count," t=",THREADS," b=",BLOCKS,
            " reg/occupancy/local_B=",join((string(CU.registers(k),"/",CU.occupancy(k.fun,THREADS),
             "/",CU.memory(k).local) for (k,_) in ks),","))
    end
    ks
end

function sample!(a,base,ks,out)
    restore!(a.rep,base)
    a.g.last_luminosity=-one(eltype(a.rep.x))
    sample=@timed run!(a,out)
    @assert all(l -> isfinite(l) && l>0,out) && out[end]===a.g.last_luminosity
    result=host(a.rep)
    @assert count_dead(result)==0
    device_s=if GPU
        restore!(a.rep,base)
        d=device_time(ks,length(out))
        @assert digest(host(a.rep))==digest(result)
        d
    else
        NaN
    end
    (;wall_s=sample.time,bytes=sample.bytes,device_s,result,lum=copy(out))
end

function task_control(specs,initial,route,turns)
    observer=ScheduledObserver(MomentObserver(;name="scheduled"),EveryNSteps(start=0,step=2))
    artifact=RunArtifact(;storage=:memory,capacity=2)
    task=TrackingTask((specs...,observer);policy=POLICY,artifact,luminosity_tracking=route)
    rep=todev(initial)
    audit=with_execution_audit() do
        execute!(task,rep;turns)
        sync()
    end
    r=only(filter(r -> r.consumer===:tracking_luminosity_route,execution_receipts(audit)))
    @assert r.values.luminosity_tracking===route && r.values.beams==1
    out=TaskOutput(artifact)
    series=read(out,:luminosity;name="strong_beam_1")
    moments=read(out,:moments;name="scheduled")
    @assert moments.turn==collect(0:2:turns-1)
    @assert series.turn==collect(0:turns-1)
    g=only(O._strong_beams_of(O._physics_line(O._runtime_entries(task,rep))))
    @assert series.value[end]==Float64(g.last_luminosity)
    println("# task route=",r.values.luminosity_tracking," output_turns=",series.turn,
            " moment_turns=",moments.turn," last_lum=",g.last_luminosity)
    (;result=host(rep),lum=series.value)
end

function compare!(a,base,x,y,turns,what)
    T=eltype(base.x)
    lumi=maximum(abs.(Float64.(y.lum)./Float64.(x.lum).-1))
    same=digest(x.result)==digest(y.result)
    @assert GPU ? lumi<=64eps(T) : x.lum==y.lum
    @assert GPU || same
    dd=ntuple(k->maximum(abs.(coordinate_arrays(y.result)[k].-coordinate_arrays(x.result)[k])),6)
    println("# ",what," same_digest=",same," lum_rel=",lumi," abs_diff_6=",join(dd,","))
    if !same
        function step(rep)
            twin=merge(a,(;rep=todev(rep)))
            run!(twin,zeros(T,turns))
            host(twin.rep)
        end
        g=O._rounding_g(O._element_boundary_plan(a.ops),base,x.result,y.result,step;turns,label=what)
        println("# ",what," G=",g.summary," judged=",g.judged," violations=",g.violations)
        @assert g.judged && isempty(g.violations)
    end
end

# Independent output control. Toggle luminosity without touching the
# force, observe an unchanged SHA and the positive-row selection, then
# restore the original coefficient and check the same live owner's state.
function toggle!(a,base,ref,turns)
    T=eltype(base.x)
    k0=a.g.thin.klum
    out=fill(T(NaN),turns)
    a.g.thin.klum=zero(T)
    restore!(a.rep,base)
    run!(a,out)
    @assert all(iszero,out) && iszero(a.g.last_luminosity)
    @assert digest(host(a.rep))==digest(ref.result)
    a.g.thin.klum=k0
    restore!(a.rep,base)
    run!(a,out)
    @assert out==ref.lum && out[end]===a.g.last_luminosity
    println("# klum off/on candidate=",a.candidate," fused=",a.fused,
            " same_coords=true zeros=",turns," restored=",a.g.last_luminosity)
end

function group(::Type{T},ring,flat,cross,sorted) where T
    turns=ring ? TURNS : 1
    input,specs=fixture(T,ring,flat,cross)
    cfg=ordering(input,map(compile_runtime,specs),ring,sorted)
    base=todev(cfg.initial)
    case=join((ring ? "W" : "survey",flat ? "flat" : "round",cross ? "cross" : "head",
               sorted ? "sorted" : "mixed",T),"/")
    println("# case ",case," input=",digest(cfg.initial)," first_slice_inside=",cfg.inside,
            "/",N," first_slice_mixed_warps=",cfg.mixed,"/",cfg.warps)
    keys=[(alt,fused) for alt in (false,true) for fused in (ring ? (false,true) : (false,))]
    arms=Dict(k=>prepare(specs,base,k...) for k in keys)
    @assert allunique([objectid(a.g) for a in values(arms)])
    io=Dict(k=>zeros(T,turns) for k in keys)
    reference=Dict{Tuple{Bool,Bool},Any}()
    kernels=Dict{Tuple{Bool,Bool},Any}()
    measures=Dict(k=>Tuple{Float64,Int,Float64}[] for k in keys)
    for k in keys
        a=arms[k]
        cold=@elapsed kernels[k]=instrument!(a,base,k)
        firstpass=sample!(a,base,kernels[k],io[k])
        secondpass=sample!(a,base,kernels[k],io[k])
        @assert firstpass.lum==secondpass.lum && digest(firstpass.result)==digest(secondpass.result)
        reference[k]=firstpass
        println("# control ",k," cold_s=",cold," kbb=",a.g.thin.kbb," klum=",a.g.thin.klum,
                " slices=",a.g.ns," digest=",digest(firstpass.result)," lost=",count_dead(firstpass.result),
                " lum=",join(firstpass.lum,","))
    end
    if ring
        for alt in (false,true)
            compare!(arms[(alt,false)],cfg.initial,reference[(alt,false)],reference[(alt,true)],
                     turns,"isolated/fused alt=$alt")
        end
        if !sorted && flat
            for fused in (GPU ? (false,) : (false,true))
                task=task_control(specs,cfg.initial,fused ? :fused : :isolated,turns)
                compare!(arms[(false,fused)],cfg.initial,reference[(false,fused)],task,turns,"task fused=$fused")
            end
            for k in keys
                toggle!(arms[k],base,reference[k],turns)
            end
        end
    end
    flush(stdout)
    return map(keys) do k
        ref=reference[k]
        (;arm=arms[k],base,ks=kernels[k],out=io[k],case,k,turns,
          digest=digest(ref.result),lum=ref.lum,measures=measures[k])
    end
end

# Rotate the field/path arms and reverse the fixture order each round
# to avoid a monotonic drift between the crossing and head-on controls.
function run_rounds(groups)
    for rep in 1:REPS
        for group in (isodd(rep) ? groups : reverse(groups))
            for x in circshift(group,1-rep)
                q=sample!(x.arm,x.base,x.ks,x.out)
                @assert digest(q.result)==x.digest && q.lum==x.lum
                push!(x.measures,(q.wall_s,q.bytes,q.device_s))
            end
        end
    end
    for group in groups, x in group
        (;case,k,turns,measures)=x
        t=getindex.(measures,1).*(1e9/(N*turns))
        b=getindex.(measures,2)
        d=getindex.(measures,3).*(1e9/(N*turns))
        println(join((case,k[1] ? "candidate" : "standard",k[2] ? "fused" : "isolated",
                  N,turns,median(t),median(d),median(b),join(t,","),join(d,","),join(b,",")),'\t'))
    end
    flush(stdout)
end

println("# Julia ",VERSION," N=",N," seed=",SEED," threads=",Threads.nthreads(),
        " backend=",ARGS[1]," reps=",REPS," turns=",TURNS," warmup=2",
        " candidate_sha256=",bytes2hex(sha256(read(ARGS[6]))))
GPU && println("# device ",CU.name(CU.device())," stream=default threads=",THREADS," blocks=",BLOCKS)
println("case\teval\tpath\tn\tturns\twall_ns_particle_turn\tdevice_ns_particle_turn\thost_bytes\twall_samples\tdevice_samples\tbytes_samples")
for T in TYPES
    if MODE!==:survey
        run_rounds([group(T,true,flat,true,sorted)
                  for flat in (true,false) for sorted in (false,true)])
    end
    if MODE!==:ring
        run_rounds([group(T,false,flat,cross,sorted)
                  for sorted in (false,true) for flat in (true,false) for cross in (true,false)])
    end
end
println("# U2 completed")
