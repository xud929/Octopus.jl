# Julia 1.12, 1 or 4 threads. Compare outputs, phase-space coordinates,
# status and receipts before accepting a change of worker count.
using Octopus, SHA
function run_case(T, k, method)
    threads = Threads.nthreads(:default)
    policy = CPUThreadsExecutionPolicy(;threads,turn_value_buffer=k)
    set_global_rng!(seed=81,method=method)
    id1, id2 = 9120499, 9120502
    walk = RandomWalk(1e-6; rng_id=id1, lane=1)
    drift = OrnsteinUhlenbeck(1e-5, 2.5; rng_id=id2, lane=2)
    art = RunArtifact(;storage=:memory,capacity=3,record_turn_values=true,append=true)
    E = @knob tv5thread.E0 = TurnProgram([2.5e9+1e6*n for n in 0:40])
    ref = ReferenceParticle(:proton;E0=E)
    line = (ThinAcceleratingCavitySpec{T}(4e8;voltage=6e5+1e7*walk),
            ThinCrabCavitySpec{1,T}(394e6; strengthX=(1e-4,),phase=(walk+drift,),x_pitch=walk*0.1,ref_tilt=drift),
            CorrectorSpec{T}(hkick=delay(walk,2),x_offset=walk),
            ThinAcceleratingCavitySpec{T}(4e8;voltage=4e5-1e7*walk))
    t = TrackingTask(line; reference_program=ref, policy,artifact=art,loss_report=false)
    r = Phase6DRep(ntuple(i->T[sin(i+j*0.001)*1e-5 for j in 1:10000],6)...)
    for n in (9,31)
        rs = execution_receipts(with_execution_audit(()->execute!(t,r;turns=n)))
        @assert any(e->e.consumer === :cpu_logical_workers && e.values.workers == threads,rs)
        tr = only(e.values for e in rs if e.consumer === :turn_values)
        @assert tr.requested_turn_value_buffer === k
        @assert tr.fills == cld(n,k === :auto ? n : max(k,1))
        @assert tr.reference_program.profile === :per_cavity
        stochastic = filter(s->haskey(s,:method),tr.source_metadata)
        @assert Set(s.rng_id for s in stochastic) == Set((id1,id2)) && count(s->get(s,:delay,0)==2,stochastic) == 1 && all(s->s.method == method && s.seed == 81,stochastic)
    end
    records = turn_value_provenance(art)
    @assert getproperty.(records,:rows) == [9,31]
    digest(xs) = bytes2hex(sha256(reinterpret(UInt8,xs)))
    series = reduce(vcat, [vec(a) for rec in records for a in (rec.values,rec.fields)])
    coords = vcat(coordinate_arrays(r)...)
    @assert all(isfinite,coords) && all(isfinite,series)
    pair = digest(series), digest(coords)
    println(join((threads,T,method,k,pair...),'\t'))
    return pair
end
for T in (Float32,Float64), method in (:philox,:splitmix)
    @assert allequal([run_case(T,k,method) for k in (0,1,7,:auto)])
end
