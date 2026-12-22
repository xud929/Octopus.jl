# Run with four threads, one NUMA node, on a quiet CUDA machine.
# A pair of accelerating cavities with a corrector between them.
# A constant-voltage arm and one using the same table at both placements
# must produce the same coordinates and the same references on every turn.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))

function profile_cost(cell,p,ref,ctx,n)
    start = time_ns()
    for _ in 1:n
        O._refresh_plan!(p,ref,0)
        if cell[] isa Tuple
            cell[] = O._segment_update(cell[],ctx)
        else
            O._refresh_segment!(cell[],ctx)
        end
    end
    return (time_ns()-start)/n
end
function benchmark_station(T, device)
    n = device ? 10^6 : 10^4
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    energy = @knob tv5cost.E = TurnProgram([2.5e9+n*1e6 for n in 0:60])
    ref = ReferenceParticle(:proton;E0=energy)
    v = TurnProgram([5e5];name="voltage")
    station(a) = ThinAcceleratingCavitySpec{T}(1e8;voltage=a)
    kick = CorrectorSpec{T}(hkick=1e-7)
    d = DriftSpec{T}(L=.01)
    build(a) = TrackingTask((station(a),kick,d,station(a));policy,reference_program=ref,
                             record_turn_times=true,loss_report=false)
    tasks = (build(5e5),build(v))
    data = ntuple(i -> T[1e-6*sin(.017*j+i) for j in 1:n],6)
    fresh() = Phase6DRep(map(a->device ? CUDA.CuArray(a) : copy(a),data)...)
    beams = (fresh(),fresh())
    for i in 1:2
        audit = with_execution_audit(()->execute!(tasks[i],beams[i];turns=2))
        r = only(r for r in execution_receipts(audit) if r.consumer === :turn_values)
        @assert r.backend == backend_type(policy)
        @assert r.values.sources == i && r.values.fills == 2
        @assert r.values.reference_program.profile === :per_cavity
        @assert r.values.reference_program.E0_last == 2.502e9
    end
    p,cell,ctx = preparation(tasks[2],beams[2],policy)
    raw,ready = device ? conversion_times(cell[]) : (missing,missing)
    for _ in 1:3
        profile_cost(cell,p,ref,ctx,100)
    end
    bytes = minimum(@allocated(profile_cost(cell,p,ref,ctx,100)) for _ in 1:5)
    host = median(profile_cost(cell,p,ref,ctx,1000) for _ in 1:9)
    O._restore_plan!(p)
    times,wall,digest = windows(tasks,beams,6,6)
    _,single,digest1 = windows(tasks,beams,1,6)
    share = 100host/median(times[2])
    samples(x) = join(round.(Int,x),',')
    println(join((device ? "cuda" : "cpu",T,n,bytes,host,raw,ready,median.(times)...,share,
                  median.(wall)...,median.(single)...,digest,digest1,
                  samples.(times)...,samples.(wall)...,samples.(single)...),'\t'))
    flush(stdout)
end
println(stderr, VERSION," ",pathof(O)," ",CUDA.name(CUDA.device())," workers=",Threads.nthreads(:default))
println(join(split("backend precision n bytes100 refresh_ns raw_ns ready_ns fixed_ns live_ns host_pct fixed_wall_ns live_wall_ns fixed_single_ns live_single_ns digest short_digest fixed_turns live_turns fixed_windows live_windows fixed_singles live_singles"),'\t'))
for d in (false,true), T in (Float32,Float64)
    benchmark_station(T,d)
end
