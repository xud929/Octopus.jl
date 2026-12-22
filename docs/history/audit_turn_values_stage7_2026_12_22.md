# Neighbour audit of turn values, stage 7

## Result

Both beam lines now prepare their reference profiles before either
tracks. The strongest negative control was a report requested inside
a user hook. It replaced the reference the executor was about to publish.
The final version keeps the admitted plan intact. The
[stage record](turn_values_stage7_2026_12_22.md) reports validation,
configuration, timing and the discrepancies still under investigation.

Octopus compiles element specifications into numerical maps. A task
holds the turn plans, shared generator state and solver workspaces.
Particle coordinates live on the host or the device. MPI distributes
CPU particles, with one output writer. A collision marker divides
the lines into paired segments. The two segments can contain different
numbers of RF stations and have different momentum units.

## Scope and coverage

This was a [targeted review](turn_values_stage7_2026_12_22_evidence/scope.md)
against d591557f. I inspected the changes and the following callers and
siblings, and ran the executing checks. File names in the table are under
src/ except for test paths. The interface is tasks/strongstrong/interface.jl.
The independent units read an [intermediate patch](turn_values_stage7_2026_12_22_evidence/first.patch.gz).
Their reports identify their own line-by-line regions. Their suggested
counterexamples are distinct from the measurements below.

| Requirement | Coordinator inspection | Check |
|---|---|---|
| D7, T6 and T8, entrance and task option | Interface 2749, 3631, 3709, 4139–4250. tasks/reference_program.jl 210–318, tasks/ExecutionMeasurement.jl 140–147, contracts/Contracts.jl 1216 and 1355, registry/Registry.jl 175. | The public configuration contract runs two changing beams against fresh numeric tasks. test/suite/reference_preparation.jl 2634 checks absent, stale, misplaced and incompatible inputs. The public example checks both marker energies and both exits. |
| Local and external energy changes | Interface 5059–5134, 5272–5273 and 5698–5817. tasks/Tasks.jl 1341, 2674, 3102, 3427 and 3768. tasks/reference_program.jl 116, 235, 346 and 386. tasks/turn_plan.jl 177–225, 365 and 567–596. | T1, T4, T6, T11 and T12. Repeated station visits and unequal energies in test/suite/strong_strong.jl 10462–10639, plus single-beam replay, Xtrack and the acceleration witness. |
| Physical kick to solver | Interface 4875, 4947, 4967 and 5368. In tasks/strongstrong/, slicing.jl 128–144 and 188–192, gaussian.jl 24, pic_cuda.jl 1291 and 5415, spectral.jl 337–343, gaussian_pic.jl 141, 292, 1083 and 1321, gaussian_pic_cuda.jl 155, 547 and 1059, pic_cpu.jl 670 and 1043. | Exact physical scales, independent particle replay, the live solver registry and CUDA route enumeration, and the masked versus survivor check at test/suite/strong_strong.jl 10641. No change to charge deposition or luminosity weights. |
| D2, D3, T3, T9 and T15, retune and interruption | Interface 5139–5225 and 5698, tasks/turn_buffer.jl 63–140, 241 and 362, tasks/turn_plan.jl 267 and 365, tasks/turn_record.jl 76 and 222. The tracking sibling is tasks/Tasks.jl 2296–2339. | test/suite/reference_preparation.jl 2676 and 2728. Four buffer settings, shared state, first and last steps, empty continuation, failed fill, retry and report inside a hook. |
| D11, D16, T5 and T7, admission and recording | Interface 4024, 4102, 4158, 4379, 4525–4762. tasks/turn_buffer.jl 204, tasks/RunArtifact.jl 2457, 2892, 3556, 4612 and 4714, beam/Beam.jl 962. Compared with tasks/Tasks.jl 1628–1683 and 1825–1859. | test/mpi_program_check.jl 294 onward and test/suite/mpi.jl 1614 and the paired join. The two-rank check covers an invalid second beam, one conflicting storage owner and a torn reference write. The zero-turn file retains a header for beam 2. |

T2, T10, T14, T16 and T17 use the unchanged preservation, allocation,
rounding, correlation and cost instruments named in the stage record.
The source review did not rederive the Poisson solvers, audit unrelated
elements, implement T13 or test multi-channel spectral coherence.
Those last two checks depend on stage 8.

## Calculation and sensitivity

At an interaction point the beam-beam deflection is proportional to
the classical radius of the receiving particle divided by its Lorentz
factor. With signed charges in units of the elementary charge, the
integrated scale is the product of both charges, the receiver's
classical radius, the source population and the receiver's rest energy
divided by its **local** total energy. Its dimension is length. PIC
divides this by the number of original source slots because one
deposit represents one such slot. The other solvers' slice weights
use the same denominator. Removing a quarter of the slots' charge
therefore predicts a factor 0.75 for a single slice. The test holds
the reverse kick at zero and uses the existing relative limit 0.001.

At an external step, conservation of physical transverse and total
momentum multiplies px, py and one plus delta by the old reference
momentum divided by the new one. At successive stations the products
telescope, so applying the product again at the boundary would be
wrong. On the replay point the proton first gains 40 MeV and then
60 MeV. The electron loses 20 MeV and then 30 MeV, with a different
number of stations upstream at each marker. The
[deliberate entrance substitution](turn_values_stage7_2026_12_22_evidence/inject-final.txt)
used 3.50 instead of 3.48 GeV at the first marker and produced 16
failures. The [normal control](turn_values_stage7_2026_12_22_evidence/normal-final.txt)
passed 39 assertions. The replay uses independent single-beam station
steps, then numeric collisions with explicit scales.

