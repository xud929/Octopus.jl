# U3 — Moving frames on prepared execution paths

## Declared scope and provenance

Independent reading unit, targeted neighbour audit under AGENTS.md “Audit, correctness review, or post-campaign neighbour audit”, on main 4383edad8de57c17311ab52cf6589f9d16c1c769 plus the working-tree stage 4 changes. Hypothesis declared before the source read. A zero/nonzero or mixed frame transition can leave stale updates on a prepared path, escape CUDA preflight, or change traversal of mutable strong beams. Reference is fresh numeric construction and D5, D6, D10 and D16 of docs/design/turn_values.md.
Read all changes in src/track/phase6d_track.jl, src/elements/turn_modulated.jl, src/tasks/turn_segments.jl and the host face code of src/tasks/turn_placement.jl. Trace adjacent task, observer, MPI, strong beam, luminosity and CPU/CUDA preparation and execution paths selectively. Check traversal order and coverage against the ordinary frame composition. Exclude independent beam-force or survey derivations, performance measurement, and edits. No Julia execution during the orchestrator's benchmarks. Only read-only probes of the repository.

## Leads for independent reproduction

The leads describe source as first read. Numbers in the Julia probes are predictions. No Julia result in this report is an execution result.

### LEAD U3-1 [Major, confidence high] src/tasks/Tasks.jl:2319
Claim: A program-triggered recompile can put a Gaussian behind a new static frame after isolated luminosity admission and silently lose the second CPU artifact row.
Mechanism: The initial version checked hidden beams once at 2143–2156. The recompile at 2308–2324 rebuilt the list with `live_beams = art === nothing ? () : _strong_beams_of(live_elems)` and no second isolation check. A zero static offset leaves a bare beam, a nonzero one introduces a MisalignedElement. Only a bare beam requests an IsolatedSegment at 4288–4294 and 4385–4386. CPU fused tracking drops that beam's luminosity (src/elements/strong_beam.jl:1428–1438). The positive filter at 2353 then omits the new object's zero. This is a pre-existing interaction between static placement, the programmed reference and the recorder.
Repro: Run the following in a fresh process. On the first tree expect [0] for :isolated and [0, 1] for :fused. A corrected :isolated route should refuse by name before the wrapped turn. The direct precedent for the hook is test/suite/reference_preparation.jl:962–999.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus
struct U3Move <: Octopus.AbstractBeamAction end
function Octopus.apply_action!(::U3Move, ctx::TrackingContext, rep)
    ctx.turn == 1 && set_knob!("u3offset.dx", 1e-5)
    nothing
end
energy = @knob u3offset.E0 = TurnProgram([2.5e9,2.51e9,2.52e9])
dx = @knob u3offset.dx = 0.0
ref = ReferenceParticle(:proton; E0=energy)
p = CPUThreadsExecutionPolicy(threads=1)
for route in (:fused,:isolated)
    set_knob!("u3offset.dx",0.)
    g = GaussianStrongBeamSpec(; kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1,x_offset=dx)
    art = RunArtifact(; storage=:memory, record_turn_values=true)
    t = TrackingTask((g,); artifact=art, policy=p, hooks=(U3Move(),),
                     reference_program=ref, luminosity_tracking=route, loss_report=false)
    b = Beam(16,p,Float64; reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4))
    execute!(t,b;turns=2)
    @show route read(TaskOutput(art),:luminosity;name="strong_beam_1").turn
