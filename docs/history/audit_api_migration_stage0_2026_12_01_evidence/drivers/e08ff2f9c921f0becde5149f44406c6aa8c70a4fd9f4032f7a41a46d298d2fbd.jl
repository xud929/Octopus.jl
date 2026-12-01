#=
API migration preservation instrument, frozen initially at 7e0b74a (stage 0).
Run as a PACKAGE so the selected --project determines the source under test:
  julia --project=. --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics out=result/api-preservation
Arguments: backend=cpu|cuda|mpi, threads=1|4, mode=numerics|performance|compilation,
MPI arguments: ranks=2|3, shard=chunk_aligned|balanced.
Performance controls: placement=inherited|pinned, warmup_seconds=0 (minimum two windows),
sample_windows=1 (independently restored execution windows averaged per raw sample).
precision=32|64|both, n=1025, turns=3, repeats=7, case=all|<case-name>, out=<directory>.
No environment switches. MPI requires MPI in the load path and uses unequal
shards; its output is one file per rank, never merged stdout.

The baseline records full initial/final coordinate bytes, reference/population,
absolute turns, compiled operations, actual execution receipts, loss accounting,
artifact luminosity/moments/modulation and raw timing/allocation repetitions.
All four registered solver types must have fixtures (set equality, with a
missing-fixture defect control). Both scale spellings, both output routes,
coupled optics, nonzero canonical dispersion, losses, RF/crab noise and
radiation run through the task entry points. Same-backend deterministic repeat
and split-window controls compare bits. CUDA atomic differences are RECORDED,
not accepted as migration tolerance. Performance preparation is separate from
warm execution, restoring identical state/absolute turns; use fixed NUMA/core
placement and interleaved old/new arms outside this process for comparisons.

GATE-CUDA-ARM: args backend=cuda precision=64 n=129 turns=2 repeats=2 case=ws_derived mode=numerics out=@TMP@ ; verdict "API-PRESERVATION COMPLETE"
=#
using Octopus, SHA, TOML, LinearAlgebra, Statistics
import CUDA

function arguments(args)
    defaults = Dict("backend"=>"cpu", "threads"=>"4", "mode"=>"numerics",
                    "precision"=>"both", "ranks"=>"2", "shard"=>"chunk_aligned", "n"=>"1025", "turns"=>"3",
                    "repeats"=>"7", "case"=>"all", "placement"=>"inherited", "warmup_seconds"=>"0", "sample_windows"=>"1", "out"=>"result/api-preservation")
    provided=Set{String}()
    for arg in args
        pair = split(arg, '='; limit=2)
        length(pair) == 2 && haskey(defaults, pair[1]) || error("unknown argument $(arg)")
        defaults[pair[1]] = pair[2]
        push!(provided,pair[1])
    end
    defaults["backend"] in ("cpu", "cuda", "mpi") || error("invalid backend")
    defaults["mode"] in ("numerics", "performance", "compilation") || error("invalid mode")
    defaults["ranks"] in ("2","3") || error("ranks must be 2 or 3")
    defaults["shard"] in ("chunk_aligned","balanced") || error("invalid shard")
    defaults["precision"] in ("32", "64", "both") || error("invalid precision")
    defaults["backend"]=="cuda" && "threads" in provided && error("threads selects CPU/MPI workers; CUDA uses the fixed 128-thread launch fixture")
    defaults["backend"]!="mpi" && any(k->k in provided,("ranks","shard")) && error("ranks/shard are read only by the MPI fixture")
    defaults["mode"]=="compilation" && any(k->k in provided,("turns","repeats")) && error("turns/repeats are inactive in compilation-only mode")
    defaults["placement"] in ("inherited","pinned") || error("invalid placement")
    warmup=parse(Float64,defaults["warmup_seconds"])
    isfinite(warmup) && warmup>=0 || error("warmup_seconds must be finite and nonnegative")
    defaults["mode"]!="performance" && any(k->k in provided,("placement","warmup_seconds","sample_windows")) && error("placement/warmup_seconds/sample_windows are performance controls")
    for key in ("threads", "n", "turns", "repeats", "sample_windows")
        parse(Int, defaults[key]) > 0 || error("$(key) must be positive")
    end
    defaults