## Independent leads and disposition

The [admission review](audit_turn_values_stage7_2026_12_22_unit_reports/U1_report.md)
raised four leads.

* U1-1, major. Reserving the second beam's storage first produced
  [zero communicator receipts](turn_values_stage7_2026_12_22_evidence/admit0.txt)
  on the intermediate code. A peer without the reservation would
  reach a collective alone. The paired task now votes on local
  admission. The two-rank regression holds storage on just one rank,
  verifies refusal on both and successfully reuses the pair.
* U1-2, unconfirmed. The outer cleanup in turn_buffer.jl 119 restores
  both plans even when the writer refuses after the first refresh.
  The [probe](turn_values_stage7_2026_12_22_evidence/cleanup.log) checked
  all 12 conditions including unchanged bytes, nominal cells and
  successful generator retry.
* U1-3, defensive change. The console writer was root only before
  the next gather. Its call now shares the vote on loss positions.
  No failing physical console was tested.
* U1-4, minor. The tracking sibling used the loss-report switch to
  decide whether to reduce. It now participates in the common window
  check. A zero-turn run giving opposite values to the two ranks
  verifies refusal.

The [physics review](audit_turn_values_stage7_2026_12_22_unit_reports/U2_report.md)
led to two [confirmed discrepancies](turn_values_stage7_2026_12_22_evidence/retune0.log)
and a [corrected repeat](turn_values_stage7_2026_12_22_evidence/retune.log).

* U2-1, major. A last-turn program replacement followed by
  configuration_report changed the cached endpoint to 3.7 GeV
  after the turn had used 2.7 GeV. A report during execution now
  compiles privately. Both values were 2.7 GeV in the repeat.
* U2-2, moderate. The unprogrammed companion read an in-window
  retune and gained 0.0004 in px. D3 gives it 0.0003 in this window.
  Only programmed lines now rebind at the next turn. Both lines
  still share the same live generator.
* U2-3, unconfirmed. A [delayed CUDA stream](turn_values_stage7_2026_12_22_evidence/order0.log)
  and its [repeat](turn_values_stage7_2026_12_22_evidence/order.log)
  each produced 0.0015 in every slot in five runs, including three
  with a delayed first boundary. This does not establish a guarantee
  about every stream interleaving.

The [test review](audit_turn_values_stage7_2026_12_22_unit_reports/U3_report.md)
identified gaps in the original tests. U3-1 and U3-2 led to replay
through each derived CUDA route and separate station tracking.
U3-3 led to a coordinate comparison in global slot order, explicit
shard sizes and the supplementary solver run. U3-4 led to the masked
source control. The stage record separates the physical change from
the Gaussian-PIC receipt correction. No original numerical threshold
changed.

## Findings in the integrated checks

* Major, empty shards. In the [first CPU-only checkpoint](turn_values_stage7_2026_12_22_evidence/hidden-initial.txt)
  the four-rank and three-rank balanced launches failed. The parent
  then tried to read missing results. One and two ranks had passed.
  With one and two global slots, only the larger launches have a rank
  that owns neither beam locally. Julia 1.12.4 gave independent empty
  arrays the same data identifier. The [probe](turn_values_stage7_2026_12_22_evidence/empty0.log)
  found 36 supposed aliases across two six-coordinate beams.
  tasks/Tasks.jl 1538–1552 now uses the root object's identity for
  an empty Array. The [repeat](turn_values_stage7_2026_12_22_evidence/empty.log)
  found zero and confirmed that disjoint views of one nonempty buffer
  still alias. The local, threaded and CUDA storage neighbours are in
  test/suite/task_selection.jl 305–385 and the admission testset later
  in that file. The two [larger launches](turn_values_stage7_2026_12_22_evidence/m04.txt)
  then exited normally and every rank recorded nine refusals.
* Moderate, activation order. The first admission change moved
  _refuse_strong_strong_solver_types after MPI activation. The
  [second CPU-only run](turn_values_stage7_2026_12_22_evidence/hidden-second.txt)
  therefore found one unwanted communicator receipt on each
  incompatible solver at test/suite/mpi.jl 3339. All four refused
  before movement. The shared type check again precedes activation
  at interface.jl 4139. The rank-local reservation check stays inside
  the communicator. The [same test](turn_values_stage7_2026_12_22_evidence/ordercheck.txt)
  then passed all 16 assertions without a change to the test.
* Host allocation. The [first structural run](turn_values_stage7_2026_12_22_evidence/win01.log)
  flagged a captured loss summary and the reassigned control pair.
  The [second](turn_values_stage7_2026_12_22_evidence/selected01.log)
  still saw the pair and a two-branch reference used in a report.
  A loop over the pair, a distinct failure-path summary and one compile
  with a private reporting branch passed the [structural checks](turn_values_stage7_2026_12_22_evidence/struct.log).
  The separate timing probe then found allocations from untyped
  dispatch at each refresh. The paired handle holds the two plans
  and each marker’s typed overrides. The ledger, solver and input
  comparison in the stage record describe the subsequent verification.

## Limits

A rejected later turn can leave earlier coordinates and output rows
in place. Restore both entrance beams to retry. MPI assumes consistent
attachments, backend and static machine settings, live ranks and a
working transport. Failure of arbitrary caller code or a filesystem
mid-write is outside the recovery guarantee. The writer test damages
only its own temporary file. The remaining diagnostic and survey
questions are on the [ledger](../todo.md).