end
JL
```

### LEAD U3-2 [Moderate, confidence high] src/knowledge/Knowledge.jl:3404
Claim: A moving placement alone can silence the static body's curved-solenoid convergence, ignored fringe integral and drift-kick step warnings.
Mechanism: The initial guard was `nominal = if request !== nothing && request.dynamic && _TURN_BUILD[] !== nothing`. It set _TURN_NOMINAL_COMPILE and thereby suppressed the three warnings at src/elements/solenoid.jl:666 and src/elements/lattice_magnets.jl:2991,3161. For placement-only motion the body is static, so src/tasks/turn_placement.jl:60–66 returned the nominal without a body realiser. There is no later warning from solenoid.jl:756–758 or lattice_magnets.jl:4475–4483. The solenoid's q is 1 × 0.8 / (2 × 1) = 0.4. Divergence rejection still runs at q ≥ 1. This is a stage 4 interaction with D6.
Repro: Run this comparison. Predicted warning counts in order are (1,1) then (0,0) before correction. The mixed body precedent is test/suite/reference_preparation.jl:2119–2136. This probe does not exercise the drift-kick warning.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus, Test
for dx in (0.,1e-5*TURN)
    line = (DriftSpec(L=1.,fint1=1.,x_offset=dx),
            SolenoidSpec(L=1.,ks=.8,h=.01,nst=1,x_offset=dx))
    rep = Phase6DRep(ntuple(_ -> [0.],6)...)
    logs, _ = Test.collect_test_logs(() -> execute!(TrackingTask(line;loss_report=false),rep;turns=2))
    @show map(s -> count(l -> occursin(s,string(l.message)),logs),
              ("feed the hard-edge","not converged"))
end
JL
```

### LEAD U3-3 [Major, confidence high] src/track/phase6d_track.jl:956
Claim: A turn with an empty CUDA representation can cache a plan that skipped preflight and allow an action to move the next nonempty beam before the wrapped kernel's launch refusal.
Mechanism: `length(rep) == 0 && return nothing` exits the whole-line preflight. The outer task caches the plan anyway (src/tasks/Tasks.jl:4164–4176) with a hook and diagnostics key (3871–3882). Without an aperture, derived scale or reference dependency, changing the number of particles need not recompile the line (2590–2655,2813–2818). On reuse the plan lookup at 2269 precedes the action but never re-enters preflight. The per-segment length check at src/tasks/turn_segments.jl:153–160 triggers a fresh preflight only at execution, after the action. The strong-strong sibling also preflights on a plan miss at src/tasks/strongstrong/interface.jl:5395–5403. This cache issue predates moving frames.
Repro: Run the CUDA probe on a machine whose wrapped kernel leaves at least one larger legal hardware thread count. The fresh task should refuse with px=0.0, the reused task is predicted to refuse with px=1e-6. The test/suite/cuda.jl:1818–1821,1904–1967 precedent checks a first nonempty run.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus
const O = Octopus
const CU = O.CUDA
struct U3Kick <: O.AbstractBeamAction end
function O.apply_action!(::U3Kick, ctx::TrackingContext, rep)
    length(rep) == 0 || (rep.px .+= 1.0e-6)
    nothing
end
rep(n) = Phase6DRep(ntuple(_ -> CU.zeros(Float64,n),6)...)
g = GaussianStrongBeamSpec(; kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1,x_offset=1e-5*TURN)
k = first(O._cuda_wrapped_strong_beam_kernel(rep(1),compile_runtime(g),TrackingContext()))
over = 32*(div(CU.maxthreads(k),32)+1)
@assert over <= CU.attribute(CU.device(),CU.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK)
p = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=over))
for warm in (false,true)
    t = TrackingTask((g,); policy=p,loss_report=false,hooks=(U3Kick(),))
    warm && execute!(t,rep(0))
    r = rep(1)
    try
        execute!(t,r)
    catch e
        @show sprint(showerror,e)
    end
    @show warm Array(r.px) t.next_turn[]
