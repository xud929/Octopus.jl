# Compare identical Gaussian collisions with constant energies on
# numeric beams and constant programs. Programs that do not step
# warn once per window. The whole-call clock includes that warning.
# The refresh clock includes both rows, the two scales and rebuilding
# the typed solver, with no launches or particle movement.
using Octopus, SHA, Statistics
import CUDA
const O=Octopus
function setup(T,n,device,programmed,refs)
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    opts = programmed ? (;reference_programs=refs) : (;)
    pair = ntuple(i -> Beam(n,policy,T;reference=refs[i],npart=1.e8*i,
                             rng_id=91830+i,emit=(1e-7,2e-7,1e-6)),2)
    solver = GaussianPoissonSolver{T}(slicing=LongitudinalSlicing(nslices=1))
    ip = StrongStrongCollision(:timed;poisson_solver=solver)
    t = StrongStrongTask((ip,),(ip,);policy,record_turn_times=true,loss_report=false,opts...)
    audit = with_execution_audit(()->execute!(t,pair...;turns=2))
    receipts = execution_receipts(audit)
    hits = [r for r in receipts if r.consumer===:strong_strong_collision]
    @assert length(hits)==2 && all(r -> r.values.numeric_type===T && r.backend===backend_type(policy),hits)
    rows = [r.values for r in receipts if r.consumer===:turn_values]
    @assert length(rows)==2programmed && all(r -> r.fills==2,rows)
    return (;t,pair,solver)
end
function prepare(x,blocks,solvers,kicks,solver,n)
    total = zero(typeof(kicks.values[1].kbb1))
    for i in 1:n
        O._refresh_collision_turn!(x.t,blocks[1],blocks[2],x.pair...,kicks,i)
        active = O._with_collision_kicks(solver,kicks.values[1])
        total += active.kbb1+active.kbb2
    end
    return total
end
function measure(x)
    a = x.t.runtime_entries_cache1[][1]
    b = x.t.runtime_entries_cache2[][1]
    solvers = Any[x.solver,nothing]
    kicks = O._collision_handles(x.t,a,b,x.pair...,solvers)
    O._refresh_collision_turn!(x.t,a,b,x.pair...,kicks,0)
    call(n) = prepare(x,(a,b),solvers,kicks,x.solver,n)
    @assert isfinite(call(100)) && !iszero(call(100))
    bytes = minimum(@allocated(call(100)) for _ in 1:5)
    times = Float64[]
    for _ in 1:9
        start=time_ns()
        call(1000)
        push!(times,(time_ns()-start)/1000)
    end
    return bytes,times
end
function point(T,device)
    n = device ? 10^6 : 10^4
    set_global_rng!(seed=4123,method=:philox)
    refs = ntuple(i -> ReferenceParticle(:proton;E0=O._knob_define!(gensym(:cost),
                   TurnProgram([2.5e9+1e9*i]))),2)
    arms = ntuple(i -> setup(T,n,device,i==2,refs),2)
    bytes,refresh = measure(arms[2])
    wall = (Float64[],Float64[])
    times = (Float64[],Float64[])
    allocations = (Int[],Int[])
    for k in 0:8
        for i in (isodd(k) ? (1,2) : (2,1))
            x = arms[i]
            start = time_ns()
            alloc = @allocated execute!(x.t,x.pair...;turns=4)
            ns = (time_ns()-start)/4
            k==0 && continue
            push!(wall[i],ns)
            push!(times[i],median(turn_timings(x.t))*1.e9)
            push!(allocations[i],alloc)
        end
    end
    digests = map(arms) do arm
        state = [Array(c) for b in arm.pair for c in coordinate_arrays(b)]
        @assert all(c->all(isfinite,c),state)
        bytes2hex(sha256(reinterpret(UInt8,vcat(state...))))
    end
    @assert allequal(digests)
    samples(a) = join(a,",")
    fraction = 100median(refresh)/median(times[2])
    println(join((device ? "cuda" : "cpu",T,n,first(digests),bytes,median(refresh),fraction,
                  median.(times)...,median.(wall)...,minimum.(allocations)...,samples(refresh),
                  samples.(times)...,samples.(wall)...,samples.(allocations)...),'\t'))
    flush(stdout)
end

Base.include(Octopus,only(ARGS))

function point(T,device)
    n = device ? 10^6 : 10^4
    set_global_rng!(seed=4123,method=:philox)
    refs = ntuple(i -> ReferenceParticle(:proton;E0=O._knob_define!(gensym(:cost),
                   TurnProgram([2.5e9+1e9*i]))),2)
    arms = ntuple(i -> setup(T,n,device,i==2,refs),2)
    bytes,refresh = measure(arms[2])
    wall = (Float64[],Float64[])
    times = (Float64[],Float64[])
    allocations = (Int[],Int[])
    for k in 0:8
        for i in (isodd(k) ? (1,2) : (2,1))
            x = arms[i]
            start = time_ns()
            alloc = @allocated execute!(x.t,x.pair...;turns=4)
            ns = (time_ns()-start)/4
            k==0 && continue
            push!(wall[i],ns)
            push!(times[i],median(turn_timings(x.t))*1.e9)
            push!(allocations[i],alloc)
        end
    end
    digests = map(arms) do arm
        state = [Array(c) for b in arm.pair for c in coordinate_arrays(b)]
        @assert all(c->all(isfinite,c),state)
        bytes2hex(sha256(reinterpret(UInt8,vcat(state...))))
    end
    @assert allequal(digests)
    samples(a) = join(a,",")
    fraction = 100median(refresh)/median(times[2])
    println(join((device ? "cuda" : "cpu",T,n,first(digests),bytes,median(refresh),fraction,
                  median.(times)...,median.(wall)...,minimum.(allocations)...,samples(refresh),
                  samples.(times)...,samples.(wall)...,samples.(allocations)...),'\t'))
    flush(stdout)
end
for T in (Float32,Float64)
    refs=ntuple(i->ReferenceParticle(:proton;E0=O._knob_define!(gensym(:cost),TurnProgram([2.5e9,2.6e9,2.7e9]))),2)
    x=setup(T,256,false,true,refs)
    @show T measure(x)
end