end
const CONFIG = arguments(ARGS)
const GPU = CONFIG["backend"] == "cuda"
const MPI_MODE = CONFIG["backend"] == "mpi"
GPU && (CUDA.functional() || error("CUDA requested but unavailable"))
if MPI_MODE
    @eval using MPI
    MPI.Initialized() || MPI.Init(threadlevel=:funneled)
    Base.get_extension(Octopus, :OctopusMPIExt) === nothing && error("MPI extension absent")
end
const RANK = MPI_MODE ? MPI.Comm_rank(MPI.COMM_WORLD) : 0
const RANKS = MPI_MODE ? MPI.Comm_size(MPI.COMM_WORLD) : 1
const POLICY = GPU ? CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128)) :
    MPI_MODE ? MultiProcessExecutionPolicy(threads=parse(Int,CONFIG["threads"]), ranks=parse(Int,CONFIG["ranks"]), shard=Symbol(CONFIG["shard"])) :
    CPUThreadsExecutionPolicy(threads=parse(Int,CONFIG["threads"]))
const OUT = abspath(CONFIG["out"])
mkpath(OUT)
const SEED = 123456789
function current_affinity()
    Sys.islinux() || error("per-thread affinity measurement requires Linux")
    mask=zeros(UInt8,128)
    result=ccall(:sched_getaffinity,Cint,(Cint,Csize_t,Ptr{UInt8}),0,length(mask),mask)
    result==0 || error("sched_getaffinity failed")
    [cpu for cpu in 0:1023 if mask[cpu÷8+1] & (UInt8(1) << (cpu%8)) != 0]
end
function pin_current_thread(cpu)
    mask=zeros(UInt8,128);mask[cpu÷8+1] |= UInt8(1) << (cpu%8)
    result=ccall(:sched_setaffinity,Cint,(Cint,Csize_t,Ptr{UInt8}),0,length(mask),mask)
    result==0 || error("sched_setaffinity failed")
    observed=current_affinity()
    observed==[cpu] || error("the requested CPU affinity was not consumed")
    (;julia_thread=Threads.threadid(),cpus=observed)
end
function measured_placement()
    Sys.islinux() || return (;mode=:unavailable)
    allowed=current_affinity();ni=Threads.nthreads(:interactive);nd=Threads.nthreads(:default)
    CONFIG["placement"]=="inherited" && return (;mode=:inherited,initial_cpus=allowed,interactive_threads=ni,default_threads=nd)
    ni<=1 || error("pinned measurement supports at most one interactive driver thread")
    length(allowed)>=nd+ni || error("pinned measurement needs a separate allowed CPU for each default worker and the interactive driver")
    main=pin_current_thread(first(allowed));workers=Vector{Any}(undef,nd)
    Threads.@threads :static for index in 1:nd
        workers[index]=pin_current_thread(allowed[index+ni])
    end
    @assert current_affinity()==main.cpus
    (;mode=:pinned,initial_cpus=allowed,interactive_threads=ni,default_threads=nd,main,workers)
end
sync_backend() = GPU ? CUDA.synchronize() : nothing
barrier() = MPI_MODE ? MPI.Barrier(MPI.COMM_WORLD) : nothing
host_arrays(beam) = map(a -> Array(a), coordinate_arrays(beam))
function restore!(beam, state)
    foreach((dest, src) -> copyto!(dest,src), coordinate_arrays(beam), state)
    beam
end
function digest_arrays(arrays)
    io=IOBuffer()
    for a in arrays
        write(io, Int64(length(a))); write(io, reinterpret(UInt8, vec(a)))
    end
    bytes2hex(sha256(take!(io)))