end
JL
```

### LEAD U3-4 [Moderate, confidence high] src/track/phase6d_track.jl:957
Claim: Changing the scoped loss mask reuses the CUDA preflight decision for another wrapped strong-beam kernel specialization.
Mechanism: The cache key is `(policy.device, policy.threads, policy.segments, typeof(rep), typeof(elems), typeof(turns), typeof(ctx))`. The launch takes a further argument, `mask = active_live_mask()` (src/track/strong_beam_track.jl:682–683), with two distinct types (src/beam/Beam.jl:402–404,438,478–486). _cuda_coupling_cases covers varying covariances but preflights only the current mask (src/track/phase6d_track.jl:1003–1009). A launch still checks maxthreads at src/track/strong_beam_track.jl:728. A different register limit could therefore refuse after earlier work. The outer plan cache in U3-3 also bypasses the check. This is a pre-existing specialization gap. A difference in register ceilings is unmeasured.
Repro: On CUDA, run the following in a fresh Julia process. Predict two distinct mask types and just one preflight-cache insertion for both. Inspect the printed ceilings before making any stronger claim. A correction that deliberately preflights both masks on a single cache miss could also be sound.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus
const O = Octopus
const CU = O.CUDA
r = Phase6DRep(ntuple(_ -> CU.zeros(Float64,1),6)...)
w = compile_runtime(GaussianStrongBeamSpec(;kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),
                                           ns=1,x_offset=1e-5*TURN))
ctx = TrackingContext()
p = O._resolve_execution_policy(CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32)),r)
before = length(O._CUDA_PREFLIGHT_CHECKED)
for active in (false,true)
    allow_lost_particles(;enabled=active) do
        O._cuda_preflight!(r,(w,),1,p,ctx)
        kernel, _, _, _, mask = O._cuda_wrapped_strong_beam_kernel(r,w,ctx)
        @show typeof(mask) CU.maxthreads(kernel) length(O._CUDA_PREFLIGHT_CHECKED)-before
    end
end
JL
```

### LEAD U3-5 [Major, confidence high] src/tasks/Tasks.jl:2204
Claim: Validation failure on the first moving-frame row of an append replay can discard earlier luminosity or probe rows before the first tracking operation.
Mechanism: In this revision `art === nothing || commit_run_artifact!(art)` precedes plan preflight (2269,2291) and `_refresh_plan!(tv, ramp, turn)` (2299). The strong-strong twin commits at src/tasks/strongstrong/interface.jl:4623 before 4984,4992–4994. src/tasks/RunArtifact.jl:2728–2746 immediately truncates at first_turn - 1. A live offset finite in Float64 but overflowing Float32 reaches the turn refusal in src/tasks/turn_plan.jl:28–31. This is a pre-existing ordering seam. The relevant promise concerns replayed data and cursors, distinct from retaining a new ledger row for an interrupted window (docs/design/run_artifact.md:683–696 and src/tasks/RunArtifact.jl:2699–2718).
Repro: The following replay should refuse turn 0 for an invalid offset. Predict [0,1] before the replay and an empty axis afterwards on the uncorrected tree. A continuation preserving existing rows should report [0,1] both times. The second run's tracking coordinates should stay unchanged.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus
a = RunArtifact(; storage=:memory,append=true,record_turn_values=true)
g = GaussianStrongBeamSpec{Float32}(; kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1)
p = CPUThreadsExecutionPolicy(threads=1)
build(x) = TrackingTask((DriftSpec{Float32}(L=1.,x_offset=x),g);
                        policy=p,artifact=a,loss_report=false)
rep() = Phase6DRep(ntuple(i -> Float32[i*1e-5],6)...)
rows() = read(TaskOutput(a),:luminosity;name="strong_beam_1").turn
execute!(build(0.),rep();turns=2)
@show rows()
b = rep()
try
    execute!(build(TurnValue([1e100];name="offset",nominal=0.)),b;start_turn=0,turns=1)
catch e
    @show sprint(showerror,e)
