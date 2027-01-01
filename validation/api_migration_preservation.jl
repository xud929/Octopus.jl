#=
API migration preservation instrument, frozen initially at 7e0b74a (stage 0).
Run as a PACKAGE so the selected --project determines the source under test:
  julia --project=. --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics out=result/api-preservation
Arguments: backend=cpu|cuda|mpi, threads=1|4, mode=numerics|performance|compilation,
MPI arguments: ranks=2|3, shard=chunk_aligned|balanced.
Performance controls: placement=inherited|pinned, warmup_seconds=0 (minimum two windows),
sample_windows=1 (independently restored execution windows averaged per raw sample).
precision=32|64|both, n=1025, turns=3, repeats=7, case=all|<case-name>, out=<directory>,
route=explicit|attached (numerics only; see the stage-5 paragraph below).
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

Corrections of 2026-12-01 (stage-0 review leads R1-1, R1-2, R1-3):
- The CPU/MPI worker policy is shown consumed, for every case family, by a
  counterfactual control: each record's fixture runs once more under the same
  policy with an adjacent worker count (threads+1 if the default pool admits
  it, else threads-1). The :cpu_logical_workers counts that move with the
  policy must all equal the request; fixed-count sites (chunk grids, wavefront
  batch widths) recur in both runs and cancel (consumed_policy_verdict). The
  counterfactual's coordinates must equal the run's. A one-thread pool admits
  no other count, so there the control is recorded and printed as inert. The
  former rule, ANY receipt with the requested count, passed when the policy
  was ignored.
- Every control records its initial digests and must start from the run's bytes.
- A record is written once: an out= directory already holding a file of a
  label this run writes is refused by name before anything runs, and artifacts
  are created fresh (append=false), never continued.
Before any fixture runs, the self-controls of these rules print two
API-SELF-CONTROLS lines (verdict counts, then the refusal texts they caught),
and a CPU/MPI run prints its counterfactual count on an API-POLICY-CONTROL line.

API migration stage 2 (coordinator ruling 5, docs/design/api_reference_and_task_interfaces.md):
a lattice is built through `preservation_lattice`, which adopts the line, `Lattice(line; ...)`,
where that method exists, and uses the old keyword form `Lattice(name; line = line, ...)` on the
starting tree 7e0b74a, which has no adoption method; the name equals the line's own and the
physics inputs are identical either way, so the old-tree arms stay regenerable from 7e0b74a with
this version. The stage-2 record compares this instrument's digests before the change, after the
call sites moved, and after the constructor changed.

API migration stage 4 (plan 2.6, the same one-spelling rule): `physical_state` reads the five typed
physical values through `beam_scalars`, the `params` field where the tree's `Beam` stores one
(7e0b74a through stage 4B-2) and the derived view's internal `_beam_scalars` where it does not
(stage 4B-3 on, where `params` is a deprecated property); and `preservation_lattice` gives the
lattice the beam's reference only where the tree's `Lattice` has the field. Both are tested on the
type at run time, never on a version, and change no recorded value or key.

API migration stage 5 (rulings 31 and 34, the same one-spelling rule): every execution goes through
`preservation_execute!`. With `route=explicit` (the default) it is `execute!(task, beams...)`, the
call every earlier tree makes, so an old-tree arm regenerated from 7e0b74a with this version is the
route it always was. With `route=attached` it attaches each beam to its task's source lattice
(`task.source_lattice`, `task.source_lattices`) and calls `execute!(task)`, asserting that the call
returned exactly the attached beams in order. It requires the stage-5 attachment (`:beam in fieldnames(Lattice)`,
tested on the type) and stops by name on a tree without it, never falling back to the explicit
call. The attached route's records carry `route = "attached"`, a key the comparator does not read;
explicit records keep their key set.

API migration stage 7 (rulings 48 and 52): each repeat control takes the record's output route (its artifact
in a temporary directory) and records its artifact observables (`controls[*].outputs`) beside its digests, so
`api_migration_compare.py --device-floors` can judge a non-deterministic device record's outputs by that
record's own measured floor; and the environment file is among the records a used `out=` refuses
(`record_stems`), one directory being one run. Both are additions to the record; no recorded value changes.
Stage 7B (rows 6-10 of its matrix): the refusal is followed by a collective, so under a launcher every rank refuses
before any rank writes its environment file (the R1-4 stems had made the check rank-sensitive; see `main()`).

