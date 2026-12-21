using Octopus, Test
const entry = ReferenceParticle(:proton; E0=2.5e9)
function chain_trial(T, q; artifact=nothing)
    set_global_rng!(seed=123456789, method=:philox)
    policy=CPUThreadsExecutionPolicy(threads=4)
    ring = ThinRFCavitySpec{T}(; harmon=7, voltage=8e5)
    accel = ThinAcceleratingCavitySpec{T}(1.3e9; voltage=1e8*q, phase=q/4)
    second = ThinAcceleratingCavitySpec{T}(8.2e8; voltage=2e7)
    line = (DriftSpec{T}(L=2.),ring,BeamLine("C",accel,ring; x_offset=2e-5),second,ring)
    task = TrackingTask(line; policy, loss_report=false, artifact)
    b = Beam(17,policy,T; reference=entry,npart=1e10,emit=(1e-8,1e-9,1e-4),rng_id=61120)
    audit = with_execution_audit(()->execute!(task,b))
    ref = only(r.values for r in execution_receipts(audit) if r.consumer === :beam_references)
    @assert ref.current.value == b.reference.E0
    return b.reference.E0, map(Array,coordinate_arrays(b))
end
function ap_trial(T,limit; artifact=nothing)
    policy = CPUThreadsExecutionPolicy(threads=4)
    a = ApertureSpec{T}(;x_limit=limit, name="jaw",ref_tilt=0.01)
    task = TrackingTask((ApertureSpec{T}(;x_limit=1.0),BeamLine("C",a;x_offset=1e-6));policy,artifact,loss_report=false)
    rep=Phase6DRep(T[1e-4,2e-3],(zeros(T,2) for _ in 1:5)...)
    execute!(task,rep;turns=2)
    return loss_counts(loss_record(task))
end
for T in (Float32,Float64)
    a,b = chain_trial(T,0.25),chain_trial(T,0.75;artifact=RunArtifact(;storage=:memory))
    @assert a[1]!=b[1] && a[2]!=b[2]
    println(T," exit ",a[1]," -> ",b[1])
    @assert ap_trial(T,0.003)==[0,0] && ap_trial(T,0.001; artifact=RunArtifact(;storage=:memory))==[0,1]
    for (f,v) in ((chain_trial,TurnValue([0.75];nominal=0.25,name="gain")),
                  (ap_trial,TurnValue([0.003,0.001];nominal=0.003,name="limit")))
        try
            println(f(T,v;artifact=RunArtifact(;storage=:memory)))
        catch err
            println(T," ",sprint(showerror,err))
        end
    end
end