end
@show rows() coordinate_arrays(b)==coordinate_arrays(rep())
JL
```

### LEAD U3-6 [Unconfirmed, confidence med] src/tasks/turn_placement.jl:80
Claim: A rank-local failure of moving-frame nominal validation could strand peers before the common window vote if nominal declarations differ between ranks.
Mechanism: `frame = initial(nothing,nothing)` can throw `ArgumentError("nonfinite placement frame in $T")` at line 39. The single-beam route compiles the nominal map at src/tasks/Tasks.jl:1626 before policy activation at 1643 and shard resolution at 1669. The strong-strong route also compiles before the shared admission call (src/tasks/strongstrong/interface.jl:4507–4524). The catch and vote at src/tasks/turn_buffer.jl:218–245 therefore only cover later errors. This lead requires mismatched nominal declarations, outside the ordinary assumption of a common lattice. A divergent function output at consumption does have a vote.
Repro: Run this local two-input probe to distinguish the compile-time boundary from turn validation. Predicted result is one successful compile for nominal 0.0 and one refusal for 1e100, before any collective is possible. Confirm the distributed consequence separately with a bounded two-rank harness or a collective spy. No hang was measured here.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus
for nominal in (0.0,1e100)
    x = TurnValue([0.];name="offset",nominal)
    task = TrackingTask((DriftSpec{Float32}(L=1.,x_offset=x),);
                        policy=MultiProcessExecutionPolicy(ranks=2),loss_report=false)
    try
        Octopus._runtime_entries(task)
        @show nominal :accepted
    catch e
        @show nominal sprint(showerror,e)
    end
end
JL
```

## Follow-up read during concurrent development

- U3-1 was reported against the initial working copy of src/tasks/Tasks.jl (blob 995e892e). A later read found _check_luminosity_isolation both at entry and on the recompile in src/tasks/Tasks.jl:2120,2283,4311–4327. This addresses the identified missing check in source. Its runtime outcome is for the coordinator to verify.
- U3-2 was reported against the initial working copy of src/knowledge/Knowledge.jl (blob cde8720a). A later read found `(!request.moving || _has_turn_body(spec))` at 3405 and src/tasks/turn_plan.jl:103–104. This removes the suppression for a static magnet body with a moving placement. No runtime warning count was measured here.

## Clean list and checks against the reference

The following are source comparisons, with no inferred test passes.

