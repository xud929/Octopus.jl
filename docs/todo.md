# Software work

The [January 1 closure report](history/todo_closure_2027_01_01.md)
reconciles the four deliveries and seven new open findings.

See the [current handoff](HANDOFF.md) for the active objective.
The [planning record](history/oct_loop_plan_2026_12_31.md) sets the order
for the separate [OCT-LOOP trial](design/campaign.md#oct-loop), beginning
with OCT-LOOP-LESSONS. For **Start the TODO closure loop**,
use the [priority guide](guides/todo_prioritization.md), the
[startup interview](guides/campaign.md#running-the-todo-closure-loop)
and the completion tests below. Preserve the ledger order and record
the ranking separately. The [Stage 1 decision](history/todo_prioritization_2027_01_01.md)
covers selection and reporting. The coordinator applies the policy.

The [translated bend review](history/audit_todo_translator_dipole_2027_01_01.md)
closes 60.4. The historical 0.1% cutoff reproduced. The current
reader judged every synthetic bend on both CPU and CUDA.

The [migration coordinate review](history/audit_todo_migration_coordinates_2027_01_01.md)
closes OCT-MIGRATION-COORDINATES. Each beam’s six vectors must
match its local population at both endpoints.

The [radiation method review](history/audit_todo_radiation_method_2027_01_01.md)
closes OCT-RADIATION-METHOD. Invalid choices fail before a radiation
stream is assigned. The particle-tune case remains open below.

The [Float16 damping review](history/audit_todo_float16_damping_2027_01_01.md)
closes 68.3. The current validator accepts the internal negative
triple. The excitation range remains open below.

The [size conversion review](history/audit_todo_radiation_hint_2027_01_01.md)
closes OCT-RADIATION-SIGMA-HINT. The stored size diagnostic now
widens the calculation before squaring. The choice of beta for an
existing placement override remains open.

The [CUDA precision review](history/audit_todo_cuda_precision_preflight_2027_01_01.md)
closes 68.4. Bare CUDA tracking rejects a mixed cavity before
planning a kernel. The wider placement frame case remains open below.

The [migration writer review](history/audit_todo_migration_format_2027_01_01.md)
closes OCT-MIGRATION-FORMAT. Only a verified older writer can
justify an entire set of output-free artifact controls.

The [method signature review](history/audit_todo_rng_signature_2027_01_01.md)
closes OCT-RNG-SIGNATURE. The layout check reports draws in argument
types and `where` bounds when Julia defines a method.

The [suite RNG review](history/audit_todo_typed_rng_2027_01_01.md)
closes OCT-RNG-TYPED-GLOBAL. The layout check sees draws in typed
initializers. Cross-file ownership of typed bindings remains open.

The [cavity chain review](history/audit_todo_dual_chain_2027_01_02.md)
closes OCT-DUAL-REFERENCE-CHAIN. Neighbouring cavities keep their
derivatives, and a lost one is refused before tracking. Four
new findings remain open below.

The [dual beam review](history/audit_todo_dual_beam_2027_01_02.md)
closes OCT-DUAL-BEAM. A Beam keeps the derivatives of its
coordinates, and one that its plain numbers would lose is refused
before tracking. Four new findings remain open below.

The [PIC host review](history/audit_todo_pic_host_time_2027_01_02.md)
closes 70.1. A CUDA PIC turn no longer asks for a collection, and its
long launches are typed. Three new findings remain open below.

The [dual cavity review](history/audit_todo_dual_cavities_2027_01_01.md)
closes 71.6 for the line survey.

The [thick magnet review](history/audit_todo_magnet_strengths_2027_01_01.md)
closes 71.3. The setter identifies the stored strength tuple before
a constructor-only name can enter an existing magnet.

The [fixture review](history/audit_todo_fixture_range_2026_12_31.md)
closes OCT-FIXTURE-RANGE. The contract checks each stream group
before claiming its first ID.

The [attached beam review](history/audit_todo_migration_arity_2026_12_31.md)
closes OCT-MIGRATION-ARITY. The migration driver checks the returned
beam count before comparing object identities in order.

The [repeat audit](history/audit_todo_migration_repeats_2026_12_31.md)
closes OCT-MIGRATION-REPEATS.

The [shard report review](history/audit_todo_shard_header_2026_12_31.md)
closes OCT-SHARD-HEADER and records the separate RNG sweep gap.

The [scheduler review](history/audit_todo_schedule_2026_12_31.md)
closes the owner-requested removal of the eight-session ceiling.

Closed OCT-DEPLOY after the [delivery and verified CI join](history/audit_deploy_delivery_2026_12_31.md).

Open engineering and numerical validation. Check the [pending decisions](decisions.md),
[deferred work](deferred.md) and [standing rules](experiences/decisions.md)
before adopting a change. The [archive](history/todo_ledger_archive.md)
resolves historical U numbers. Record closures with their evidence in
a new dated history record. Preserve open titles used by rounding declarations.

For inherited items the first number in each source link is the line in the delivered ledger
at `157e1383`. A suffix preserves the original finding number.
Follow the link for the original title, qualifications and measurements.

The [API migration comparison](history/audit_deploy_migration_2026_12_30.md)
closes 68.6. The isolated channel and probe changes match the declaration.
Later changes to receipts, coordinates and moments fail it.

The [rectangular bend audit](history/audit_deploy_step_2026_12_30.md)
closes 57.5. A separate chord conversion issue remains open below.

The [generator ownership audit](history/audit_deploy_generator_2026_12_30.md)
closes 71.8. The one-task rule now holds when the copied task has a
cached line and after a static knob change rebuilds it.

The [fixture stream replay](history/audit_deploy_streams_2026_12_30.md)
closes OCT-DEPLOY-STREAMS. The [supervised repeat](history/campaign_506ff922c42743588865ba01e7e46533.md)
closes 57.8.

The [CI observer review](history/audit_deploy_ci_2026_12_30.md)
closes OCT-DEPLOY-CI.

The [deployment scheduler review](history/audit_deploy_plan_2026_12_30.md)
closes OCT-DEPLOY-PLAN. Its [verdict correction](history/audit_deploy_output_2026_12_30.md)
records the first failed transfer.

The [first coordinator](history/audit_chat_transfer_2026_12_30.md) records
the assignment checks. The [recovery audit](history/audit_chat_recovery_2026_12_30.md)
closes OCT-CHAT-RECOVERY and accounts for U1-1, U2-1, U2-2 and
the U3 and U4 reviews. The [loop audit](history/audit_chat_audit_2026_12_30.md)
closes OCT-CHAT-AUDIT. The [live transfer record](history/audit_chat_delivery_2026_12_30.md)
closes OCT-CHAT with three writer releases and two automatic launches.

The [workflow review](history/audit_agent_harness_2026_12_29.md)
accounts for the inherited items and the harness closure.
The [survival and loss trial](history/audit_survival_2026_12_30.md)
closes 57.14, 57.12, 51.5 and the reproduced placement error in 57.13.
The [trial plan](history/harness_field_trial_2026_12_30.md) records the
preliminary evidence. The [supervised campaign](history/audit_campaign_2026_12_30.md)
closes OCT-CAMPAIGN. New tasks carry explicit OCT identifiers in their
source cells. See [campaign operations](guides/campaign.md) for intake,
approval, verification and publication.

The [2026-12-28 review](history/audit_correctness_2026_12_28.md) records
the five corrections and the disposition of the previous ledger. The
[archive](history/todo_ledger_archive.md#correctness-and-ledger-review-2026-12-28)
keeps the evidence behind mixed and merged rows. Titles used by rounding
declarations are stable identifiers.

The [beam lifecycle audit](history/audit_beam_lifecycle_2026_12_28.md)
archives the five closed rows and two completed subitems. The remaining
items below retain their original numbering.

The [Gaussian study](history/audit_gaussian_2026_12_28.md) and
[selection audit](history/audit_gaussian_selection_2026_12_28.md)
preceded the [standard field repair and closure record](history/audit_gaussian_standard_2026_12_29.md#ledger-archive).
The repair closed two rows and four subitems against the
[Gaussian plan](history/gaussian_standard_plan_2026_12_29.md).
The [expanded performance round](history/cuda_performance_plan_2026_12_29.md)
covers the deferred CUDA group, six additional ledger targets and the
flat W regression below. Its line numbers refer to `e0b80f53`.
The [host investigation](history/audit_cuda_host_2026_12_29.md#ledger-archive)
archives two rows and three subitems. New dipole settings still allocate.
The earlier ESR ramp walk is gone. The record retains the smaller
variation on cache misses.
The [device investigation](history/audit_cuda_device_2026_12_29.md#ledger-archive)
archives the three measurements on placement, setup and the element
survey, plus the tracking watchdog measurement. The one-slice host
delay, PIC gaps and flat W performance remain open.

| item | state | Next step and completion test | Source |
|---|---|---|---|
| OCT-LOOP supervised endurance trial | Open | Exercise the cycle on real ledger work, starting with the harness. Verify fresh transfers, lesson checks, bounded recovery, authorized batch delivery and CI evidence. Report unfinished work and stop with an awaiting handoff. | [Trial](history/oct_loop_plan_2026_12_31.md) <!-- task: OCT-LOOP --> |
| Enforce lesson persistence at closeout | Open | Require a committed, task-specific lesson and evidence or a justified no-new-lesson record. Test both outcomes at transfer and delivery. Reject a missing, empty, stale, unrelated or private-only disposition. | [First priority](design/campaign.md#lesson-persistence) <!-- task: OCT-LOOP-LESSONS --> |
| Recover successive coordinators across batches | Open | Resume the owner and actual jobs after interruption. Restore queue, logs, checkout and review state together. Demonstrate one launch per authorized transfer and none after expiry, revocation or uncertain ownership. | [Round](design/campaign.md#one-round) <!-- task: OCT-LOOP-RECOVERY --> |
| Accumulate verified commits before delivery | Open | Derive the batch from Git and task evidence. Test the agreed threshold, administrative and split commits, a changed tree or upstream, a failed gate and a lost push response. Verify one authorized delivery on the exact gated tree. | [Batches](design/campaign.md#batches-and-ci) <!-- task: OCT-LOOP-BATCH --> |
| Estimate work from campaign timings | Open | Replay recorded durations and overruns. Show that estimates change which task fits without extending the deadline or consuming the verification and closeout reserve. | [Budget](design/campaign.md#budget-intake-and-reporting) <!-- task: OCT-LOOP-BUDGET --> |
| Continue independent work during a CI watch | Open | Bind each watch to the delivered commit and attempt. Demonstrate independent progress, restart, stale observations and a failed join that prevents the next publication. | [CI](design/campaign.md#batches-and-ci) <!-- task: OCT-LOOP-CI --> |
| Admit discoveries within approved scope | Open | Admit an eligible finding into later work without editing a frozen plan. Reject changed, duplicate, protected, unapproved and decision-dependent proposals. | [Intake](design/campaign.md#budget-intake-and-reporting) <!-- task: OCT-LOOP-INTAKE --> |
| Generate campaign reports and handoffs from evidence | Open | Reconstruct the OCT-DEPLOY totals from receipts and Git. Distinguish initial closures, in-campaign completions and new open findings. Reject dropped or duplicated checks, jobs and transfers. | [Reporting](design/campaign.md#budget-intake-and-reporting) <!-- task: OCT-LOOP-REPORT --> |
| Rectangular bend chord at subnormal angles | Open | Preserve the 0.625 m arc limit when the half-angle is the smallest positive Float64. Check both signs, zero, ordinary angles and the chord knob before changing the numeric fold. | [U10-1](history/audit_deploy_step_2026_12_30.md#subnormal-chord-conversion) <!-- task: OCT-RBEND-CHORD --> |
| Cross-file references to typed suite bindings | Open | Check names and cross-file violations for typed tuple entries, typed constants, explicit globals and semicolon groups. Keep the ordinary tuple and method ownership controls. Verify extraction and moving on the same examples. | [U6-2](history/audit_todo_typed_rng_2027_01_01.md#suite-binding-names) <!-- task: OCT-SUITE-BINDINGS --> |
| Live worker portability | Open | Run the same bounded trial with an authenticated Claude Code client and an independently implemented JSON worker. Verify distinct sessions, interruption, outputs and rejected controls against the recorded baseline. Use only approved inputs. | [Worker interface](guides/campaign.md#worker-interface) <!-- task: OCT-CLIENTS --> |
| Repository-wide knowledge graph | Open, owner accepted 2026-12-30 | Extend the Gaussian pilot to every Core Object family and solver. Derive links to physics, implementation, consumers, checks and run evidence. Reconcile coverage with the live registry and tracked files. Report every missing or inapplicable link. Test clean rebuilds, public JSON-LD, private isolation, dropped relationships and stale or contrary evidence. Add reviewed scientific arguments by topic. | [Scope and acceptance](history/harness_field_trial_2026_12_30.md#separate-backlog-decision) <!-- task: OCT-GRAPH --> |
| Standard Float64 Gaussian flat W CUDA regression | Open | Recover the mixed flat seven-slice CUDA timing (38.419 → 42.664 ns per particle-turn). Keep both Float64 repairs. Compare round, sorted, fused and live controls on the same build. The compact call lost 22.29% on mixed round inputs. | [47](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L47) [record](history/audit_cuda_device_2026_12_29.md#12-the-standard-flat-w-lens) |
| Moderate cancellations the rounding triage found | Open | Repeat large-turn bend, pitched momentum, translation, near-pi solenoid, damping inside dispersion maps and tilted faced bend Float32 z scans. Keep declared bounds until a measured rewrite. Exclude the resolved pitched face z offset. | [49](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L49) [record](history/rounding_triage_2026_12_08.md) [2](history/faces_offset_horner_2026_12_13.md) |
| MPI launch weight | Open | Compare measured load across ranks and threads with the current product before changing launch weights. | [50.5](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L50) [record](history/design_signals_2026_12_10.md) [2](history/simplification_batch_s1_2026_12_11.md) |
| Unlisted Float32 contract failures | Open | Reproduce the failures including drift curved and trace each to a check or a missing class diagnostic. | [50.6](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L50) [record](history/design_signals_2026_12_10.md) [2](history/simplification_batch_s1_2026_12_11.md) |
| Fused whole_line z | Open | Replay 634d7d3 against the discrepant build on matched inputs. Explain the 345–454 ulps within its envelope before attributing them to design formation. | [50.7](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L50) [record](history/design_signals_2026_12_10.md) [2](history/simplification_batch_s1_2026_12_11.md) |
| FACER and NEWFACER | Open | Measure the h1 and h2 map differences separately on matched faces. | [51.1](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L51) [record](history/simplification_batch_s1_2026_12_11.md) |
| Multipole fringe dipole spelling | Open | Compare kn[1] with b0 for fringe only on both bodies and explain the 3.2e−8 difference. | [51.2](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L51) [record](history/simplification_batch_s1_2026_12_11.md) |
| Long-horizon patch | Open | Explain the 20–100 pass readings outside the three-turn gate. Keep Float32 literal-reference distance diagnostic only. | [51.6](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L51) [record](history/simplification_batch_s1_2026_12_11.md) |
| A drift-kick or `:exact` body of many steps moves away from exact with its step count | Open | Reduce accumulated step rounding on both precision scans. Keep guards at nst 32 and 20 respectively for Float64 and Float32. Retest narrower-guard misses and the below-edge 8 rad limit per pass. | [52](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L52) [record](history/simplification_batch_s3_2026_12_12.md) [2](history/simplification_batch_s4_2026_12_13.md) |
| A misaligned curved element's frame change rounds beyond the exact bound | Open | Measure small-rotation frame changes on bends and turned girders, separating the pitched momentum cause. Check 58.1 before splitting the guard. Adoption awaits choice 56.5. | [53](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L53) [record](history/faces_offset_horner_2026_12_13.md) [2](history/audit_numerical_2026_12_27.md) |
| The patch with offsets and angles reads beyond the exact bound at one turn | Open | Reformulate offsets with small quantities. Keep the guard on maximum offset times maximum angle above 1 mm and test the one-turn witness on both sides. Track the long horizon separately under 51.6. | [54](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L54) [record](history/simplification_batch_s3_2026_12_12.md) |
| The drift-kick body with skew content reads beyond the exact bound | Open | Isolate coupling error in the kicked body and retest both orders including skew gradient 0.01 missed by 0.03. Preserve the guard for all content beyond dipole and normal gradient. | [55](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L55) [record](history/simplification_batch_s3_2026_12_12.md) |
| RefTilted marker | Open | Compare the tilted marker against exact identity in both precisions and explain or eliminate the residual. | [57.1](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) [record](history/simplification_batch_s4_2026_12_13.md) |
| Zero-field wrappers and untouched x | Open | Test zero-length zero-field kinds and other x-preserving maps below 0.5 mm offsets. Explain the retained wrap and untouched-coordinate failures. | [57.2](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) [record](history/simplification_batch_s4_2026_12_13.md) |
| Short pitch and the curved guard | Open | Explain the margin below 2^-15 pitch sine (RV4-8). The 3 m bend read 5.3–17.6 ulps in Float32 against 32768, about 1900 times the larger reading. The 1 m bend read 3074. Check both precisions before splitting. Neither bend angle nor axes residue explained it. | [58.1](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L58) [record](history/faces_offset_horner_2026_12_13.md) |
| Intermittent one-slice host delay | Open | Look for a change between blocks on one slice before altering synchronization. Separate the 3 ms delay from the reproduced five-slice spread and the resolved item 4. | [58.3](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L58) [record](history/faces_offset_horner_2026_12_13.md) [2](history/audit_cuda_device_2026_12_29.md#1-waiting-for-the-one-slice-and-five-slice-lenses) [3](history/audit_gaussian_selection_2026_12_28.md) |
| Offset-only girder pitch | Open | Reproduce the two-bend 3 m girder residual (2.8e−17 Float64, 1.5e−8 Float32) and test whether composed axes change classification. | [58.6](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L58) [record](history/faces_offset_horner_2026_12_13.md) |
| Census and design frame coverage | Open | Repeat CPU-only census scans on CUDA alongside the 400-particle comparisons. Check curved girder design frames independently at 512 bits instead of accepting T-rounded frames. | [58.7](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L58) [record](history/faces_offset_horner_2026_12_13.md) |
| Float32 composite line exceeds CUDA segment limit | Open | Choose safe planning or a named refusal with a working task remedy. Test the precision-helper ESR (398632 B, then 440464 B versus 32548 B) including bare compilation and the segmented Float64 task. | [59](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L59) [record](history/designs_at_compile_2026_12_10.md) |
| Combined-function arc spills | Open | Compare Float64 fused exact order-4 curved potential and faced arc timing against R1-9. Recheck 24/16 B spill and 2064 B extra stack despite the speedup. | [60.1](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L60) [record](history/designs_at_compile_2026_12_10.md) |
| Memoized designs after redefinition | Open | Identify what advances the world counter by one per line compile. Compare _design_memo_reset! with fresh formation on changed helpers before proposing a cache key. | [60.2](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L60) [record](history/designs_at_compile_2026_12_10.md) |
| Convert a built beam between precisions | Open | Compare a helper's result with a rebuilt beam including tracking, loss and reference. Check invalid inputs and metadata. Mixed beam pairs remain refused. | [61](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L61) [record](history/gpu_segments_2026_12_08.md) |
| SAD's body shortening under `bend_fringe_model = :sad` | Open | Compare field and arc bookkeeping to BBSCL at beam amplitudes and 5 cm (Lpr differences 3.7e−8 and 4.0e−6), with the rectangular zero control. Restrict shortening to :sad and retain its soft edge. | [62](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L62) [record](history/gpu_segments_2026_12_08.md) |
| Late-slope grid and particle convergence | Open | Scan grids 64, 128 and 256 against particle count. Quantify mesh dependence from turn 300 (about 1.1e−6 per turn at 64, higher at 128). Add a mesh-free control only if inconclusive. | [63](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L63) [record](history/gpu_segments_2026_12_08.md) |
| Dispersion SVD margin | Open | Compare the census maps with higher-precision SVD. Replace the LAPACK p(8) ≤ 27 assumption in D32/D34 with measured margins or a justified bound. | [66](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L66) [record](history/thick_magnets_sad_fringe_2026_12_07.md) |
| Particle-tune method validation and stream assignment | Open | Probe Linear6DSpec with a TuneDistribution, tracking_method=0 and Damping6DMap(). Verify a named refusal before automatic or explicit claims. Compare ordinary linear maps, raw specs, overrides and valid symplectic controls through the selected runtime. | [Neighbour](history/audit_todo_radiation_method_2027_01_01.md#particle-tunes) <!-- task: OCT-PARTICLE-TUNE-METHOD --> |
| Radiation size advice after a placement beta override | Open | Set beta on a LineEntry to (1, 4, 9) over a spec with (0.25, 2, 3). Check the refusal of sigma=(0.001, 0.002, 0.003) against the effective placement beta and preserve the existing overrides. Compare the spec, derived lattice and snapshot routes. | [U6-2](history/audit_todo_radiation_hint_2027_01_01.md#placement-beta) <!-- task: OCT-RADIATION-PLACEMENT-HINT --> |
| Vanishing radiation excitation from a small product | Open | Compare the momentum coefficient with sqrt(-expm1(-2)) at unit damping turns and equal positive beta and emit. Try 2^-76 in Float32, 2^-540 in Float64 and 2^-13 for Float16 coefficient formation. Check static and live inputs, ordinary ranges and zero excitation before adopting a numerical change. | [U4-1](history/audit_todo_float16_damping_2027_01_01.md#excitation-range) <!-- task: OCT-RADIATION-EXCITATION-RANGE --> |
| Placement frame precision in the task check | Open | Compare a BigFloat x_offset and ref_tilt around a Float64 quadrupole with the Float64 controls. Check the task, lattice and bare CUDA routes against the wrapper type, preserving scalar differentiation, mixed-member diagnostics and Float32 frames. | [U2-2](history/audit_todo_cuda_precision_preflight_2027_01_01.md#wider-placement-frames) <!-- task: OCT-FRAME-PRECISION --> |
| Lock namespace and reboot checks | Open | Check the visible skip when unprivileged namespaces are refused and rerun where allowed. Probe the same-name pre-boot holder ambiguity independently. | [68.5](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68) [record](history/machine_description_items_2026_12_09.md) |
| Mesh-sensitive Float32 momentum error | Open | Compare centering before the transform for py and a direct solve for pz against higher precision across mesh sizes and near 100 million particles per beam. | [70.2](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L70) [record](history/float32_solver_on_float64_beams_2026_12_24.md) [2](history/audit_cuda_device_2026_12_29.md#4-float32-pic-on-float64-beams) |
| Dual coordinates at an observer or an artifact row | Open | Track a dual quadrupole with a BPM, a MomentObserver and a CoordinateSnapshotObserver, and with a RunArtifact beside a strong beam and beside an aperture that loses a particle. Each stops in a bare MethodError after the particles moved. Refuse by name before tracking with a working remedy, or record what the numeric run records. | [Neighbour](history/audit_todo_dual_beam_2027_01_02.md#observers-and-records) <!-- task: OCT-DUAL-OBSERVERS --> |
| Torn record after a failed coordinate write | Open | Write a good record, attempt a dual one and write another good one. The file holds four stray bytes and record 1 reads as garbage without an error. Convert before the header is written, and check path and stream forms, append and overwrite, and a converter that fails on the last coordinate. | [U4-5](history/audit_todo_dual_beam_2027_01_02.md#torn-coordinate-records) <!-- task: OCT-COORDINATE-RECORD --> |
| Dual coordinates in a strong–strong collision | Open | Collide two dual beams with each solver and slicing. The default equal-area slicing, PIC and the spectral solver stop in a bare MethodError after the particles moved, and an untyped Gaussian solver refuses a dual kbb1. Support each against central differences or refuse it by name before tracking. Keep the Gaussian routes that work. | [Neighbour](history/audit_todo_dual_beam_2027_01_02.md#collisions-of-two-beams) <!-- task: OCT-DUAL-STRONG-STRONG --> |
| Duals without partials in a cavity chain | Open | Track two bare thin rings, and one ring and one station on a referenced beam, with strength ForwardDiff.Dual(0.01). Each stops in an UndefVarError. Treat such a dual as its value, also nested, once the chain rule is replaced. | [U3-3](history/audit_todo_dual_beam_2027_01_02.md#duals-without-partials) <!-- task: OCT-DUAL-EMPTY --> |
| Dual inputs where a reference stores plain numbers | Open | Give ReferenceParticle a dual E0, gamma0, mc2 and charge with active and with zero partials. Repeat with the removed beta0 spelling and with a dual gamma0 in a Float64 typed cavity. Give a Beam a dual npart and the flat keywords charge, mc2 and E0. Each stops in a bare MethodError. Accept zero partials or refuse by name with a working remedy, and keep the numeric messages. | [Neighbour](history/audit_todo_dual_chain_2027_01_02.md#plain-references) [2](history/audit_todo_dual_beam_2027_01_02.md#plain-inputs) <!-- task: OCT-DUAL-REFERENCE-INPUT --> |
| Complex strengths in the thin cavities | Open | Track one ring and one accelerating thin cavity with strength 0.01 + 1e-30im. Both stop in a MethodError while the finite RF cavity tracks. Compare the complex step with ForwardDiff on a task, or refuse by name. | [Neighbour](history/audit_todo_dual_chain_2027_01_02.md#complex-strengths) <!-- task: OCT-COMPLEX-CAVITY --> |
| Live reference check beyond 32 cavities | Open | Measure the check on a line with one live gamma0 and 31, 33, 40 and 64 thin rings. It allocates nothing at 31 and 40672 B per turn at 40. Remove the allocation without slowing short lines and compare every refusal. | [Neighbour](history/audit_todo_dual_chain_2027_01_02.md#long-lines) <!-- task: OCT-CHAIN-ALLOCATION --> |
| Roundoff derivatives formed before a cavity energy | Open | With m = Dual(938.27208816e6, 1.0), place thin rings at gamma0 = 293.1 and 293.1*m/m. Form a station from voltage = a*mc2*g0 and e0 = g0*mc2 and take the mixed derivative in mc2 and a. Accept both, as the numeric lines are, while a real difference of 1e-8 stays refused. | [Neighbour](history/audit_todo_dual_chain_2027_01_02.md#residues-formed-earlier) <!-- task: OCT-CHAIN-RESIDUE --> |
| PIC routes that plan every transform | Open | Count cuFFT handles over one turn of a fresh task with the collector off, as the routes testset does, for PIC with cuda_batch_fft=false, for :node with green_cache=false and for the sequential hybrid. Each keeps one per transform, and the :node route collects 15 times per turn. Keep plans for the collision, one set per stream where four fields run at once, and add the routes to the testset. Compare results with the run-to-run spread. | [Neighbour](history/audit_todo_pic_host_time_2027_01_02.md#routes-that-still-plan-per-call) <!-- task: OCT-PIC-CALL-PLANS --> |
| Host time between the device work of a PIC turn | Open | Repeat the stamped account at a million particles. A repaired Float32 turn takes about 20 ms more than its device work. Submit the luminosity deposits before the Green lookup and give the pair and mesh records concrete types, which can gain at most the 4.5 ms of the lookup. Require paired windows in both orders, both precisions and unchanged results. | [Remainder](history/audit_todo_pic_host_time_2027_01_02.md#what-remains) <!-- task: OCT-PIC-HOST-GAP --> |
| Device memory a PIC process keeps | Open | Measure a Float64 run at mesh 384 with 15 slices and the node and quadratic modes at 256. CUDA.jl before 6.6 keeps every idle FFT handle, and at 384 these own 8.4 GiB until the process ends. The two modes also allocate a transform buffer they never use, 240 MiB at 256. Free both where they serve nothing, and compare results, time and memory with the present tree. | [U5-3 and U5-5](history/audit_todo_pic_host_time_2027_01_02.md#what-the-reviews-changed) <!-- task: OCT-PIC-KEPT-MEMORY --> |
| Typed Float32 static and live conversions | Open | Explain the last-bit differences in RBEND class versus static derivation and a Linear6D Float64 override versus turn value (U5 and U10). | [71.7](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L71) [record](history/audit_turn_values_2026_12_22.md) [2](history/audit_turn_values_2026_12_22_unit_reports/U4_report.md) [3](history/audit_turn_values_2026_12_22_unit_reports/U5_report.md) [4](history/audit_turn_values_2026_12_22_unit_reports/U10_report.md) [5](history/audit_turn_values_2026_12_22_unit_reports/U3_report.md) |
| Beam factors for analysis | Open | Verify explicit charge, r0, mc2, E0, npart and macroparticle count or an untracked beam against a physics-form strong beam. Retain missing-input refusals. Separate absolute turn and entrance selection if a consumer appears. | [72](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L72) [record](history/api_migration_stages3_4_2026_12_02.md) |
| Multi-process mixed execution policy (MPI x CPUThreads) | Open | Recount 35 versus 12 all-sums at original 4g with _mp_collective_times. Benchmark wider spectral groups or split DST, deposit threading, sliced node meshes, transverse buffer reuse, sparse reductions, reference and luminosity overlap, discarded max and reduce-scatter with more ranks than slices. Preserve the 2ns−1 chain, determinism, options and cross-rank contract. Resolve FFTW reproducibility first. Multi-rank actions stay unsupported. | [76](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L76) [record](design/multi_process_policy.md) [2](history/todo_ledger_archive.md#correctness-and-ledger-review-2026-12-28) |
| Run artifact sizing and live text output | Open | Follow a file mirror with tail -f, verify inactivity in memory storage and test a documented growth cap or warning for the in-memory image. | [77](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L77) [record](history/audit_artifact_mpi_2026_12_26.md) |
| Observer default sentinels | Open | Audit every schema family. Check ordinary defaults alongside MomentObserver.moments = nothing expansion and BPMObserver.rng_id = 0 assignment. Report exceptions before adding provenance. | [78](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L78) [record](history/metadata_cluster_2026_09_07.md) |
| Semantic accuracy of element keywords and descriptions | Open | Cross-check each kind against physics and demonstrate detection of a valid but misplaced keyword and a plausible misleading description. | [79](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L79) [record](history/metadata_cluster_2026_09_07.md) |
| CPU threading headroom | Open | Measure actual concurrency at 64 threads on the production harness with in-process timing. Compare threaded FFTW timings, numerical cost and memory traffic. Keep CPU 6D spectral work low priority. | [80](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L80) [record](history/weak_strong_rerun_instrumented_2026_09_07.md) [2](history/audit_gaussian_selection_2026_12_28.md) |
| Exact thick quadrupole versus Strang | Open | Compare accuracy and cost over nst and publish convergence guidance alongside corrected weak–strong fusion timing. Preserve the rejection of tabulated Faddeeva on precision grounds. | [82.3](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L82) [record](history/bbscl_comparison_2026_11_22.md) |

[Campaign 506ff922c42743588865ba01e7e46533](history/campaign_506ff922c42743588865ba01e7e46533.md) records the reviewed results.