API cleanup (plan step 2, owner decision 6, 2026-12-05): the `Beam` and `LumpedRadSpec` keyword `sigma` and the
`Beam` property `params` are removed and refused by name. The beams and the radiation elements take
`emit = sigma .^ 2 ./ o.twiss.beta` of their optics point (every size here is a power of two over betas
(2, 4, 8), so the size round-trips bit for bit in both precisions and no recorded coordinate or compiled field
changes); `beam_scalars` reads the derived view's `_beam_scalars` alone; and `preservation_lattice` adopts the
line, `Lattice(line; ...)`, with no reference (the stage-2 and stage-4 branches served 7e0b74a through stage
4B-2, the second through a lattice `reference` refused since stage 4C). This live copy therefore runs on the
current tree only (on a tree before stage 3 `LumpedRadSpec` did not read `emit`); an archive tree's arm is
regenerated with the copy recorded beside its record (the stage-0 evidence keeps the drivers by hash,
docs/history/audit_api_migration_stage0_2026_12_01_evidence/drivers/).

GATE-CUDA-ARM: args backend=cuda precision=64 n=129 turns=2 repeats=2 case=ws_derived mode=numerics out=@TMP@ ; verdict "API-PRESERVATION COMPLETE"
=#
using Octopus, SHA, TOML, LinearAlgebra, Statistics
import CUDA

function arguments(args)
    defaults = Dict("backend"=>"cpu", "threads"=>"4", "mode"=>"numerics",
                    "precision"=>"both", "ranks"=>"2", "shard"=>"chunk_aligned", "n"=>"1025", "turns"=>"3",
                    "repeats"=>"7", "case"=>"all", "placement"=>"inherited", "warmup_seconds"=>"0", "sample_windows"=>"1", "out"=>"result/api-preservation",
                    "route"=>"explicit")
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
    defaults["route"] in ("explicit","attached") || error("route must be explicit or attached")
    defaults["mode"]!="numerics" && "route" in provided && error("route is read only by the numerics mode")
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
cpu_policy(threads) = MPI_MODE ?
    MultiProcessExecutionPolicy(threads=threads, ranks=parse(Int,CONFIG["ranks"]), shard=Symbol(CONFIG["shard"])) :
    CPUThreadsExecutionPolicy(threads=threads)
const REQUESTED_THREADS = parse(Int,CONFIG["threads"])
# The counterfactual worker count: an ADJACENT admissible count (a CPU policy
# must lie in 1:Threads.nthreads(:default)), so a site of the form
# min(threads, k) moves only where it records the request itself. 0 when the
# default pool has one thread: its only admissible policy is the request.
const COUNTERFACTUAL_THREADS = REQUESTED_THREADS < Threads.nthreads(:default) ? REQUESTED_THREADS + 1 :
    REQUESTED_THREADS > 1 ? REQUESTED_THREADS - 1 : 0
const POLICY = GPU ? CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128)) : cpu_policy(REQUESTED_THREADS)
const OUT = abspath(CONFIG["out"])
const ROUTE = CONFIG["route"]
ROUTE=="attached" && !(:beam in fieldnames(Lattice)) &&
    error("route=attached needs the stage-5 attachment: this tree's Lattice has no beam field")
mkpath(OUT)
const SEED = 123456789
# The adoption spelling (the header's API-cleanup paragraph; `name` is the line's own, kept for the call sites).
preservation_lattice(name,line;kwargs...)=Lattice(line;kwargs...)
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
    # TOML has vectors, but no matrix type. Retain one vector per labelled
    # source output and physical field, including single-output cases.
    x isa AbstractMatrix && return [toml_value(v) for v in eachcol(x)]
    (x isa Tuple || x isa AbstractArray) && return [toml_value(v) for v in x]
    return repr(x; context=:limit=>false)
end
write_record(path, value) = open(io -> TOML.print(io,toml_value(value); sorted=true),path,"w")
# The typed physical values, the derived view (the header's API-cleanup paragraph).
beam_scalars(b)=Octopus._beam_scalars(b)
function physical_state(b)
    p=beam_scalars(b)
    (; coordinate_type=string(eltype(first(coordinate_arrays(b)))), local_n=length(b.rep),
       global_n=b.n_global, npart_given=b.npart_given, charge=p.charge,mc2=p.mc2,E0=p.E0,r0=p.r0,npart=p.npart,
       reference=b.reference===nothing ? nothing : (; E0=b.reference.E0,p0c=b.reference.p0c,
       gamma0=b.reference.gamma0,beta0=b.reference.beta0,charge=b.reference.charge,mc2=b.reference.mc2))