- **D5 and the split CPU map.** The reference has a design roll enclosing the alignment enclosing the body (src/knowledge/Knowledge.jl:3412–3416). Reading the two static transforms yields the application order R(c,s), entry frame, body, exit frame, R(c,−s) (src/elements/ref_tilt.jl:104–142, src/elements/misalignment.jl:599–631). Removing a zero roll or alignment simply deletes its two steps. Both flags are carried as Bool on a moving frame and as Nothing on static wraps. src/tasks/turn_placement.jl:22–49,107–133 uses that precise order, skipping the corresponding pair for inactive flags. src/track/phase6d_track.jl:232–251 keeps short chains intact and splits an oversized moving assembly into two live faces around the body. The faces read the cell on each call. Even when an assembly has no other dynamic body slot and _line_active returns false, plan refresh happens before the face calls (src/tasks/turn_segments.jl:139–148,245). This resolved the initial suspicion that an empty slot list alone would stale the outer faces. Checking order required no rederivation of the beam or survey equations.
- **D5 and D10, mixed inputs.** The ownership walk visits each nested inner once (src/elements/turn_modulated.jl:151–156). The moving update uses the task-bound body and a separate current frame (src/tasks/turn_placement.jl:45–49). A host slot recursively strips TurnModulated while preserving both flags, as do device-entry conversion and Adapt (src/tasks/turn_segments.jl:12–18,80–95, src/track/phase6d_track.jl:808–812). This agrees with the short CPU caller and the luminous forwards at src/elements/turn_modulated.jl:55–63. The host and device capture neither the generator state nor another source evaluation in these paths.
- **CUDA, ordinary single-context preparation.** The same walker partitions preflight and mixed execution (src/track/phase6d_track.jl:591–597,993–1016,1198–1223, src/tasks/turn_segments.jl:178–219). An unchanged frame type does not imply an unchanged frame value. _refresh_type identifies TurnModulated immediately, including when nested in frames or composites (src/tasks/turn_plan.jl:362–369). Fused pieces patch their current values, and a lifted wrapper is updated before execution. One variable covariance has two preflight tags. Several varying covariances retain the variable form in one kernel (src/track/strong_beam_track.jl:363–385). This comparison assumes a nonempty beam and an unchanged execution context. U3-3 and U3-4 cover two exceptions.
- **D5, mutable strong beams.** The body remains the live object (src/tasks/turn_plan.jl:145–153). Binding and restoration write its fields and copy existing slice storage in place (src/elements/strong_beam.jl:3381–3447). The strong-beam collector, CPU luminosity and wrapped CUDA results use the same depth-first order through the current inner and CompositeLine (src/track/strong_beam_track.jl:17–29,297–316,671–684,714–737, src/track/fused_track.jl:74–107, src/tasks/Tasks.jl:4454–4476). Device views are rebuilt and Gaussian vectors uploaded under the identity-keyed workspace (src/track/strong_beam_track.jl:475–485,506–525,554–564). An artifact with a directly moving strong beam already meets the wrapped-isolation refusal, even if the nominal offset is zero. CPU fused tracking accepts the wrapped luminosity route. CUDA explicitly refuses the fused artifact route. See also U3-1 for static recompiles.
- **D6 and D16, row consumption.** The prepared loop, fast fallback, hook-selected segments and two strong-strong lines refresh their plans before particle traversal (src/tasks/turn_segments.jl:139–148, src/tasks/Tasks.jl:2463–2512,2269–2303,4385–4416, src/tasks/strongstrong/interface.jl:4984–5006). The initial general loop ran task actions first, as the design's section 4.3 specifies. Both lines validate before either strong-strong beam tracks. Turn-series rows follow tracking at src/tasks/Tasks.jl:2303 and src/tasks/strongstrong/interface.jl:5037. Hooks select cached segments, not independent generators. Per-window cleanup restores nominal cells in finally blocks (src/tasks/Tasks.jl:1684, src/tasks/strongstrong/interface.jl:4661–4664, src/tasks/turn_plan.jl:201–213). See U3-5 for replay ordering.
- **Supported MPI paths.** On an admitted common line, realiser failures enter the failure vote before the segment loop (src/tasks/turn_plan.jl:269–319). The paired buffer orders beam 1 then beam 2 for each row and stores only the completed prefix (src/tasks/turn_buffer.jl:252–337). The schedule decisions and shard-specific particle indices match the two task loops at src/tasks/Tasks.jl:1984–2003,2245–2271 and src/tasks/strongstrong/interface.jl:4952–4994. U3-6 concerns earlier compilation.

## Coverage ledger

All inspection was performed directly by reading unit U3. No further unit was delegated. The repository was changing concurrently. The basis was `git rev-parse HEAD`, `git status --short`, `git diff 4383edad -- <paths>`, numbered source reads, repository-wide symbol searches under src and selected searches in tests and docs. The initial SHA-256 values from `sha256sum` identify the four assigned files.

