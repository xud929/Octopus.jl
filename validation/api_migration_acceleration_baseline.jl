#=
Starting-tree acceleration/beam-beam ownership witness for the API migration.
CPU-only; both precisions. Run in package mode:
  julia --project=. --threads=4 validation/api_migration_acceleration_baseline.jl result/api-acceleration
Records initial/final coordinates, actual kick receipts, the accelerating map's
exit reference, and the counterfactual scale through the real consumer with
the existing typed-input conversion. The counterfactual is never tracked.
Stage 7 of turn values uses the chain exit at a downstream collision.
Compare the observed scale with a new numeric beam there and retain the
old construction-energy comparison separately. Since the turn-value audit of
2026-12-22 the weak-strong witness also kicks at the chain exit (it stayed at
the entrance energy until then, a factor 1.04 here). The entrance scale is
kept as the counterfactual. The unprogrammed single-pass restriction remains.
Also inventories the strong-strong task's current repeated-pass admission;
acceptance here is an observed defect candidate, not a physical endorsement.
API migration stage 4 (plan 2.6): the strong-strong counterfactual is a real `Beam` built on the
exit-energy reference (stage 0 handed the consumer a duck-typed named tuple, which a consumer
typed on `Beam` cannot take); the five typed values the consumer reads are the surrogate's, both
trees storing T(exit_energy) for its E0, so the recorded numbers are unchanged. The typed E0 is
read through `typed_params`, the `params` field where the tree's `Beam` stores one and the derived
view's internal `_beam_scalars` where it does not (stage 4B-3 on): one spelling on every tree.
API migration stage 7 (ruling 50): each case also records `map_exit_E0_chain`, the chain's exit energy as the
executor's transition derives it since stage 6 -- `_accelerating_exit_pair` on the compiled values converted
to Float64, times the reference's `mc2` (a function both trees hold) -- so the new tree's
`recorded_reference_E0` has an exact expectation in both precisions (`map_exit_E0`, `Float64(gamma1) * mc2`,
differs from it by the Float32 rounding of the compiled `gamma1` in a Float32 record). A recorded addition;
no recorded value changes.
API cleanup (plan step 2, owner decision 6, 2026-12-05): the `Beam` keyword `sigma` and property `params` are
removed and refused by name. The beams take `emit = sigma .^ 2 ./ beta` at the unit default beta, `.^ 2` alone
(each size round-trips bit for bit in both precisions, so every recorded coordinate is unchanged), and
`typed_params` reads the derived view's `_beam_scalars` alone: the field branch served the trees before stage
4B-3, which this live copy no longer runs on (its emit spelling needs the current tree; an archive tree's arm is
regenerated with the copy recorded beside its record).
=#
using Octopus, TOML, SHA
const OUTDIR=abspath(isempty(ARGS) ? "result/api-acceleration" : only(ARGS))
mkpath(OUTDIR)
const CPU=CPUThreadsExecutionPolicy(threads=4)
const REF1=ReferenceParticle(:proton;E0=2.5e9)
const REF2=ReferenceParticle(:electron;E0=10e9)
coords(b)=collect(map(a->Array(a),coordinate_arrays(b)))
typed_params(b)=Octopus._beam_scalars(b)
function make_beams(T)
    set_global_rng!(seed=123456789,method=:philox)
    (Beam(17,CPU,T;reference=REF1,npart=1e10,emit=(1e-3,5e-4,1e-2).^2,rng_id=88101),
     Beam(23,CPU,T;reference=REF2,npart=2e10,emit=(1e-3,7e-4,2e-2).^2,rng_id=88102))
end
function execute_audited(task,beams;turns=1)
    audit=ExecutionAudit()
    with_execution_audit(audit) do
        execute!(task,beams...;turns)
    end
    execution_receipts(audit)
