# Large-machine runtime integration and MAD-X campaign completion

Scoped audit, 2026-11-30, completing the runtime work after the frozen
[`source/physics record`](audit_madx_translation_2026_11_29.md).
The owner authorized implementation and parallel work through completion.
This is not a whole-repository correctness claim. Final software acceptance
is determined by the completed full-gate receipt below; starting a gate is
not a pass.

## Executive summary

The standalone importer, three finite-field ElementSpecs/theory notes,
native Julia delivery and 51 accepted independent PTC configurations are
recorded in the source phase. This follow-up makes the public Octopus APIs
consume the full lattices, preserves existing execution semantics and
records the combined verification authority.

Original ESR, source-hidden emitted ESR Julia and original HSR02 pass
public TrackingTask, one_turn_matrix and both analyze routes against PTC.
All111 focused runtime assertions and the fresh-source Core.Box5/5 checks
pass. The independent runtime review's confirmed findings have executing
regressions. A remaining initial preparation allocation is explicitly
ledgered, not characterized as efficient runtime behavior.

## Repository summary, scope and coverage ledger

Base checkout c59aed6. Specs, physical maps and execution policy ownership
remain separate. The private fusion bound is shared in src/track/Track.jl;
there is no new public execution option. Applicable routes were defects,
concurrent/CUDA-reachable code, validation, public APIs/documentation and
the targeted neighbour audit; their prescribed guides, complete experiences
record and audit protocol were read.

| Unit | Coverage and execution authority |
|---|---|
| [U5](audit_madx_runtime_2026_11_30_unit_reports/U5_large_lattice.md) | Runtime/task/analysis implementation, executing red/green controls, allocation ladder, public CPU machines and descriptive timing. |
| [U7](audit_madx_runtime_2026_11_30_unit_reports/U7_large_review.md) | Independent source/caller/sibling review, concrete leads and rejected hypotheses; no Julia execution or source edits. |
| Root | Direct final-diff and late-binding review; actual GPU/configuration/metadata checks, registry, package checkpoint, final gate, index/ledger and evidence. |
| Nov29 units | Frozen U1/U2/U3/U4/U6 cover parsing/emission, new physics/theory, external comparison, source review, scalar semantics/live geometry and active backend checks. |

U7 froze before the final noinline, contextual entry-capture and binding
controls. Those late changes were re-read by root and executed by U5;
they are not represented as checks U7 ran.

## Traceability and findings

| Finding | Correction and consumer |
|---|---|
| Whole-machine generated bookkeeping/captured tuples prevented a public ESR call returning within420s (~1.18billion allocations). | Long tuples dispatch around generated walkers; bounded host plans and opaque large-only task captures. turn_modulated.jl, Tasks.jl, phase6d_track.jl, one_turn_matrix.jl. |
| Erasing every admission boxed small lines. | Original small specialization retained; compile-time size predicate and dedicated long methods; exact selected-HEAD allocation parity. |
| Weighted short analysis could accept an originally invalid nested raw tuple. | One shared top-level analysis-plan builder preserves the existing MethodError at both sizes. |
| Same coordinate return type does not imply particle-independent callable state. | Positive native eligibility; arbitrary/wrapped user callables keep the per-particle scalar fold. |
| Wrapper eligibility depends on values. | Check each actual inner value; cache only the return-type proof. RefTilted finite-Union control reproduces the old wrong order. |
| Intermediate stores can narrow values or change aliased storage. | Exact type proof, injective strided vectors and pairwise nonaliasing admit batching; other accepted inputs use scalar fallback. |
| Opaque wrapper fields hid large bodies. | Conservative weight for unknown/abstract/Union fields; normal concrete small routes unchanged. |
| Heterogeneous guard/type/constructor scans allocated quadratically. | Long-only indexed erased loops and a retained noinline predicate boundary; same rejection/type rules. Track.jl, beam_line.jl and aperture.jl context twin. |
| One PhysicsEntry can hold a large owned line. | Entry capture follows an already opaque physics capture; four structural/inference assertions retain both bounds and small behavior. |
| Runtime bind maps and a source tuple collector remained quadratic. | Four confirmed map sites use the shared noinline indexed tuple map; the long source collector is indexed. ID/order/survey/mismatch checks retained; record=nothing stays an exact identity. |

Exact symbols, source anchors and controls are in U5/U7. Small tuple paths
retain their existing implementation. No new public rejection is added by
the scalar fallbacks. No numeric tolerance or rounding bound was widened.

## Formula and contract verification

No new Hamiltonian is introduced here. Physical assemblies retain their
existing frame/roll entrance, body and exit operations in order. Batches
join before the next operation. Turn, seed/method, global particle index
and shard scope are passed unchanged; tasks retain update, reset/tune,
hook, observer, sink and finalization boundaries. The new finite-map
derivations and source conversions remain in the source record.

Root's validate(PublicConfigurationEffectivenessContract()) passed with
actual CPU, fused CUDA and CUDA PIC consumers: logical workers1/2/4 and
CUDA launch variants64/128/256/512 were observed. Five translator options
reached consumers with zero errors. Metadata passed666 default pairs and
37 runtime variants; configuration metadata returned true. The generated
registry SHA256 is
3cdea11c1e5e942cd6d5879e0b71023bf4ee1713599f7f6c1456bcf2d26b0922.
The raw log retains two fixture warnings rather than suppressing them.

Root's separate active-GPU extracted run passed Core.Box5/5, the precision
rule709/709 and cross-backend rounding213/213. Its scope is targeted; it
does not replace the full gate. The source record separately preserves
six offline device-IR jobs and39 active CPU/CPU/CPU-GPU instances.