end
function store_arrays(path, arrays)
    open(path,"w") do io
        for a in arrays
            write(io,Int64(length(a))); write(io,reinterpret(UInt8,vec(a)))
        end
    end
    digest_arrays(arrays)
end
function maximum_difference(a,b)
    result=0.0
    for (x,y) in zip(a,b), i in eachindex(x,y)
        isequal(x[i],y[i]) && continue
        isfinite(x[i]) && isfinite(y[i]) || return Inf
        result=max(result,abs(Float64(x[i])-Float64(y[i])))
    end
    result
end
function toml_value(x)
    x === nothing && return "nothing"
    x isa Symbol && return String(x)
    x isa Type && return string(x)
    x isa Number && return x
    x isa AbstractString && return String(x)
    x isa NamedTuple && return Dict(string(k)=>toml_value(v) for (k,v) in pairs(x))
    x isa AbstractDict && return Dict(string(k)=>toml_value(v) for (k,v) in x)
    (x isa Tuple || x isa AbstractArray) && return [toml_value(v) for v in x]
    return repr(x; context=:limit=>false)
end
write_record(path, value) = open(io -> TOML.print(io,toml_value(value); sorted=true),path,"w")
function physical_state(b)
    p=b.params
    (; coordinate_type=string(eltype(first(coordinate_arrays(b)))), local_n=length(b.rep),
       global_n=b.n_global, npart_given=b.npart_given, charge=p.charge,mc2=p.mc2,E0=p.E0,r0=p.r0,npart=p.npart,
       reference=b.reference===nothing ? nothing : (; E0=b.reference.E0,p0c=b.reference.p0c,
       gamma0=b.reference.gamma0,beta0=b.reference.beta0,charge=b.reference.charge,mc2=b.reference.mc2))
end
const SOLVER_BUILDERS = Dict{Any,Function}(
    GaussianPoissonSolver => (T,kw) -> GaussianPoissonSolver{T}(; kw...),
    PICPoissonSolver => (T,kw) -> PICPoissonSolver{T}(; grid=(24,24),green_type=:integrated,green_cache=:slice_pair,kw...),
    GaussianPICPoissonSolver => (T,kw) -> GaussianPICPoissonSolver{T}(; grid=(24,24),green_type=:integrated,green_cache=:slice_pair,kw...),
    SpectralPoissonSolver => (T,kw) -> SpectralPoissonSolver{T}(; grid=(31,47),domain_factor=8.0,kw...))
function coverage_ok(builders)
    registered=Set(t for t in build_registry().solvers if !isabstracttype(t))
    registered==Set(keys(builders))
end
@assert coverage_ok(SOLVER_BUILDERS)
@assert !coverage_ok(Dict(k=>v for (k,v) in SOLVER_BUILDERS if k!==GaussianPoissonSolver))
@assert digest_arrays(([1.0],)) != digest_arrays(([nextfloat(1.0)],))
@assert maximum_difference(([1.0],),([nextfloat(1.0)],))>0

function optics(T, which)
    LinearOptics{T}(; beta=(2,4,8),alpha=(0.125,-0.25,0.0625),R=(0.03125,0.015625,-0.0078125,0.0625),
        zeta=(0.001,-0.002,0.0005,-0.00025),eta=(0.003,-0.001,0.002,0.0005),mu=(0,0,0),frame=:fixture)
end
function make_beam(T,which,n)
    ref=which==1 ? ReferenceParticle(:proton;E0=275e9) : ReferenceParticle(:electron;E0=10.123e9)
    sig=which==1 ? (2.0^-10,2.0^-11,2.0^-6) : (2.0^-11,2.0^-12,2.0^-7)
    Beam(n,POLICY,T; reference=ref,npart=which==1 ? 6.881e10 : 1.7203e11,
         optics=optics(T,which),sigma=sig,rng_id=UInt64(81000+which))