end
for T in (Float32,Float64)
    acc=ThinAcceleratingCavitySpec{T}(1.3e9;reference=REF1,voltage=1e8)
    runtime=compile_runtime(acc)
    exit_energy=Float64(runtime.gamma1)*REF1.mc2
    exit_energy_chain=Octopus._accelerating_exit_pair(Float64(runtime.strength),Float64(runtime.phase),
                                                      Float64(runtime.beta0),Float64(runtime.gamma0))[2]*REF1.mc2
    strong=GaussianStrongBeamSpec{T}(;charge=-1,npart=1e9,beta=(1.0,1.0),sigma=(1e-3,1e-3),ns=1,sigz=1e-2)
    b1,b2=make_beams(T)
    initial=coords(b1)
    ws=TrackingTask((acc,strong);policy=CPU)
    receipts=execute_audited(ws,(b1,))
    weak=only(r for r in receipts if r.consumer===:strong_beam_scale).values
    used=only(weak.elements).kbb
    scale_at(E)=Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS=>
            merge(Octopus._strong_beam_factors(b1),(;E0_current=Float64(T(E))))) do
        compile_runtime(strong).thin.kbb
    end
    live,frozen=scale_at(exit_energy_chain),scale_at(REF1.E0)
    @assert used===live && frozen!=live
    ws_record=Dict("initial"=>initial,"final"=>coords(b1),"used_kbb"=>used,"counterfactual_frozen_kbb"=>frozen,
        "ratio_frozen_to_live"=>frozen/live,"recorded_reference_E0"=>b1.reference.E0,"typed_E0"=>typed_params(b1).E0,
        "map_exit_E0"=>exit_energy,"map_exit_E0_chain"=>exit_energy_chain,"map_gamma1"=>runtime.gamma1,"map_beta1"=>runtime.beta1,"map_rho"=>runtime.rho,
        "next_turn"=>ws.next_turn[],"scale_receipt"=>repr(weak;context=:limit=>false))
    b1,b2=make_beams(T)
    initial_ss=[coords(b1),coords(b2)]
    solver=GaussianPoissonSolver{T}(;slicing=LongitudinalSlicing(nslices=1))
    ip=StrongStrongCollision(:after_gain;poisson_solver=solver)
    frozen_ss=Octopus._strong_strong_kbb1(solver,b1,b2)
    ss=StrongStrongTask((acc,ip),(ip,);policy=CPU)
    ss_receipts=execute_audited(ss,(b1,b2))
    collision=only(r for r in ss_receipts if r.consumer===:strong_strong_collision).values
    # A Beam on the exit-energy reference (header, stage 4): b1's charge, rest
    # energy and population, the classical radius derived from the same rest
    # energy, its distribution b1's own; it is never tracked and no map changes.
    exit_reference=ReferenceParticle(;charge=REF1.charge,mc2=REF1.mc2,E0=exit_energy_chain)
    hypothetical=Beam(17,CPU,T;reference=exit_reference,npart=Float64(typed_params(b1).npart),
                      emit=(1e-3,5e-4,1e-2).^2,rng_id=88101)
    live_ss=Octopus._strong_strong_kbb1(solver,hypothetical,b2)
    @assert collision.kbb1 === live_ss && frozen_ss != live_ss && collision.E0_1 == exit_energy_chain
    ss_record=Dict("initial"=>initial_ss,"final"=>[coords(b1),coords(b2)],"used_kbb1"=>collision.kbb1,
        "used_kbb2"=>collision.kbb2,"counterfactual_frozen_kbb1"=>frozen_ss,"ratio_frozen_to_live"=>frozen_ss/live_ss,
        "recorded_reference_E0"=>b1.reference.E0,"typed_E0"=>typed_params(b1).E0,"map_exit_E0"=>exit_energy,
        "map_exit_E0_chain"=>exit_energy_chain,"next_turn"=>ss.next_turn[],"collision_receipt"=>repr(collision))
    b1,b2=make_beams(T)
    repeated=StrongStrongTask((acc,ip),(ip,);policy=CPU)
    err=try execute!(repeated,b1,b2;turns=2);nothing catch error;error end
    repeat_record=Dict("accepted"=>err===nothing,"error"=>err===nothing ? "none" : sprint(showerror,err),
        "next_turn"=>repeated.next_turn[],"final"=>[coords(b1),coords(b2)],"reference_E0"=>b1.reference.E0)
    record=Dict("precision"=>string(T),"source"=>pathof(Octopus),"julia"=>string(VERSION),
        "driver_sha256"=>bytes2hex(sha256(read(@__FILE__))),"weak_strong"=>ws_record,"strong_strong"=>ss_record,
        "repeated_strong_strong"=>repeat_record)
    open(io->TOML.print(io,record;sorted=true),joinpath(OUTDIR,"acceleration_$(T).toml"),"w")
    println("ACCELERATION-BASELINE type=$(T) ws_ratio=$(used/live) ss_ratio=$(collision.kbb1/live_ss) repeated_ss_accepted=$(err===nothing)")
end
println("ACCELERATION-BASELINE COMPLETE")