## Test and validation report

The final public run exited0;111 focused assertions and Core.Box5/5 pass.
The former Base.map strategy fails exactly four allocation assertions
(18/22 pass, zero errors); bounded binding passes22/22, including aperture
IDs/turns, two legacy RF survey intervals and mismatch rejection.

The [selected package checkpoint](audit_madx_translation_2026_11_29_evidence/checkpoint_01/receipt.json)
runs the structural core, madx_ptc and large_lattice_execution at four
threads in lane=fast. Its transcript and completed receipt determine its
outcome and list omitted files and skipped sections. It remains a targeted
checkpoint. An absent or incomplete receipt is not a pass.

Public machine comparisons reuse the independent comparator tolerances,
including all endpoints, Taylor maps and applicable periodic optics. Actual
workers/elementwise strategy are asserted. Analysis configuration entries
and symplectic/closed-orbit diagnostics come from the result, not a copied
request: scaling=:none, symplectic_rtol=1e-10, closed_orbit=:warn,
strict=false. Coasting degraded statuses remain visible. One-turn map
analysis does not recover integer tune winding; the source record/U3 name
the tune-cosine and physical optics comparisons and every tolerance.

## Performance report

Inputs run in one Julia process: source ESR, emitted ESR, then HSR.
First-call means first call for that object, with code reuse, not three
independent cold processes. Timings are descriptive. Selected-HEAD tests
restore only named hot methods in a disposable process, not a full checkout.

| Public path | First execute, s | Warm execute, s / bytes | Warm matrix, s / bytes |
|---|---:|---:|---:|
| ESR source | 64.2029 | .121649 /55,056,904 | .354917 /39,660,688 |
| Emitted ESR | .683653 | .106545 /54,722,936 | .131348 /39,660,688 |
| HSR02 | 47.6599 | .119523 /48,752,920 | .141073 /29,648,832 |

Source ESR first execution records64.0415s compilation. Emitted ESR first
execution records zero compilation and3,727,157,808 allocated bytes; this
remaining initial preparation cost is a follow-up below. It is allocation
traffic, not a peak resident-memory measurement.

At1024 mixed entries each affected scan previously allocated94.45MB;
spec compilation paid about285MB. Repaired scans allocate196,672B,
execution5.700824MB and spec matrix5.002224MB; the256/512/1024 ladder is
linear. Hook/action suspects measured0B and were left unchanged. The
pre-final ESR warm observations were3.697GB/execute and10.968GB/matrix.

Binding bytes at256→512 are113304→230168 flat aperture,
174040→350808 flat survey,253800→323928 owned aperture and
341624→683768 owned survey. The no-record aperture arm remains0B.
The selected-HEAD200,000-call comparison retains exact allocation parity:
admitted0B, public track!240B and execute!18399.92128B/call. No broad
speedup claim is inferred from those microtimings.

## Corrections to the audit's own analysis

The finite-Union CompositeLine counter witness already chose scalar
execution and did not reproduce an error. A RefTilted variant did;
both remain in U7 and the evidence. One ad hoc method reload skipped a
Meta.parseall error and kept old methods, so fresh-process checks supply
the source correction's authority. Inference erasure alone did not stop
optimizer reinlining; the constructor allocation regression caught it.

The first binder attribution to aperture binding was too broad:
record=nothing returns entries directly and allocates0B. Nonempty-record
and survey arms were then measured separately. LossRecord([]) intentionally
has one counter; the mismatch control was corrected to two names. No
acceptance was changed for that test fixture. A paused before/after process
hit its ceiling; only its completed before ladder counts. Fresh-source
controls supply the reported after data. Frozen Nov29 records were not
rewritten at midnight.

## Remaining risks and open queue

The measured residual initial/cache-miss preparation allocation is a
performance follow-up:3.727GB for emitted ESR with warm kernels,0.684s
in this run. Attribution beyond the repaired binding sites was not
established. A future isolated preparation profile must retain the same
source/PTC digest, callback/ID order, type/rejection rules and small-line
allocation behavior. This stage makes no universal latency/allocation claim.

Full real-machine public acceptance is CPU at four logical workers;
full-machine CUDA/MPI was not run. Finite-map GPU parity, offline compiler
checks and the full gate have separate scope. Unusual storage/callables
use the conservative scalar route. The source parser remains a bounded
construction translator, with skipped matching/analysis diagnostics;
the incomplete HSR input is refused. U3 retains the initial-value-only
and unstable periodic references and all51 finite configurations.
Radiation/stochastic physics, cavity fringe/radial Bessel models, new-map
reference-energy changes, other PTC flags/models, unbounded random fields
and other code translators were not verified. Survey remains Float64;
native cosc second differentiation is explicitly unsupported.

## Change log and closing verification authority

The changes are the bounded host/task/analysis walkers, conservative
strategy admission, exact old semantic fallbacks, reproducible public
driver/controls, indexed reports, generated registry and live ledger updates.
The source record owns the native Julia output, parser, physics and oracle
changes. All evidence and provenance land with this batch; ignored result
output alone is not the record.

The [full gate receipt](audit_madx_translation_2026_11_29_evidence/gate_01/receipt.json)
and its [transcript](audit_madx_translation_2026_11_29_evidence/gate_01/transcript.txt)
are the combined final software authority. The command is the full,
four-thread Pkg.test gate. The runner requires CUDA preflight success,
exit0, executed CUDA arm and pass banner, unchanged input fingerprint and
unchanged runner. It records every skip observation. An absent, incomplete
or failed receipt is not green. No other Julia jobs or package-cache writers
overlap the gate. Unrelated TODO rows remain open. No push is authorized
or claimed here.