end
function ordinary_line(T,which,ref)
    o=optics(T,which)
    sig=which==1 ? (2.0^-10,2.0^-11,2.0^-6) : (2.0^-11,2.0^-12,2.0^-7)
    (DriftSpec{T}(L=0.125),
     ThinCrabCavitySpec{2,T}(197e6;strengthX=(2e-5,-4e-6),phase=(0.1,-0.05),
        phase_noise=(WhiteNoise(T(1e-4);rng_id=UInt64(82000+which)),nothing)),
     ThinRFCavitySpec{T}(1.0e8;strength=2e-7,reference=ref,phase=0.02,
        phase_noise=WhiteNoise(T(1e-4);rng_id=UInt64(83000+which))),
     Linear6DSpec{T}(o,advance_phase(o,(0.13,0.17,-0.019))),
     LumpedRadSpec{T}(;damping_turns=(4000,5000,2000),optics=o,sigma=sig,
        rng_id=UInt64(84000+which)))
end
function fixture(T,case,output,label;n=parse(Int,CONFIG["n"]),quiet=false)
    set_global_rng!(seed=SEED,method=:philox)
    b1=make_beam(T,1,n)
    loss=quiet ? nothing : ApertureSpec{T}(;x_limit=0.002,y_limit=0.0015,name="scraper")
    l1=quiet ? ordinary_line(T,1,b1.reference) : (ordinary_line(T,1,b1.reference)...,loss)
    artifact=output ? RunArtifact(joinpath(OUT,label*".h5");append=true,record_turn_modulation=true) : nothing
    if startswith(case,"ws_")
        scale=case=="ws_explicit" ? (;kbb=-2.5e-10,klum=1.25e18) : (;charge=-1.0,npart=1.7203e11)
        strong=GaussianStrongBeamSpec{T}(;scale...,beta=(0.55,0.056),sigma=(0.001,0.0005),
            ns=3,sigz=0.01,name="ip")
        elems=(l1...,strong)
        output && (elems=(elems...,ScheduledObserver(MomentObserver(;name="beam1",orders=1:2))))
        line=BeamLine("ring1",elems...)
        lattice=Lattice("ring1";line,reference=b1.reference,eltype=T)
        return TrackingTask(lattice;policy=POLICY,artifact,loss_report=false),(b1,)
    end
    explicit=endswith(case,"_explicit")
    solver_name=explicit ? chop(case;tail=length("_explicit")) : case
    solver_type=only(t for t in keys(SOLVER_BUILDERS) if String(nameof(t))==solver_name)
    scales=explicit ? (;kbb1=-1e-8,kbb2=-2e-7,luminosity_scale=1.5e18) : (;)
    solver=SOLVER_BUILDERS[solver_type](T,(;slicing=LongitudinalSlicing(nslices=3,method=:normal_quantile),
        longitudinal_kick=true,scales...))
    b2=make_beam(T,2,n+128)
    ip=StrongStrongCollision(:ip;poisson_solver=solver)
    line1=BeamLine("ring1",l1...,ip)
    line2=BeamLine("ring2",ordinary_line(T,2,b2.reference)...,ip)
    if output
        line1=BeamLine("ring1",l1...,ip,ScheduledObserver(MomentObserver(;name="beam1",orders=1:2)))
        line2=BeamLine("ring2",ordinary_line(T,2,b2.reference)...,ip,
                       ScheduledObserver(MomentObserver(;name="beam2",orders=1:2)))
    end
    lat1=Lattice("ring1";line=line1,reference=b1.reference,eltype=T)
    lat2=Lattice("ring2";line=line2,reference=b2.reference,eltype=T)
    StrongStrongTask(lat1,lat2;policy=POLICY,artifact,diagnostics=StrongStrongDiagnostics(cache_stats=!quiet)),(b1,b2)
end
function observed_run(task,beams;turns,start_turn=nothing)
    audit=ExecutionAudit()
    with_execution_audit(audit) do
        execute!(task,beams...;turns,start_turn)
    end
    sync_backend()
    receipts=[ (;consumer=r.consumer,backend=r.backend,values=r.values) for r in execution_receipts(audit)]
    assert_consumed_policy(receipts)
    receipts