| Source | Depth |
|---|---|
| src/track/phase6d_track.jl | Full, 1–1336. SHA-256 4d55fb5d197a1aaa21d92fc4604e752c5bfd784a2215114259bd870eacfdaf9b |
| src/elements/turn_modulated.jl | Full, 1–164. SHA-256 2c687b845623ff8d729cdc2d80f36da4ec6f79b2991bbf4ae278980f9eed5008 |
| src/tasks/turn_segments.jl | Full, 1–246. SHA-256 cdd887cdd54bffd0e8464904f67941f73376819130324bbba7f98d0af6c46f30 |
| src/tasks/turn_placement.jl | Full, 1–216 on the initial version. Re-read through 217 including the unchanged face logic at 107–133. SHA-256 52940913f2d7a9b356439b44eca2d84e10dd0439609482b95327bd8caa239729 then fa0e6ad0278b4eda993d09c9eb3a705254427df7e93d8429b6c6a5cf55900640 |
| src/tasks/Tasks.jl | Targeted. Storage and window admission, fast and general loops, callbacks, recompile, bindings, explicit cuts, plan keys, luminosity and segment execution. Citations use the identified version for U3-1 and the later version elsewhere. |
| src/tasks/strongstrong/interface.jl | Targeted. Window, checks, cleanup, turn and collision ordering, cached plans and block construction at 4437–4560,4616–4677,4952–5070,5360–5523. |
| src/tasks/turn_plan.jl, src/tasks/turn_record.jl, src/tasks/turn_buffer.jl, src/tasks/reference_program.jl | Targeted. Ownership, lowering, reference links, source layout, buffering, refresh, MPI votes, restore and stale tests. |
| src/tasks/ParticleTunes.jl, src/tasks/PhaseSpaceReset.jl, src/tasks/BeamObservers.jl, src/tasks/RunArtifact.jl | Targeted. Nested task-only detection, schedule and action dispatch, artifact start, commit and replay. |
| src/track/strong_beam_track.jl, src/track/fused_track.jl | Targeted CPU/CUDA strong-beam collection, adaptation, launch, reduction and masking. Fused traversal read in full. |
| src/track/Track.jl, src/track/radiation_track.jl, src/tasks/BPMObserver.jl | Symbol inventory only. |
| src/knowledge/Knowledge.jl, src/knobs/Knobs.jl, src/knobs/turn_values.jl, src/lattice/composition.jl | Targeted. Compile dispatch, nominal and static resolution, changed composition boundary. |
| src/elements/beam_line.jl, src/elements/ref_tilt.jl, src/elements/misalignment.jl, src/elements/strong_beam.jl, src/elements/solenoid.jl, src/elements/lattice_magnets.jl | Targeted. Frame construction and application, line compilation, live mutable state, warnings. Other element files matched by _turn_base and frame searches were inventory only. |
| src/beam/Beam.jl, src/policies/Policies.jl | Targeted. Representation, mask type, policy resolution, CUDA activation, shard rule and launch request. |
| test/suite/turn_modulation.jl, test/suite/reference_preparation.jl, test/suite/cuda.jl, test/mpi_seam_check.jl | Targeted. Existing oracles and fixtures for numeric comparison, CUDA preflight, warnings, recompiles and distributed mismatches. No tests executed. |
| test/suite/mpi.jl, test/suite/artifact_observers.jl | Symbol inventory for rank checks and the luminosity reader. Other search hits on reference_program were inventory only. |
| AGENTS.md, docs/HANDOFF.md, docs/comprehensive_audit.md | Full. |
| docs/history/comprehensive_audit_2026_10_18.md, docs/README.md, docs/todo.md, docs/history/turn_value_decisions_2026_12_20.md, docs/history/turn_values_stage3_2026_12_21.md, docs/history/audit_turn_values_stage3_2026_12_21.md | Targeted. Prior scope, queue, relevant decisions and earlier failure classes. |
| docs/design/turn_values.md, docs/design/run_artifact.md, docs/public_api.md, docs/design/multi_process_policy.md | Targeted. D5, D6, D10, D16, turn ordering and test plan, replay expectations, supported modes and MPI scope. |

## Unchecked

No Julia command, testset, contract, CUDA device-IR compilation, MPI job, fresh numeric run, gate, timing, allocation or performance comparison was run by U3. These belong to the coordinator during this read-only review. There is no measured numerical tolerance or measured parity claim here. The map comparison checks the order of the existing transformations, with no independent physical derivation of the survey, alignment or beam-beam equations. Solver internals, unrelated analysis classes and future-stage features were outside this unit. No repository file was edited.

## Second follow-up read

The coordinator changed the working tree during report assembly. Line citations in the preceding comparisons refer to the earlier reads. This follow-up used `git diff 4383edad` on the assigned files and the adjacent task loops. src/track/phase6d_track.jl now has SHA-256 f04a41692625032f76168d804c6438bb253545d6c53f370500c3d97cbc5fcac7. I reread the complete src/tasks/turn_placement.jl (SHA-256 feba9db27896509e0baa8699458fb8b2362e60fa8f00929058fa018e4d4ba678). Its host faces are unchanged. The other two assigned files retained their initial digests.

