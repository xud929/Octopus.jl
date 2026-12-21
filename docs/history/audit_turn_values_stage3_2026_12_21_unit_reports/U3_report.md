## U3 — Policy resolution, measurement copies and effectiveness

**Scope and provenance.** Read the six assigned diffs against `13d2dd29` in the isolated review tree, including the metadata block of `src/tasks/strongstrong/interface.jl`. Traced their callers through the single- and two-beam task loops, `turn_buffer.jl`, `turn_plan.jl`, `turn_record.jl`, turn-source declarations, the corrector and crab-cavity realisers, and the relevant tests in `turn_modulation.jl`, `reference_preparation.jl` and `mpi.jl`. Compared with `docs/design/turn_values.md:622–639`. Read `AGENTS.md`, `docs/HANDOFF.md` and the audit protocol in full. Ran source searches and `git diff --check` on the assigned files with no diagnostics. No edits. Julia, CUDA, MPI, contract execution and timing were reserved for the driving session. All outputs below are predictions for reproduction.

### LEAD U3-1 [Moderate, confidence high] src/tasks/turn_plan.jl:309
Claim: A recompile that changes the tape width can misreport buffer bytes and later exceed the automatic budget.
Mechanism: `_same_turn_layout` permits changed arithmetic over unchanged inputs and fields. `_carry_turn_buffer!` preserves the old matrix and width (`turn_buffer.jl:297–301`). The receipt multiplies its column count by the new register width. At the next fill `_begin_chunk!` changes the register dimension without recomputing the automatic width (`turn_buffer.jl:234–236`).
Repro: Run the following with `julia --project=. --threads=4`. Expect `sizes = [48,48,48]`, `r.bytes = 96`, `r.recompiles = 1`. The one prepared chunk occupies 48 bytes.

```julia
using Octopus
struct U3Action{F} <: Octopus.AbstractBeamAction
    f::F
end
Octopus.apply_action!(a::U3Action,ctx::TrackingContext,rep) = (a.f(ctx.turn); nothing)
e = @knob u3.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
ref = ReferenceParticle(:proton; E0=e)
c = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(TURN,))
p = CPUThreadsExecutionPolicy(turn_value_buffer=:auto)
b = Beam(16,p,Float64;reference=ref,npart=1e10,emit=(1e-8,1e-9,1e-4),rng_id=61111)
sizes = Int[]
a = U3Action(n -> begin
    push!(sizes,sizeof(Octopus._turn_plan(t).buffer.data))
    n == 1 && set_param!(c,:phase,(0.01*TURN,))
end)
t = TrackingTask((c,);reference_program=ref,hooks=(a,),policy=p)
au = with_execution_audit(()->execute!(t,b;turns=3))
r = only(r.values for r in execution_receipts(au) if r.consumer === :turn_values)
@show sizes r.bytes r.recompiles
```

### LEAD U3-2 [Moderate, confidence high] src/tasks/turn_buffer.jl:146
Claim: A rejected generator admission can retain its allocated buffer in the cached plan.
Mechanism: Allocation precedes `_bind_generator!`. The cleanup scope starts after this refusal in `Tasks.jl:1669–1683` and `strongstrong/interface.jl:4518–4658`. The outer cleanup discards pending streams, leaving the matrix reachable.
Repro: `julia --project=. -e 'using Octopus; g=TurnValue((0.0 for i=1:4);name="g",nominal=0.0); t=TrackingTask((CorrectorSpec{Float64}(hkick=g),);policy=CPUThreadsExecutionPolicy(turn_value_buffer=:auto)); x=Octopus._contract_default_initial_rep(16); try execute!(t,x;start_turn=1,turns=128) catch e; @show e; end; @show sizeof(Octopus._turn_plan(t).buffer.data)'` predicts a start-turn rejection and 1,024 bytes retained, expected zero.

### LEAD U3-3 [Minor, confidence high] src/beam/Beam.jl:666
Claim: The storage-aware report drops a non-default MPI shard request from both task reports, a pre-existing neighbour issue.
Mechanism: The policy-only report includes `:shard` at `Policies.jl:1898`. The storage-aware method reconstructs only threads, ranks and buffer. The metadata validator also omits the shard default at `strongstrong/interface.jl:2924–2929`.
Repro: `julia --project=. -e 'using Octopus; p=MultiProcessExecutionPolicy(shard=:balanced,turn_value_buffer=7); x=Octopus._contract_default_initial_rep(16); println(map(r->count(e->e.name===:shard,r),(configuration_report(p),configuration_report(p,x),configuration_report(TrackingTask((DriftSpec(L=0.0),);policy=p),x).policy)))'` predicts `(1,0,0)`, expected `(1,1,1)`.

### LEAD U3-4 [Moderate, confidence med] src/tasks/turn_buffer.jl:189
Claim: Overlapping independent tasks can each reserve the full automatic budget if D9’s per-process limit covers overlapping windows.
Mechanism: The sum includes both beam plans of the current call and excludes other active windows in the same process. The suite checks a single window at a time.
Repro: Run after defining `U3Action` above. Expect 134,217,728 bytes of live row matrices at the second action, twice the stated budget. Both actions run before the first fill.

```julia
p = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=:auto)
rep() = Octopus._contract_default_initial_rep(16)
line() = (CorrectorSpec{Float64}(hkick=TURN),)
bytes(t) = sizeof(Octopus._turn_plan(t).buffer.data)
n = 8_388_608
stop = U3Action(_ -> begin
    @show bytes(outer) + bytes(inner)
    error("stop before fill")
end)
inner = TrackingTask(line();policy=p,hooks=(stop,),loss_report=false)
start = U3Action(_ -> execute!(inner,rep();turns=n))
outer = TrackingTask(line();policy=p,hooks=(start,),loss_report=false)
try execute!(outer,rep();turns=n) catch e; @show e; end
```

**Clean by inspection.** All three constructors preserve zero defaults, validate requests through `_turn_index`, and carry positive and automatic requests through resolution, MPI activation and CUDA segment replacement. The measurement fields preserve the variant and fork committed iterator state before stepping (`ExecutionMeasurement.jl:191–222`, `turn_buffer.jl:56–69`). The contract derives the executable policy set, compares all coordinates against ordered kicks, and requires actual fills `9, 9, 2, 1` for `0, 1, 7, :auto` plus an inactive static case (`Contracts.jl:1215–1273`). The suite checks both metadata drift and a corrupted fill counter (`contracts_metadata.jl:869–871,2211–2214`). Its nine-turn fixture never reaches the automatic memory ceiling.