end
function assert_consumed_policy(receipts)
    if GPU
        @assert any(r->r.consumer===:cuda_device,receipts)
        launches=filter(r->r.consumer in (:cuda_fused_launch,:cuda_weak_strong_launch,:cuda_strong_strong_launch),receipts)
        @assert !isempty(launches)
        @assert all(r->r.values.threads==128,launches)
        @assert all(r->get(r.values,:resolved_by,:active_policy)!==:no_active_policy,launches)
    else
        @assert any(r->r.consumer===:cpu_logical_workers && r.values.workers==parse(Int,CONFIG["threads"]),receipts)
        if MPI_MODE
            @assert any(r->r.consumer===:multi_process_communicator && r.values.nranks==RANKS &&
                r.values.shard===Symbol(CONFIG["shard"]) && r.values.threads==parse(Int,CONFIG["threads"]) &&
                r.values.chunk_aligned==(RANKS==2),receipts)
        end
    end
    nothing
end
# A runtime's diagnostic buffers can contain unused storage, so its raw repr
# is neither a physical fingerprint nor a reproducible record. Preserve every
# runtime field recursively, with these explicit nonphysical projections.
Base.@nospecializeinfer function runtime_snapshot(@nospecialize(x))
    x === nothing && return nothing
    x isa Union{Number,Symbol,AbstractString} && return x
    x isa Type && return string(x)
    x isa Octopus.LineObserverEntry && return (;type=:LineObserverEntry,hook_index=x.hook_index,
        schedule=runtime_snapshot(x.observer.schedule),observer=runtime_snapshot(x.observer.observer))
    x isa MomentObserver && return (;type=:MomentObserver,name=x.name,moments=runtime_snapshot(x.moments),
                                    columns=Tuple(x.column_names))
    x isa Octopus.LossRecord && return (;type=:LossRecord,names=Tuple(aperture_names(x)),
        counts_shape=size(x.counts),slots_shape=x.slots===nothing ? nothing : size(x.slots))
    x isa NamedTuple && return (;type=:NamedTuple,fields=Tuple(k=>runtime_snapshot(v) for (k,v) in pairs(x)))
    x isa Tuple && return map(runtime_snapshot,x)
    x isa AbstractArray && return (;type=string(eltype(x)),shape=size(x),values=Tuple(runtime_snapshot(v) for v in Array(x)))
    x isa AbstractDict && return Tuple(k=>runtime_snapshot(x[k]) for k in sort!(collect(keys(x));by=string))
    fields=fieldnames(typeof(x))
    # last_luminosity is an output accumulator on the strong-beam runtimes;
    # luminosity itself is compared through the artifact/consumer records.
    kept=x isa Octopus.AbstractTrackOp ? filter(!=(:last_luminosity),fields) : fields
    (;type=string(typeof(x)),fields=Tuple(k=>runtime_snapshot(getfield(x,k)) for k in kept))
end
function compiled(task)
    entries=task isa TrackingTask ? task.runtime_entries_cache[][1] :
        (task.runtime_entries_cache1[][1],task.runtime_entries_cache2[][1])
    repr(runtime_snapshot(entries);context=:limit=>false)
end
function projection_controls()
    @assert runtime_snapshot(compile_runtime(DriftSpec(L=0.1))) != runtime_snapshot(compile_runtime(DriftSpec(L=0.2)))
    observer=MomentObserver(;name="projection_control",orders=1)
    before=runtime_snapshot(observer)
    observer.buffer=fill(NaN,2,2)
    @assert before==runtime_snapshot(observer)
    observer.name="different_probe"
    @assert before!=runtime_snapshot(observer)
    nothing