end
const SOLVER_BUILDERS = Dict{Any,Function}(
    GaussianPoissonSolver => (T,kw) -> GaussianPoissonSolver{T}(; kw...),
    PICPoissonSolver => (T,kw) -> PICPoissonSolver{T}(; grid=(24,24),green_type=:integrated,green_cache=true,kw...),
    GaussianPICPoissonSolver => (T,kw) -> GaussianPICPoissonSolver{T}(; grid=(24,24),green_type=:integrated,green_cache=true,kw...),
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
function make_beam(T,which,n;policy=POLICY)
    ref=which==1 ? ReferenceParticle(:proton;E0=275e9) : ReferenceParticle(:electron;E0=10.123e9)
    sig=which==1 ? (2.0^-10,2.0^-11,2.0^-6) : (2.0^-11,2.0^-12,2.0^-7)
    o=optics(T,which)
    Beam(n,policy,T; reference=ref,npart=which==1 ? 6.881e10 : 1.7203e11,
         optics=o,emit=sig .^ 2 ./ o.twiss.beta,rng_id=UInt64(81000+which))
end
function ordinary_line(T,which,ref)
    o=optics(T,which)
    sig=which==1 ? (2.0^-10,2.0^-11,2.0^-6) : (2.0^-11,2.0^-12,2.0^-7)
    (DriftSpec{T}(L=0.125),
     ThinCrabCavitySpec{2,T}(197e6;strengthX=(2e-5,-4e-6),phase=(0.1+WhiteNoise(T(1e-4);rng_id=UInt64(82000+which),name="crab"),-0.05)),
     ThinRFCavitySpec{T}(1.0e8;strength=2e-7,reference=ref,phase=0.02+WhiteNoise(T(1e-4);rng_id=UInt64(83000+which),name="rf")),
     Linear6DSpec{T}(o,advance_phase(o,(0.13,0.17,-0.019))),
     LumpedRadSpec{T}(;damping_turns=(4000,5000,2000),optics=o,emit=sig .^ 2 ./ o.twiss.beta,
        rng_id=UInt64(84000+which)))
end
function fixture(T,case,output,label;n=parse(Int,CONFIG["n"]),quiet=false,policy=POLICY,artifact_dir=OUT)
    set_global_rng!(seed=SEED,method=:philox)
    b1=make_beam(T,1,n;policy)
    loss=quiet ? nothing : ApertureSpec{T}(;x_limit=0.002,y_limit=0.0015,name="scraper")
    l1=quiet ? ordinary_line(T,1,b1.reference) : (ordinary_line(T,1,b1.reference)...,loss)
    # A fresh file per record (R1-3): `append=true` continued an existing file,
    # so a rerun into a used out= grew the ledger and turn-modulation rows.
    artifact=output ? RunArtifact(joinpath(artifact_dir,label*".h5");append=false,record_turn_values=true) : nothing
    if startswith(case,"ws_")
        scale=case=="ws_explicit" ? (;kbb=-2.5e-10,klum=1.25e18) : (;charge=-1.0,npart=1.7203e11)
        strong=GaussianStrongBeamSpec{T}(;scale...,beta=(0.55,0.056),sigma=(0.001,0.0005),
            ns=3,sigz=0.01,name="ip")
        elems=(l1...,strong)
        output && (elems=(elems...,ScheduledObserver(MomentObserver(;name="beam1",orders=1:2))))
        line=BeamLine("ring1",elems...)
        lattice=preservation_lattice("ring1",line;eltype=T)
        return TrackingTask(lattice;policy,artifact,loss_report=false),(b1,)
    end
    explicit=endswith(case,"_explicit")
    solver_name=explicit ? chop(case;tail=length("_explicit")) : case
    solver_type=only(t for t in keys(SOLVER_BUILDERS) if String(nameof(t))==solver_name)
    scales=explicit ? (;kbb1=-1e-8,kbb2=-2e-7,luminosity_scale=1.5e18) : (;)
    solver=SOLVER_BUILDERS[solver_type](T,(;slicing=LongitudinalSlicing(nslices=3,method=:normal_quantile),
        longitudinal_kick=true,scales...))
    b2=make_beam(T,2,n+128;policy)
    ip=StrongStrongCollision(:ip;poisson_solver=solver)
    line1=BeamLine("ring1",l1...,ip)
    line2=BeamLine("ring2",ordinary_line(T,2,b2.reference)...,ip)
    if output
        line1=BeamLine("ring1",l1...,ip,ScheduledObserver(MomentObserver(;name="beam1",orders=1:2)))
        line2=BeamLine("ring2",ordinary_line(T,2,b2.reference)...,ip,
                       ScheduledObserver(MomentObserver(;name="beam2",orders=1:2)))
    end
    lat1=preservation_lattice("ring1",line1;eltype=T)
    lat2=preservation_lattice("ring2",line2;eltype=T)
    StrongStrongTask(lat1,lat2;policy,artifact,diagnostics=StrongStrongDiagnostics(cache_stats=!quiet)),(b1,b2)
end
# One execution spelling on every tree (the header's stage-5 paragraph).
function preservation_execute!(task,beams;turns,start_turn=nothing)
    ROUTE=="explicit" && return execute!(task,beams...;turns,start_turn)
    lattices=task isa TrackingTask ? (task.source_lattice,) : task.source_lattices
    length(lattices)==length(beams) && all(l->l isa Lattice,lattices) ||
        error("route=attached needs a task built from lattices, one per beam")
    foreach((l,b)->(l.beam=b),lattices,beams)
    result=execute!(task;turns,start_turn)
    tracked=result isa Tuple ? result : (result,)
    length(tracked)==length(beams) ||
        error("route=attached beam count mismatch (got $(length(tracked)), expected $(length(beams)))")
    all(t===b for (t,b) in zip(tracked,beams)) || error("the attached route tracked other beams than the ones attached")
    result
end
function observed_run(task,beams;turns,start_turn=nothing,threads=REQUESTED_THREADS)
    audit=ExecutionAudit()
    with_execution_audit(audit) do
        preservation_execute!(task,beams;turns,start_turn)
    end
    sync_backend()
    receipts=[ (;consumer=r.consumer,backend=r.backend,values=r.values) for r in execution_receipts(audit)]
    assert_run_receipts(receipts,threads)
    receipts
end
# What one run's receipts show on their own. Every CUDA launch receipt carries
# the policy's 128 threads (the default is 256). On CPU one run cannot show its
# worker policy was read: fixed-count sites record counts of their own (1, 2,
# 4, 6 and 64 in these fixtures), so consumed_policy_verdict judges the policy
# against a counterfactual run once per record.
function assert_run_receipts(receipts,threads)
    if GPU
        @assert any(r->r.consumer===:cuda_device,receipts)
        launches=filter(r->r.consumer in (:cuda_fused_launch,:cuda_weak_strong_launch,:cuda_strong_strong_launch),receipts)
        @assert !isempty(launches)
        @assert all(r->r.values.threads==128,launches)
        @assert all(r->get(r.values,:resolved_by,:active_policy)!==:no_active_policy,launches)
    else
        workers=filter(r->r.consumer===:cpu_logical_workers,receipts)
        isempty(workers) && error("the run recorded no :cpu_logical_workers receipt: no CPU worker consumer is on record")
        pool=Threads.nthreads(:default)
        foreign=filter(r->r.values.pool_threads!=pool,workers)
        isempty(foreign) || error("a :cpu_logical_workers receipt names a pool of $(first(foreign).values.pool_threads) threads; this process's default pool has $(pool)")
        if MPI_MODE
            @assert any(r->r.consumer===:multi_process_communicator && r.values.nranks==RANKS &&
                r.values.shard===Symbol(CONFIG["shard"]) && r.values.threads==threads &&
                r.values.chunk_aligned==(RANKS==2),receipts)
        end
    end
    nothing
end
# R1-1 (2026-12-01). The worker counts a policy-reading consumer recorded are
# the receipts of the run that do not recur when the same fixture runs under a
# counterfactual worker count: a multiset difference of :cpu_logical_workers
# counts. Fixed-count sites (chunk grids, wavefront batch widths, the 64-chunk
# luminous fold) record the same counts under both policies and cancel. A
# consumer min(threads, k) moves only when k exceeds the smaller count, and
# then records min(requested, k): the request itself when the counterfactual is
# larger, a count in (counterfactual, requested] when it is smaller; with the
# adjacent count this instrument uses, both are the request alone. The offline
# judgement of the archived arms pairs arms of counts 1 and 4 and mirrors this
# rule (docs/history/audit_api_migration_stage0_2026_12_01_evidence/
# comparisons_2026_12_01/judge_policy_receipts.py). Nothing moving means no
# consumer read the policy.
function worker_tally(receipts)
    tally=Dict{Int,Int}()
    for r in receipts
        r.consumer===:cpu_logical_workers && (tally[r.values.workers]=get(tally,r.values.workers,0)+1)
    end
    tally
end
function moved_worker_counts(main,counterfactual)
    a=worker_tally(main);b=worker_tally(counterfactual)
    Dict(w=>n-get(b,w,0) for (w,n) in a if n>get(b,w,0))
end
function consumed_policy_verdict(main,counterfactual,requested,counterfactual_threads)
    requested!=counterfactual_threads || error("the counterfactual must request a worker count other than $(requested)")
    moved=moved_worker_counts(main,counterfactual)
    isempty(moved) && error("the worker policy was not consumed: $(requested) workers requested, and no :cpu_logical_workers count moved when the counterfactual requested $(counterfactual_threads); every count recorded recurs under both")
    counts=sort!(collect(keys(moved)))
    if counterfactual_threads>requested
        counts==[requested] || error("the worker policy consumed differs from the request: $(requested) workers requested, but the counts that moved with the policy are $(counts)")
    else
        (all(w->counterfactual_threads<w<=requested,counts) && requested in counts) ||
            error("the worker policy consumed differs from the request: $(requested) workers requested, counterfactual $(counterfactual_threads), moved counts $(counts)")
    end
    moved
end
# R1-2: a control proves nothing about the run unless it starts from its bytes.
function assert_same_initial(expected,observed,what)
    # Element by element: the run's digests are a Vector, a control's a Tuple.
    collect(expected)==collect(observed) || error("$(what) does not start from the run's initial particle state: initial digests $(collect(observed)), the run's $(collect(expected))")
    nothing
end
# The counterfactual control of one record (CPU and MPI): the same fixture,
# window and output route under COUNTERFACTUAL_THREADS workers, from the same
# initial bytes, ending at the same coordinates.
function policy_control(build,main_receipts,initial_hashes,final;turns,start_turn=nothing,what)
    GPU && return nothing
    # A one-thread default pool admits one worker policy only (the constructor
    # refuses any other count), so there is no counterfactual, and the request
    # and the count a policy-reading consumer read cannot disagree. Recorded
    # as inert, and printed once at startup.
    COUNTERFACTUAL_THREADS==0 && return (;requested=REQUESTED_THREADS,counterfactual=0,
        status=:inert_one_thread_pool_admits_one_policy)
    task,beams=build(cpu_policy(COUNTERFACTUAL_THREADS))
    assert_same_initial(initial_hashes,map(b->digest_arrays(host_arrays(b)),beams),"the policy control of $(what)")
    receipts=observed_run(task,beams;turns,start_turn,threads=COUNTERFACTUAL_THREADS)
    moved=consumed_policy_verdict(main_receipts,receipts,REQUESTED_THREADS,COUNTERFACTUAL_THREADS)
    after=map(host_arrays,beams)
    diffs=[maximum_difference(a,b) for (a,b) in zip(final,after)]
    all(iszero,diffs) || error("the policy control of $(what) under $(COUNTERFACTUAL_THREADS) workers ends at other coordinates than the run under $(REQUESTED_THREADS) (largest difference $(maximum(diffs)))")
    (;requested=REQUESTED_THREADS,counterfactual=COUNTERFACTUAL_THREADS,status=:consumed,
      moved=[(;workers=w,receipts=moved[w]) for w in sort!(collect(keys(moved)))],
      final_digests=map(digest_arrays,after),next_turn=task.next_turn[])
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
    # The counterfactual keeps the output route (its artifact goes to a
    # temporary directory): the luminous fold's fixed 64-chunk receipts exist
    # only with output, and must recur in both runs to cancel.
    policy=policy_control(p->fixture(T,case,output,label*"_policy";policy=p,artifact_dir=mktempdir()),
                          receipts,initial_hashes,final;turns,what=label)
    controls=Any[]
    for repeat in 1:parse(Int,CONFIG["repeats"])
        # Stage 7 (ruling 48): a control takes the record's OUTPUT ROUTE too (its artifact in a temporary
        # directory, as the policy control's), so its artifact observables are recorded beside its digests
        # and the comparator can measure each record's own output floor on a device whose reductions are
        # not deterministic. Before stage 7 every control ran output-free.
        control,bs=fixture(T,case,output,label*"_control$(repeat)";artifact_dir=output ? mktempdir() : OUT)
        control_initial=map(b->digest_arrays(host_arrays(b)),bs)
        assert_same_initial(initial_hashes,control_initial,"control $(repeat) of $(label)")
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
        control_outputs=output && RANK==0 ? read(TaskOutput(control.artifact.path),:all) : nothing
        # Output changes plan shape; compare its actual coordinates too.
        (!GPU || startswith(case,"ws_") || startswith(case,"GaussianPoissonSolver")) && @assert all(iszero,diffs)
        push!(controls,(;repeat,split=isodd(repeat)&&turns>1,initial_digests=control_initial,differences=diffs,digests=hashes,
                         next_turn=control.next_turn[],outputs=control_outputs))
    end
    if output && RANK == 0
        # Reconstruct every source from the counter cells independently of
        # the expression tape, including the new Float64 working type.
        entry = only(outputs.turn_values)
        for (j, source) in enumerate(entry.sources)
            @assert source.kind === :white && source.lanes == (1,) && source.seed == SEED
            @assert source.sigma === Float64(T(1e-4))
            for i in axes(entry.values, 1)
                normal = Octopus.octopus_normal(UInt64(SEED), Octopus.rng_method_code(:philox),
                    Int64(i-1), source.rng_id, 0, Octopus._RULE_COMPONENT_BASE + 1, Float64)
                @assert entry.values[i,j] === source.sigma * normal
            end
        end
    end
    write_record(joinpath(OUT,label*".toml"),(;case,precision=string(T),output,initial_hashes,final_hashes,
        initial_state,final_state=map(physical_state,beams),turns,next_turn=task.next_turn[],receipts,losses,outputs,controls,
        policy_control=policy,(ROUTE=="explicit" ? (;) : (;route=ROUTE))...))
    println("API-PRESERVATION case=$(case) type=$(T) output=$(output) rank=$(RANK) digests=$(join(final_hashes,','))")
    flush(stdout)
end
function perf_task(T,case,n;policy=POLICY)
    set_global_rng!(seed=SEED,method=:philox)
    startswith(case,"line_") || return fixture(T,case,false,"perf_$(case)_$(T)";n,quiet=true,policy)
    count=parse(Int,split(case,'_')[2])
    b=make_beam(T,1,n;policy)
    # Eight distinct runtime types: homogeneous drifts miss tuple-boxing costs.
    cycle=(DriftSpec{T}(L=0.01),ThinQuadrupoleSpec{T}(k1l=1e-5),
           ThinSextupoleSpec{T}(k2l=1e-5),MarkerSpec(numeric_type=T),
           XYCouplingSpec{T}(r1=1e-5),MomentumDispersionSpec{T}(eta1=1e-4),
           CrabDispersionSpec{T}(zeta1=1e-4),ChromaticityKickSpec{T}(xi=(1e-4,2e-4),beta=(2,4,8)))
    elems=ntuple(i->cycle[mod1(i,length(cycle))],count)
    TrackingTask(elems;policy,loss_report=false),(b,)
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
    policy=policy_control(p->perf_task(T,case,n;policy=p),receipts,map(digest_arrays,initial),map(host_arrays,beams);
                          turns,start_turn=0,what="performance_$(case)_$(T)")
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
        warmup_runs,fresh_rows,rows,receipts,policy_control=policy,device_profile))
    println("API-PERFORMANCE $(case) $(T) median_s=$(median(r.seconds for r in rows)) median_bytes=$(median(r.bytes for r in rows))")
    flush(stdout)