- In src/tasks/Tasks.jl:4180–4200 and src/tasks/strongstrong/interface.jl:5411–5421 the revised plan key differentiates empty versus nonempty storage, device, policy settings, representation and live mask on CUDA. src/track/phase6d_track.jl:957 now also keys the preflight on the live mask. These changes address U3-3 and U3-4 at the source level.
- In src/tasks/Tasks.jl:2134–2138,2209–2214 and src/tasks/strongstrong/interface.jl:4528–4541,4637 the first row and CUDA checks now precede the replay commit. Both loops skip a redundant refresh for the first recorded turn. This addresses the U3-5 reproduction in source. Initially I suspected an artifact or observer refusal after strong-strong early validation would leave live fields in the cached lines. The revised src/tasks/turn_buffer.jl:119–124 explicitly restores each reserved plan in outer cleanup (src/tasks/strongstrong/interface.jl:4147). I withdraw the concern for this revision.
- Additional targeted checks read the two-argument observer fallback (src/tasks/BeamObservers.jl:403–445), early preparation sites, src/tasks/turn_plan.jl:210–213,299–332 for reuse of prepared source values after a static edit, and the changed scope of the live body test at src/knowledge/Knowledge.jl:3410–3419. The alternate probe uses the beta-input precedent in test/suite/turn_modulation.jl:4090–4102. src/elements/linear6d.jl was searched for the read of beta1.

### LEAD U3-7 [Moderate, confidence high] src/tasks/Tasks.jl:2282
Claim: In the intermediate revision with early validation, a turn can reject a stale operand before its scheduled task action supplies the correct static value.
Mechanism: In the observed working copy of Tasks.jl (blob a814e82d), `_refresh_plan!(tv,ramp,turn)` at 2283 now precedes `run_actions!(task.actions, ctx, rep)` at 2286. On an artifact's first turn the same refresh occurs at 2137. A stale, invalid input throws before the recompile and retape at 2287–2305, even when the scheduled change would have made the effective value valid. The turn order in docs/design/turn_values.md:885–891 and the static-hook test in test/suite/reference_preparation.jl:969–999 are relevant. This is an interaction introduced while addressing the early-validation concern, requiring a choice of semantics for actions that modify a static input.
Repro: The following two-turn run sets the entrance beta to 1 on both effective turns. The intermediate code is predicted to reject turn 1 at zero beta before the action, leaving the knob at 1 instead of the post-action value 2. For a moving placement variant replace the lens with `DriftSpec{Float32}(L=1.,x_offset=1e100*(scale-1)*TURN)`, start scale at 2, set it to 1 on turn 1, and use a Float32 beam. Both effective offsets are then zero.

```bash
julia --project=. --threads=4 - <<'JL'
using Octopus
struct U3Retune <: Octopus.AbstractBeamAction end
function Octopus.apply_action!(::U3Retune, ctx::TrackingContext, rep)
    ctx.turn == 1 && set_knob!("u3change.scale",2.)
    nothing
end
scale = @knob u3change.scale = 1.
energy = @knob u3change.E0 = TurnProgram([2.5e9,2.51e9,2.52e9])
ref = ReferenceParticle(:proton; E0=energy)
p = CPUThreadsExecutionPolicy(threads=1)
lens = Linear6DSpec(;beta1=(scale-TURN,1.,1.),beta2=(1.,1.,1.),dmu=(.01,.02,.03))
t = TrackingTask((lens,); policy=p,hooks=(U3Retune(),),reference_program=ref,loss_report=false)
b = Beam(16,p,Float64; reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4))
try
    execute!(t,b;turns=2)
catch e
    @show sprint(showerror,e)
end
@show knob_value("u3change.scale") t.next_turn[]
JL
```

The second follow-up was read-only. Its probes also remain unexecuted by U3.