end
function compile_bind!(task,beams)
    if task isa TrackingTask
        Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS=>Octopus._strong_beam_factors(only(beams))) do
            Octopus._runtime_entries(task,only(beams).rep)
        end
    else
        Octopus._strong_strong_runtime_blocks(task,1,beams[1].rep)
        Octopus._strong_strong_runtime_blocks(task,2,beams[2].rep)
    end
end
function compilation(T,case,output)
    label=join((case,string(T),output ? "artifact" : "bare","rank$(RANK)"),"_")
    task,beams=fixture(T,case,output,label)
    compile_bind!(task,beams)
    snapshot=compiled(task)
    # Recompilation of the same inputs must not inspect uninitialized buffers.
    control,control_beams=fixture(T,case,output,label*"_control")
    compile_bind!(control,control_beams)
    @assert snapshot==compiled(control)
    write(joinpath(OUT,label*"_compiled.txt"),snapshot)
    println("API-COMPILED case=$(case) type=$(T) output=$(output) exact=true sha256=$(bytes2hex(sha256(snapshot)))")
    flush(stdout)
end
function numerical(T,case,output)
    label=join((case,string(T),output ? "artifact" : "bare","rank$(RANK)"),"_")
    task,beams=fixture(T,case,output,label)
    initial=map(host_arrays,beams)
    initial_hashes=[store_arrays(joinpath(OUT,label*"_initial_$(i).bin"),s) for (i,s) in enumerate(initial)]
    initial_state=map(physical_state,beams)
    turns=parse(Int,CONFIG["turns"])
    receipts=observed_run(task,beams;turns)
    @assert task.next_turn[]==turns
    final=map(host_arrays,beams)
    final_hashes=[store_arrays(joinpath(OUT,label*"_final_$(i).bin"),s) for (i,s) in enumerate(final)]
    write(joinpath(OUT,label*"_compiled.txt"),compiled(task))
    outputs=output && RANK==0 ? read(TaskOutput(task.artifact.path),:all) : nothing
    losses=[loss_summary(b,task) for b in beams]
    controls=Any[]
    for repeat in 1:parse(Int,CONFIG["repeats"])
        control,bs=fixture(T,case,false,label*"_control$(repeat)")
        # Alternate whole and split windows, always from the same particles and seed.
        if isodd(repeat) && turns>1
            observed_run(control,bs;turns=1)
            observed_run(control,bs;turns=turns-1)
        else
            observed_run(control,bs;turns)
        end
        snapshots=map(host_arrays,bs)
        diffs=[maximum_difference(a,b) for (a,b) in zip(final,snapshots)]
        hashes=map(digest_arrays,snapshots)
        # Output changes plan shape; compare its actual coordinates too.
        (!GPU || startswith(case,"ws_") || startswith(case,"GaussianPoissonSolver")) && @assert all(iszero,diffs)
        push!(controls,(;repeat,split=isodd(repeat)&&turns>1,differences=diffs,digests=hashes,next_turn=control.next_turn[]))
    end
    write_record(joinpath(OUT,label*".toml"),(;case,precision=string(T),output,initial_hashes,final_hashes,
        initial_state,final_state=map(physical_state,beams),turns,next_turn=task.next_turn[],receipts,losses,outputs,controls))
    println("API-PRESERVATION case=$(case) type=$(T) output=$(output) rank=$(RANK) digests=$(join(final_hashes,','))")
    flush(stdout)
end
function perf_task(T,case,n)
    set_global_rng!(seed=SEED,method=:philox)
    startswith(case,"line_") || return fixture(T,case,false,"perf_$(case)_$(T)";n,quiet=true)
    count=parse(Int,split(case,'_')[2])
    b=make_beam(T,1,n)
    # Eight distinct runtime types: homogeneous drifts miss tuple-boxing costs.
    cycle=(DriftSpec{T}(L=0.01),ThinQuadrupoleSpec{T}(k1l=1e-5),
           ThinSextupoleSpec{T}(k2l=1e-5),MarkerSpec(numeric_type=T),
           XYCouplingSpec{T}(r1=1e-5),MomentumDispersionSpec{T}(eta1=1e-4),
           CrabDispersionSpec{T}(zeta1=1e-4),ChromaticityKickSpec{T}(xi=(1e-4,2e-4),beta=(2,4,8)))
    elems=ntuple(i->cycle[mod1(i,length(cycle))],count)
    TrackingTask(elems;policy=POLICY,loss_report=false),(b,)