end
# The message a refusal threw, or nothing when the call returned.
caught(f)=try f(); nothing catch err; sprint(showerror,err) end
throws(f)=caught(f)!==nothing
# R1-1 negative control: synthetic receipt lists the former rule (ANY receipt
# carrying the requested count) passes although the policy was ignored or
# disagreed, beside honest runs of the archived receipt shapes.
function policy_rule_controls()
    receipts(ws)=[(;consumer=:cpu_logical_workers,backend=nothing,values=(;workers=w,pool_threads=4)) for w in ws]
    former_rule(rs,requested)=any(r->r.consumer===:cpu_logical_workers && r.values.workers==requested,rs)
    # (run, counterfactual, requested, counterfactual threads)
    defects=[
        # one worker requested and ignored: line tracking ran 4 in both runs, a
        # one-chunk site recorded 1, the luminous fold 64
        (receipts([4,4,1,64]),receipts([4,4,1,64]),1,2),
        # one requested, four consumed, the counterfactual honoured at two
        (receipts([4,4,1,64]),receipts([2,2,1,64]),1,2),
        # the archived Gaussian shape consumed at one worker, judged as a request
        # of four: its fixed wavefront widths 2,4,6,4,2 include a 4; the
        # counterfactual ignored, then honoured at three
        (receipts([1,1,2,4,6,4,2]),receipts([1,1,2,4,6,4,2]),4,3),
        (receipts([1,1,2,4,6,4,2]),receipts([3,3,2,4,6,4,2,3,3,3,3]),4,3),
    ]
    honest=[
        # the Gaussian shape at one worker; the counterfactual adds slicing receipts
        (receipts([1,1,2,4,6,4,2]),receipts([2,2,2,4,6,4,2,2,2,2,2]),1,2,Dict(1=>2)),
        # the PIC shape at four: wavefront widths capped min(4,w) recur under three
        (receipts([4,4,4,4,4,4,1,2,3,2,1]),receipts([3,3,3,3,3,3,1,2,3,2,1]),4,3,Dict(4=>6)),
        # a smaller counterfactual, the offline judgement's case: (1,4] moves too
        (receipts([4,4,4,4,4,4,1,2,3,2,1]),receipts([1,1,1,1,1,1,1]),4,1,Dict(4=>6,2=>2,3=>1)),
    ]
    former_passed=count(d->former_rule(d[1],d[3]),defects)
    refused=count(d->throws(()->consumed_policy_verdict(d...)),defects)
    accepted=count(h->consumed_policy_verdict(h[1],h[2],h[3],h[4])==h[5],honest)
    @assert former_passed==length(defects) && refused==length(defects) && accepted==length(honest)
    @assert throws(()->consumed_policy_verdict(honest[2][1],honest[2][1],4,4))
    GPU || @assert throws(()->assert_run_receipts([(;consumer=:cpu_logical_workers,backend=nothing,
        values=(;workers=1,pool_threads=Threads.nthreads(:default)+1))],1))
    (;former_passed,refused,defects=length(defects),accepted,honest=length(honest),
      not_consumed=caught(()->consumed_policy_verdict(defects[1]...)),
      disagreeing=caught(()->consumed_policy_verdict(defects[2]...)))
