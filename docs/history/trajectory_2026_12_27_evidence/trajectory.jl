# julia --project=. --threads=4 trajectory.jl backend=cuda out=<new directory>
# Compare atomic, fixed-point (field alone and both paths), and sorted CIC.
# The API preservation fixture owns the two beams and all physics. Save
# every observer input for independent replay. Report exact digests and
# absolute differences. No production settings, tolerances or files change.
@assert length(ARGS)==2 && startswith(ARGS[2],"out=")
@assert !ispath(ARGS[2][5:end])
include("../diagnostics_2026_12_27_evidence/probe.jl")
include("integer.jl")
include("route.jl")

function receipts(rs,T,first_turn,len,grid,explicit)
    getrows(c) = [r.values for r in rs if r.consumer===c && r.backend===CUDABackend]
    cfg = getrows(:solver_runtime)
    @assert !isempty(cfg)
    for r in cfg
        a = r.configuration
        @assert a.grid==grid && a.longitudinal_kick && a.method===:grid && a.domain_factor==8
        @assert (a.kbb1===nothing)==(a.kbb2===nothing)==!explicit
    end
    cs,ps,ls = getrows(:strong_strong_collision),getrows(:spectral_pair_schedule),getrows(:spectral_luminosity_schedule)
    @assert length(cs)==length(ps)==length(cfg)==len
    @assert [c.turn for c in cs]==unique(l.turn for l in ls)==collect(first_turn:first_turn+len-1)
    @assert all(p->p.requested===:wavefront && p.batch_mode===:sequential && p.pairs==9 && p.ranks==1,ps)
    @assert all(l->l.evaluated,ls)
    c = first(cs)
    @assert all(r->r.field_workspace_type===T && r.beam_type===T && r.kbb1==c.kbb1 && r.kbb2==c.kbb2,cs)
    @assert isfinite(c.kbb1) && isfinite(c.kbb2) && c.kbb1<0 && c.kbb2<0
    check_calls(sum(p.pairs for p in ps))
    (c.kbb1,c.kbb2)
end

function trace(T,case,arm,trial,split_run)
    label = join((T,case,arm,trial),"_")
    empty!(observations)
    task,bs = fixture(T,case,true,label)
    initial = map(b->digest_arrays(host_arrays(b)),bs)
    @assert length(initial)==2
    start = 0
    for len in (split_run ? (1,2) : (3,))
        select!(arm,T,(31,47))
        rs = redirect_stdout(stderr) do
            observed_run(task,bs;turns=len)
        end
        k = receipts(rs,T,start,len,(31,47),endswith(case,"_explicit"))
        @assert task.next_turn[]==start+len
        file = task.artifact.path
        # The next execute! opens a fresh artifact. Save this window first.
        cp(file,joinpath(OUT,label*"_w$start.h5"))
        out = read(TaskOutput(file),:all)
        lum = out.luminosity["ip"]
        @assert collect(lum.turn)==collect(start:start+len-1) && all(>(0),lum.value)
        @assert length(observations)==2*(start+len)
        entry = only(out.turn_values)
        @assert size(entry.values,1)==len
        for (j,src) in enumerate(entry.sources), t in start:start+len-1
            @assert src.seed==SEED && src.kind===:white && src.sigma===Float64(T(1e-4))
            draw = O.octopus_normal(UInt64(SEED),O.rng_method_code(:philox),
                Int64(t),src.rng_id,0,O._RULE_COMPONENT_BASE+1,Float64)
            @assert entry.values[t-start+1,j]===src.sigma*draw
        end
        row("window",label,start,len,initial...,k...,vec(counts)...)
        for (i,b) in enumerate(bs)
            name = "beam$i"
            for t in start:start+len-1
                a = observations[(name,t)]
                @assert length(a)==6 && all(v->eltype(v)==T && length(v)==1025+128*(i-1),a)
                h = store_arrays(joinpath(OUT,label*"_$(name)_$t.bin"),a)
                if t==start+len-1
                    @assert h==digest_arrays(host_arrays(b))
                end
                row("turn",label,name,t,h,count(isfinite,a[1]),lum.value[t-start+1])
            end
        end
        start += len
    end
    @assert start==3
    map(b->loss_summary(b,task).dead,bs)
end

function performance3(T,n,grid)
    # A warm task without an artifact. Include all three turns, both beams,
    # longitudinal kicks, luminosity and final synchronization. Restore
    # particles and reset absolute turn on every call.
    task,bs = perf_task(T,"SpectralPoissonSolver_explicit",n)
    initial = map(host_arrays,bs)
    @assert map(a->length(first(a)),initial)==(n,n+128)
    row("start",T,n,grid...,map(digest_arrays,initial)...)
    function restore(arm)
        select!(arm,T,grid)
        foreach(restore!,bs,initial)
        sync_backend()
    end
    order = (:atomic,:fixed,:sorted)
    for arm in order
        restore(arm)
        rs = observed_run(task,bs;turns=3,start_turn=0)
        k = receipts(rs,T,0,3,grid,true)
        row("warm",T,n,arm,k...,vec(counts)...)
        restore(arm)
        execute!(task,bs...;turns=3,start_turn=0)
        sync_backend()
        check_calls(27)
    end
    GC.gc(true)
    for j in 1:12
        for k in (isodd(j) ? (1,2,3) : (3,2,1))
            arm = order[mod1(k+j,3)]
            restore(arm)
            t = @timed begin
                execute!(task,bs...;turns=3,start_turn=0)
                sync_backend()
            end
            check_calls(27)
            @assert task.next_turn[]==3
            final = map(host_arrays,bs)
            @assert all(a->all(v->all(isfinite,v),a),final)
            row("time",T,n,j,arm,t.time,t.bytes,t.gctime,t.compile_time,map(digest_arrays,final)...)
        end
    end
    for arm in order
        restore(arm)
        bytes = CUDA.@allocated execute!(task,bs...;turns=3,start_turn=0)
        sync_backend()
        check_calls(27)
        row("allocation",T,n,arm,bytes)
    end
end

function trajectories()
    BLAS.set_num_threads(1)
    row("host",VERSION,Threads.nthreads(),BLAS.get_num_threads(),Base.pkgversion(CUDA),
        CUDA.driver_version(),CUDA.runtime_version(),CUDA.name(CUDA.device()),NT)
    @assert GPU && CUDA.functional() && Threads.nthreads()==4
    allow_lost_particles() do
        for T in (Float32,Float64), case in ("SpectralPoissonSolver","SpectralPoissonSolver_explicit")
            for k in 1:6, arm in arms
                dead = trace(T,case,arm,k,k>4)
                row("loss",T,case,arm,k,dead...)
            end
        end
        grid = (127,383)
        SOLVER_BUILDERS[SpectralPoissonSolver] = (T,kw)->SpectralPoissonSolver{T}(;grid,domain_factor=8.,kw...)
        for T in (Float32,Float64)
            empty!(spaces)
            CUDA.reclaim()
            performance3(T,512000,grid)
        end
    end
    row("complete","trajectories")
end
trajectories()