end
function fresh_preparation(T,case,n)
    build=@timed perf_task(T,case,n)
    task,beams=build.value
    binding=@timed compile_bind!(task,beams)
    first=@timed begin execute!(task,beams...;turns=1,start_turn=0);sync_backend();end
    (;construction=(;seconds=build.time,bytes=build.bytes,compile_seconds=build.compile_time),
      compile_and_bind=(;seconds=binding.time,bytes=binding.bytes,compile_seconds=binding.compile_time),
      first_execution_after_bind=(;seconds=first.time,bytes=first.bytes,compile_seconds=first.compile_time),
      digests=map(b->digest_arrays(host_arrays(b)),beams))
end
function performance(T,case)
    n=parse(Int,CONFIG["n"]); turns=parse(Int,CONFIG["turns"])
    build=@timed perf_task(T,case,n)
    task,beams=build.value; initial=map(host_arrays,beams)
    compile_bind=@timed compile_bind!(task,beams)
    first=try
        @timed begin execute!(task,beams...;turns=1,start_turn=0);sync_backend();end
    catch err
        message=sprint(showerror,err)
        if GPU && case=="line_1024" && occursin("Kernel invocation uses too much parameter memory",message)
            after=map(host_arrays,beams)
            @assert task.next_turn[]==0
            @assert all(all(isequal(a,b) for (a,b) in zip(x,y)) for (x,y) in zip(initial,after))
            summary=join(Base.first(split(message,'\n'),2),'\n')
            write_record(joinpath(OUT,"unsupported_$(case)_$(T)_rank$(RANK).toml"),
                (;case,precision=string(T),n,turns,status=:starting_tree_cuda_parameter_limit,
                  exception_type=string(typeof(err)),error=summary,
                  initial_digests=map(digest_arrays,initial),final_digests=map(digest_arrays,after),
                  next_turn=task.next_turn[],physical_state=map(physical_state,beams)))
            println("API-PERFORMANCE UNSUPPORTED case=$(case) type=$(T) reason=cuda_parameter_limit coordinates_and_turn_unchanged=true")
            flush(stdout)
            return nothing
        end
        rethrow()
    end
    fresh_rows=Any[]
    for repeat in 1:parse(Int,CONFIG["repeats"])
        # Reclaim each temporary fresh task before measuring its successor.
        # Collection and the barrier are outside every measured interval.
        GC.gc();sync_backend();barrier()
        push!(fresh_rows,(;repeat,measurement=fresh_preparation(T,case,n)))
    end
    # The original task gets a new warm-up after the fresh-construction series;
    # no global epoch or plan-cache change from that series enters warm timing.
    warmup_start=time_ns();warmup_runs=0
    while warmup_runs<2 || (time_ns()-warmup_start)*1e-9<parse(Float64,CONFIG["warmup_seconds"])
        foreach(restore!,beams,initial);execute!(task,beams...;turns,start_turn=0);sync_backend()
        warmup_runs+=1
    end
    rows=Any[]
    for repeat in 1:parse(Int,CONFIG["repeats"])
        samples=Any[]
        for window in 1:parse(Int,CONFIG["sample_windows"])
            foreach(restore!,beams,initial);sync_backend();barrier()
            measure=@timed begin execute!(task,beams...;turns,start_turn=0);sync_backend();end
            push!(samples,(;window,seconds=measure.time,bytes=measure.bytes,gctime=measure.gctime,compile_seconds=measure.compile_time))
        end
        push!(rows,(;repeat,seconds=mean(s.seconds for s in samples),bytes=mean(s.bytes for s in samples),
                     gctime=mean(s.gctime for s in samples),compile_seconds=mean(s.compile_seconds for s in samples),samples,
                     digests=map(b->digest_arrays(host_arrays(b)),beams),
                     cache_bytes=Base.summarysize(task)))
    end
    foreach(restore!,beams,initial)
    receipts=observed_run(task,beams;turns,start_turn=0)
    device_profile=nothing
    if GPU
        foreach(restore!,beams,initial);sync_backend()
        profile=CUDA.@profile external=false trace=true raw=true begin
            execute!(task,beams...;turns,start_turn=0)
            CUDA.synchronize()
        end
        events=profile.device
        device_profile=(;kernel_launches=count(!ismissing,events.grid),
            memcpy_events=count(n->startswith(n,"[copy "),events.name),
            memcpy_bytes=sum((ismissing(events.size[i]) ? 0 : events.size[i]) for i in eachindex(events.name) if startswith(events.name[i],"[copy ");init=0),
            events)
    end
    write_record(joinpath(OUT,"performance_$(case)_$(T)_rank$(RANK).toml"),(;case,precision=string(T),n,turns,
        construction=(;seconds=build.time,bytes=build.bytes,compile_seconds=build.compile_time),
        compile_and_bind=(;seconds=compile_bind.time,bytes=compile_bind.bytes,compile_seconds=compile_bind.compile_time),
        first_execution_after_bind=(;seconds=first.time,bytes=first.bytes,compile_seconds=first.compile_time),
        warmup_runs,fresh_rows,rows,receipts,device_profile))
    println("API-PERFORMANCE $(case) $(T) median_s=$(median(r.seconds for r in rows)) median_bytes=$(median(r.bytes for r in rows))")
    flush(stdout)