end
# R1-2 negative control: a control one ulp away from the run's initial state.
function control_state_controls()
    a=[digest_arrays(([1.0,2.0],))];b=[digest_arrays(([1.0,nextfloat(2.0)],))]
    assert_same_initial(a,a,"a synthetic control")
    message=caught(()->assert_same_initial(a,b,"a synthetic control"))
    @assert message!==nothing
    message
end
# R1-3: every file stem this run writes, for every rank (all ranks read one
# directory, so each refuses alike before any collective), and the files of
# `directory` that belong to them.
function record_stems(types,cases)
    stems=String[]
    for r in 0:RANKS-1, T in types, case in cases
        if CONFIG["mode"]=="performance"
            push!(stems,"performance_$(case)_$(T)_rank$(r)","unsupported_$(case)_$(T)_rank$(r)")
        else
            append!(stems,[join((case,string(T),o,"rank$(r)"),"_") for o in ("bare","artifact")])
        end
    end
    # Stage 7 (R1-4 of the stage-0 review): the environment file every run rewrites is a record too, so a
    # directory already holding one is refused whatever cases it holds (one directory, one run); before,
    # a second run of OTHER cases into a used out= described the whole directory by its own environment.
    append!(stems,["environment_rank$(r)" for r in 0:RANKS-1])
    stems
