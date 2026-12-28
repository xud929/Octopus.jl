using .Octopus
const O = Octopus
const C = O.CUDA
const cfg = Main.cfg
const backend = cfg.cuda ? O.CUDABackend : O.CPUThreadsBackend
const policy = cfg.cuda ? O.CUDAExecutionPolicy() : O.CPUThreadsExecutionPolicy()
const beta = (0.55, 0.55, 12.7)
const alpha = (0.0, 0.0, 0.0)
const tunes = ((0.138, 0.210, -0.069), (0.228, 0.194, -0.017))
sync() = cfg.cuda && C.synchronize()
snap(beam) = map(Array, O.coordinate_arrays(beam))
set_global_rng!(seed=20261228, method=:philox)
function initial(regime)
    sy = regime == :near ? sqrt((1-0.005)/(1+0.005)) : 0.1
    sigma = (100e-6,sy*100e-6,0.007)
    ntuple(2) do b
        beam=Beam(cfg.n,CPUThreadsExecutionPolicy(),Float64; beta, alpha, emit=sigma.^2 ./ beta,
                  cutoff=4.,rng_id=50001 + b, charge=b==1 ? -1. : 1.,
                  mc2=b==1 ? EMASS_EV : PMASS_EV,E0=b==1 ? 1e10 : 2.75e11,npart=2e9)
        snap(beam)
    end
end
function setup(kind,data,with_diagnostics)
    slicing = LongitudinalSlicing(;method=:normal_quantile,nslices=cfg.nslices,center_position=:centroid)
    options = (;slicing,longitudinal_kick=true,batch_mode=:wavefront)
    solver = kind===:gaussian ? GaussianPoissonSolver{Float64}(;options...) :
        GaussianPICPoissonSolver{Float64}(;options...,grid=(cfg.grid,cfg.grid),deposit_method=:TSC,
                                         green_type=:integrated,green_cache=true)
    ip = StrongStrongCollision(:ip;poisson_solver=solver)
    pair = ntuple(2) do b
        coords=cfg.cuda ? map(C.CuArray,data[b]) : map(copy,data[b])
        Beam(O.Phase6DRep(coords...),backend; charge=b==1 ? -1. : 1.,
             mc2=b==1 ? EMASS_EV : PMASS_EV, E0=b==1 ? 1e10 : 2.75e11, npart=2e9)
    end
    @assert all(i -> isequal(snap(pair[i]), data[i]), 1:2)
    lines=ntuple(2) do b
        arc = Linear6DSpec{Float64}(; beta1=beta, beta2=beta, alpha1=alpha, alpha2=alpha, dmu=2pi .* tunes[b])
        with_diagnostics ? (ip, arc, ScheduledObserver(CoordinateSnapshotObserver(;name=string("b",b),npart=16))) : (ip,arc)
    end
    artifact=with_diagnostics ? RunArtifact(;storage=:memory) : nothing
    task=StrongStrongTask(lines...; policy,artifact)
    (;task,pair,solver,artifact)
end
function inspect_run(context,turns)
    (;task,pair,solver,artifact) = context
    audit=with_execution_audit(() -> execute!(task,pair...;turns))
    receipts=execution_receipts(audit)
    records(key) = [r.values for r in receipts if r.consumer===key]
    @assert all(r->r.backend===backend,(r for r in receipts if r.consumer===:strong_strong_collision))
    hits=records(:strong_strong_collision)
    @assert [h.turn for h in hits]==0:turns-1
    @assert all(h -> h.numeric_type===Float64 && h.solver===nameof(typeof(solver)) && h.kbb1<0 && h.kbb2<0,hits)
    runtime=records(:solver_runtime)
    @assert length(runtime)==turns && all(h -> h.configuration==solver_configuration(solver),runtime)
    schedules=records(solver_option_schema(solver).batch_mode.consumer)
    @assert length(schedules)==turns && all(h -> h.batch_mode===:wavefront && h.pairs==cfg.nslices^2,schedules)
    println("receipt ",nameof(backend)," ",first(hits)," ",first(schedules),
            " n=",cfg.n," npart=",getproperty.(pair,:npart)," solver=",first(runtime).configuration)
    if cfg.cuda
        algorithm = records(solver isa GaussianPoissonSolver ? :cuda_gaussian_algorithm : :cuda_pic_algorithm)
        @assert length(algorithm)==turns && all(v -> v.batch_mode===:wavefront, algorithm)
        solver isa GaussianPoissonSolver || @assert all(v -> v.cuda_indexed_wavefront, algorithm)
        println("device_algorithm ",first(algorithm)," caps=",unique(records(:cuda_strong_strong_thread_cap)))
        for key in sort!(unique([r.consumer for r in receipts if occursin("launch",string(r.consumer))]))
            values=records(key)
            println("launch_config ",key," count=",length(values)," first=",first(values))
        end
    end
    flush(stdout)
    output = TaskOutput(artifact)
    lum = read(output,:luminosity; name="ip")
    @assert lum.turn==0:turns-1 && all(>(0),lum.value) && all(isfinite,lum.value)
    series=ntuple(2) do i
        sample=read(output,:snapshot;name=string("b",i))
        @assert length(sample.turn)==16*turns && sample.turn==repeat(0:turns-1;inner=16)
        @assert sample.particle_id==repeat(1:16;outer=turns)
        reshape.((sample.x,sample.px,sample.y,sample.py,sample.z,sample.pz),16,turns)
    end
    (;states=map(snap,pair),lum=lum.value,series)
end