end
function main()
    projection_controls()
    placement=measured_placement()
    write_record(joinpath(OUT,"environment_rank$(RANK).toml"),(;config=CONFIG,source=pathof(Octopus),julia=string(VERSION),
        threads=Threads.nthreads(),placement,blas_threads=BLAS.get_num_threads(),fftw_threads=Octopus.FFTW.get_num_threads(),
        rank=RANK,ranks=RANKS,cuda=CUDA.functional(),device=GPU ? CUDA.name(CUDA.device()) : "inactive",
        project=Base.active_project(),manifest_sha256=bytes2hex(sha256(read(joinpath(dirname(Base.active_project()),"Manifest.toml")))),
        driver_sha256=bytes2hex(sha256(read(@__FILE__))),solvers=sort!(string.(collect(keys(SOLVER_BUILDERS))))))
    types=CONFIG["precision"]=="both" ? (Float32,Float64) : CONFIG["precision"]=="32" ? (Float32,) : (Float64,)
    solver_names=sort!(String.(nameof.(collect(keys(SOLVER_BUILDERS)))))
    cases=vcat(["ws_derived","ws_explicit"],solver_names)
    CONFIG["mode"]!="performance" && append!(cases,solver_names .* "_explicit")
    if CONFIG["mode"]=="performance"
        append!(cases,["line_8","line_128","line_129","line_1024"])
    end
    CONFIG["case"]=="all" || (CONFIG["case"] in cases || error("unknown case"); cases=[CONFIG["case"]])
    for T in types, case in cases
        if CONFIG["mode"]!="performance"
            for output in (false,true)
                CONFIG["mode"]=="numerics" ? numerical(T,case,output) : compilation(T,case,output)
            end
        else
            performance(T,case)
        end
    end
    println("API-PRESERVATION COMPLETE backend=$(CONFIG["backend"]) rank=$(RANK)")
end
if CONFIG["mode"]=="performance"
    # The numerical fixtures exercise loss handling separately. Ordinary
    # performance has neither apertures/cache printing nor a live-mask branch.
    allow_lost_particles(;enabled=false) do
        main()
    end
else
    allow_lost_particles() do
        main()
    end
end