end
existing_record_files(directory,stems)=
    sort!([f for f in readdir(directory) if any(s->f==s || startswith(f,s*".") || startswith(f,s*"_"),stems)])
function refuse_existing_records(directory,stems)
    existing=existing_record_files(directory,stems)
    isempty(existing) || error("out=$(directory) already holds records this run would write: $(join(existing,", ")). ",
        "A record is written once, into a directory that does not hold it; choose a new out= or remove those files")
    nothing
end
function fresh_record_controls()
    mktempdir() do dir
        for f in ("x_Float64_bare_rank0.toml","x_Float64_bare_rank0_final_1.bin","x_Float64_bare_rank01.toml","y_Float64_bare_rank0.toml")
            touch(joinpath(dir,f))
        end
        @assert existing_record_files(dir,["x_Float64_bare_rank0"])==["x_Float64_bare_rank0.toml","x_Float64_bare_rank0_final_1.bin"]
        @assert refuse_existing_records(dir,["x_Float64_artifact_rank0"])===nothing
        message=caught(()->refuse_existing_records(dir,["x_Float64_bare_rank0"]))
        @assert message!==nothing
        # R1-4: a directory holding only another run's environment file is refused by the stems this run
        # derives (record_stems carries the environment stem), and accepted by the former record-only stems.
        touch(joinpath(dir,"environment_rank0.toml"))
        @assert refuse_existing_records(dir,["y_Float64_artifact_rank0"])===nothing
        environment_message=caught(()->refuse_existing_records(dir,["y_Float64_artifact_rank0","environment_rank0"]))
        @assert environment_message!==nothing && occursin("environment_rank0.toml",environment_message)
        @assert "environment_rank0" in record_stems((Float64,),["y"])
        message
    end
end
function main()
    projection_controls()
    policy_rules=policy_rule_controls()
    state_message=control_state_controls()
    record_message=fresh_record_controls()
    println("API-SELF-CONTROLS policy: the former any-receipt rule passed $(policy_rules.former_passed) of $(policy_rules.defects) synthetic policy defects, ",
            "consumed_policy_verdict refused $(policy_rules.refused) of $(policy_rules.defects) and accepted $(policy_rules.accepted) of $(policy_rules.honest) honest runs; ",
            "a control one ulp from the run's initial state refused; record files found by name")
    println("API-SELF-CONTROLS refusal texts: not consumed: ",policy_rules.not_consumed," | disagreeing: ",policy_rules.disagreeing,
            " | initial state: ",state_message," | existing record: ",record_message)
    if !GPU
        println(COUNTERFACTUAL_THREADS==0 ?
            "API-POLICY-CONTROL INERT: the default pool has one thread, so its only admissible worker policy is the requested 1 and no counterfactual exists" :
            "API-POLICY-CONTROL requested=$(REQUESTED_THREADS) counterfactual=$(COUNTERFACTUAL_THREADS) pool=$(Threads.nthreads(:default))")
    end
    flush(stdout)
    types=CONFIG["precision"]=="both" ? (Float32,Float64) : CONFIG["precision"]=="32" ? (Float32,) : (Float64,)
    solver_names=sort!(String.(nameof.(collect(keys(SOLVER_BUILDERS)))))
    cases=vcat(["ws_derived","ws_explicit"],solver_names)
    CONFIG["mode"]!="performance" && append!(cases,solver_names .* "_explicit")
    if CONFIG["mode"]=="performance"
        append!(cases,["line_8","line_128","line_129","line_1024"])
    end
    CONFIG["case"]=="all" || (CONFIG["case"] in cases || error("unknown case"); cases=[CONFIG["case"]])
    # Before anything runs or is written: no placement, no environment record.
    refuse_existing_records(OUT,record_stems(types,cases))
    # Stage 7's matrix rows 6-10 (2026-12-04): under a launcher every rank refuses over the same directory, so the
    # refusal must complete on every rank before any rank writes. The R1-4 stems above made the check
    # rank-sensitive: the first rank through it wrote its environment file at once, and a sibling rank still
    # checking found a record "this run would write" (every MPI arm refused in thirty seconds); stage 0's stems
    # were the case records, written minutes after the check, so the race never showed, and a single-process
    # control cannot see a rank race. `barrier()` is nothing outside MPI mode.
    barrier()
    placement=measured_placement()
    write_record(joinpath(OUT,"environment_rank$(RANK).toml"),(;config=CONFIG,source=pathof(Octopus),julia=string(VERSION),
        threads=Threads.nthreads(),placement,blas_threads=BLAS.get_num_threads(),fftw_threads=Octopus.FFTW.get_num_threads(),
        rank=RANK,ranks=RANKS,cuda=CUDA.functional(),device=GPU ? CUDA.name(CUDA.device()) : "inactive",
        project=Base.active_project(),manifest_sha256=bytes2hex(sha256(read(joinpath(dirname(Base.active_project()),"Manifest.toml")))),
        driver_sha256=bytes2hex(sha256(read(@__FILE__))),solvers=sort!(string.(collect(keys(SOLVER_BUILDERS))))))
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
