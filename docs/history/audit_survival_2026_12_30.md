# Survival, rounding verification and loss attribution

On 2026-12-30 the [field trial](harness_field_trial_2026_12_30.md)
reproduced three reader defects and reconciled two loss reports. The
[owner](https://github.com/xud929/Octopus.jl/blob/e6eafcb9/docs/HANDOFF.md#8-approval)
allowed a new placement check if tracking showed a wrong decision.
The change affects which comparisons Octopus accepts. The tracking
maps, physical defaults, numerical tolerances and five protected
declaration titles stay fixed.

## Ledger archive

| Item | State | Completion evidence | Source |
|---|---|---|---|
| Survival-edge hook | Closed | All 62 search calls and both turn choices used the delegate. The default gradients stayed fixed. | [57.14](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) |
| Empty surviving reference | Closed | A forced third pass empties the sample. An empty sample and an actual precision failure are distinguished and both rejected. | [57.12](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) |
| Composed backend line losses | Closed | The historical and current lines lost the same particle IDs at slots 33 and 36 on pass three. | [51.5](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L51) |
| Wrapped line survival | Closed | The placed quadrupole and two straight assemblies lost particles on the second pass. Their selection now stops at one. | [57.13](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) |

The four closures above are inherited items. The neighbour controls
below are part of those repairs. Neither the workflow exercise nor
an additional failing test counts as another closure.

## What changed the decisions

```mermaid
flowchart LR
    H["57.14 · Edge selected correctly"] --> J["Only two hook calls"]
    J --> K["Route 62 search probes through the hook"]
    E["57.12 · Reports disagree"] --> S["No survivor on pass three"]
    S --> T["Report checks that could not run"]
    T --> V["Reject missing 512-bit survivors too"]
    L["51.5 · Zero versus 895 losses"] --> P["Match pass, particle and exit"]
    P --> C["259 at the corrector"]
    P --> A["636 at the aperture"]
    G["57.13 · Bare magnet allows two"] --> M["Placed line keeps 102 of 400"]
    M --> N["Require placement and member checks"]
```

Two read-only reviewers had the same starting revision, `a8ee39e6`,
assignment and access to the plan. The only working edit was the
approval. The writer [recorded the predictions](survival_2026_12_30_evidence/plan.md)
before the first Julia probe. The [manual](audit_survival_2026_12_30_unit_reports/U1_report.md)
and [assisted](audit_survival_2026_12_30_unit_reports/U2_report.md)
reports separate the initial search from the later neighbour review.
These are independent retrieval paths with a shared brief. Neither
was blind to the starting hypotheses.

| Item | Manual words and evidence | Assisted words and evidence | Missing guidance and action | Failing control and verified result |
|---|---|---|---|---|
| 57.14 | 8,384 · direct call and lazy label | 8,384 · hook search found the prior review | Graph had no hook subject. Both looked at the builder and separated selection. | Broken bracket accepted before repair. Now refused, default unchanged. |
| 57.12 | 12,170 · D and RV3 raw logs | 12,170 · same logs after file search | Markdown alone missed the fixture and contrary output. Force three passes and also run today's selector. | An empty reference claimed a 512-bit gap. It now fails with a distinct reason. |
| 51.5 | 9,862 · U0 and the U3 split | 9,862 · graph to later run, U0 and possible earlier failure | Assisted review missed the 636/259 split. The first boost hypothesis was wrong. Observe all exits. | One particle changed on one arm gives six mismatches and fails. Real masks agree. |
| 57.13 | 11,045 · F7, forwarding and placement tests | 11,045 · F7 and the declaration walker | No original failing line fixture. Both proposed comparing an identical member and its placement. | Two passes admitted with 298 losses on pass two. Now one, with the original member guard retained. |

Replaying the four diagnosis queries and word counter in the plan gave
16,309 words across the union for **each** path. The old mandatory
collection at `9276e119` had 61,575 words, 45,266 more than the union.
Counts exclude partial collateral reads, source, archives and guides.
The two paths saved the same amount against that historical requirement.
This comparison measures neither time saved nor an improvement in
correctness. Both found the conflicting pitch evidence. Neither reviewer
recommended changing the physics to eliminate the losses.

## Search and reference verification

The [survival probe](survival_2026_12_30_evidence/survival.jl) produced
the [baseline](survival_2026_12_30_evidence/base-survival.txt) and
[final readings](survival_2026_12_30_evidence/survival.checked).
Each trace separates the selector by calling it again on the finished
element under the same delegate and matching its suffix.

| Precision | Search before → after | Selector before → after | Compiled gradient, both runs | Passes |
|---|---:|---:|---:|---:|
| Float32 | 0 → 62 | 2 → 2 | −2.7198756 | 2 |
| Float64 | 0 → 62 | 2 → 2 | −2.719875790859574 | 2 |

The **minor** bypass was in [survival_edge_k1](../../src/contracts/rounding_reader.jl#L1329).
The two endpoints and 60 bisections now use the same scoped predicate
as final selection. The threshold remains 0.25 and the edge target
0.250025. An always-zero predicate must fail at the bracket, before
a moved turn pin can mask the mistake.

[D's fixture](simplification_batch_s4_2026_12_13_evidence/D/probes/d_read.jl#L59)
has length 3 m, gradient 0.5, eight steps, default order two, and
**both** pitches 0.01 rad. The [RV3 summary](simplification_batch_s4_2026_12_13_evidence/RV3/report.md#L101)
says it was unreproduced. The [Float32](simplification_batch_s4_2026_12_13_evidence/RV3/out/rv3_pitch_beyond_Float32_n2000_base.excerpt.out#L129)
and [Float64](simplification_batch_s4_2026_12_13_evidence/RV3/out/rv3_pitch_beyond_Float64_n2000_base.excerpt.out#L119)
base logs show the failure. Today the selector stops at two. Forcing the
old three passes at 2,000 particles gave 2,000, 2,000 and zero alive in
each precision. A one-pass run verified. The all-dead aperture control
still reports nothing judged. A deliberately narrow Float64 drift
still fails leaf verification.

The **minor** diagnostic error showed a 512-bit gap of NaN for zero
particles. The [exact reader](../../src/contracts/rounding_reader.jl#L343)
now names the missing final survivors, leaves the result unverified and
identifies the unrun nudge and rebuild. The 256-bit input nudge still
uses 2^−180 and ±2^−40 with tolerance 2^−20 and the 32-bit floor.
A mixed failure preserves the leaf finding in the verdict.

The neighbour audit exposed a **moderate** false pass. Changing only
the rebuilt aperture's horizontal limit to 1 nm or 60 μm left zero
or eight of the 16 sample particles in each precision. Skipping the
nonfinite pairs had reported a gap of zero and verified both cases.
The comparison now requires the same nonempty surviving indices before
measuring a gap below 2^−100. The unchanged 1 m control verifies.
See the [injection](survival_2026_12_30_evidence/empty.jl) and
[result](survival_2026_12_30_evidence/empty.checked).

## Where the losses occurred

The [U2 report](simplification_batch_s1_2026_12_11_evidence/reports/U2_report.md#L113)
and lesson L4472 attributed 895 losses to the aperture. The
[verified U0 supplement](simplification_batch_s1_2026_12_11_evidence/U0/out/c1_supp_n2000.inst.tsv#L5)
gives the pass count. The [U3 log](simplification_batch_s2_2026_12_11_evidence/U3/out/u3_instances_final.out#L103)
distinguishes 636 logged and 259 unattributed. The
[later comparison](cuda_device_2026_12_29_evidence/single-output#L29)
stopped at two passes. Its [tight aperture](cuda_device_2026_12_29_evidence/single-output#L206)
is a separate one-element experiment.

The [exit observer](survival_2026_12_30_evidence/trace.jl) inserts a
snapshot after each spec and checks the survivor mask against a fresh
uninterrupted line after every pass. One task advances one turn at a
time, as in the historical census. All particle IDs and pass numbers here
start at one. The observer adds one to the task clock. The
[historical](survival_2026_12_30_evidence/s1.trace) and
[current](survival_2026_12_30_evidence/current.trace) traces include
the starting coordinate digests and every first-loss ID. All ID rows
match across revisions, and each run asserts exact CPU and CUDA
agreement on the first failed pass and element.

| Fixture | CPU particles lost | CUDA particles lost | Matching NaN coordinates | Compared coordinates |
|---|---:|---:|---:|---:|
| 36 specs, pass 1 | 0 | 0 | 0 | 12,000 |
| Same line, pass 2 | 0 | 0 | 0 | 12,000 |
| Same line, pass 3 | 895 | 895 | 5,370 | 6,630 |
| Tight ellipse alone, pass 1 | 1,370 | 1,370 | 8,220 | 3,780 |

These counts hold separately in Float32 and Float64 on both revisions.

1. At the [corrector's first drift](../../src/elements/ptc_finite_length.jl#L716),
   slot 33, particle 171 was the first of 259 newly nonfinite exits.
   The squared normalized longitudinal momentum is the squared total
   momentum minus the two transverse squares,
   `(1+pz)^2 - px^2 - py^2`. Recomputing it from each incident state
   in Float64 selected exactly those 259 negative values. The closest
   distance to zero exceeded 0.0063. The [drift](../../src/elements/lattice_magnets.jl#L576)
   marks an unphysical particle dead.
2. At slot 36 the final 1 m ellipse stopped 636 more, starting with
   particle 46. Among the live entrances, `(x/a)^2 + (y/b)^2 > 1`
   selected exactly the new IDs. The closest distance from one exceeded
   0.00039. Both task counters logged 636 with and without observers.
   None of the first 16 particles died on this line.
3. The standalone 70 × 56 μm ellipse stopped particle 25 first.
   Six NaNs per dead particle explain the coordinate count. The mask
   control zeros finite coordinates on both arms and compares with
   zero absolute and relative tolerance. Killing one additional live
   particle on one arm fails with six one-sided NaNs. The separate
   backend validation judges surviving values.

The observed deaths follow the existing physical-domain and aperture
rules. The composed fixture targets two passes. Three passes provide
a diagnostic, with no change to the target, aperture or loss logic.
The `65d772b` census source and integrated `db5533a8` have the same
composed builder. U2's private `c60b55d` object was unavailable.
The [current builder](../../src/contracts/Contracts.jl#L2269) uses
turn values for the two modulated cavities, including explicit lane 2
for stream 7002. Both runs use the typed initial beam, 16-entry tables
and Philox 123456789. These are replays of the two builders at four
threads. The comparison does not establish bitwise identity of every
cavity draw or reproduce the original 16-thread process.

## Placement and the neighbour audit

The **moderate** selector error matters even when the beam retains some
particles. [Unit D](simplification_batch_s4_2026_12_13_evidence/D/report.md#L79)
gave no line fixture. The independent fixture uses the
[existing F7 magnet](../../test/suite/rounding_float64.jl#L118), a
2.5 m quadrupole with gradient 2.5, order four, eight steps and
0.45 mm offset in each transverse plane. Placing a one-element line
applies the [same entrance and exit maps](../theory/beam_line_composition.md#L314)
as placing that magnet. Identity markers do nothing between them.

| Form | Turn two live of 400 | Turn two live of 2,000 | Selected before → after |
|---|---:|---:|---:|
| Bare | 400 | 2,000 | 2 → 2 |
| Direct placement | 102 | 575 | 1 → 1 |
| Placed line, same member | 102 | 575 | 2 → 1 |
| With marker | 102 | 575 | 2 → 1 |
| With 1 cm drift | 93 | 534 | 2 → 1 |
| With second 1 cm quadrupole | 89 | 520 | 2 → 1 |
| With 0.03 rad design roll | 97 | 549 | 2 → 1 |

Results agree across precisions. At zero curvature the
[five-probe rule](../design/rounding_simplification.md#L561) reduces
to the maximum absolute transverse momentum over both planes and all
passes, with a nonfinite exit scored as infinity. Independent excitation
of the on-axis probe and the four axis offsets gives 0.16646 on the
bare second pass and infinity on each placed second pass. The first
placed peak was below 0.022 in every case. Both the declared bound
and the turn limit now stop at one. No tracking map changed.

The [frame lookup](../../src/elements/beam_line.jl#L1234) takes its
probe type and curvature from the enclosed magnet. Multiple straight
magnets of a common type share that scale. Identity maps are ignored
during lookup. The placement itself is tracked intact. Mixed maps
including apertures and lines with multiple curved bodies retain the
member checks alone. No general criterion for such assemblies was
derived. Field-free curved drifts retain their exemption.

The [first draft](survival_2026_12_30_evidence/draft.patch) passed the
placement examples but replaced the individual safeguards. This would
admit an opposing pair with a 0.375 first kick, above 0.25, and zero
net exit kick. The converse pair has 0.1875 per member and 0.375 at
the exit. The [guard](survival_2026_12_30_evidence/guard.jl) rejects
both. A compensating quadrupole pair that allowed three turns in the
draft is limited to the member's one. The
[declaration walk](../../src/contracts/rounding_reader.jl#L131)
preserves the member gates and stops descending on a failed placement.
The suite now uses that walk for its unfiltered cause inventory too.
The instrument counted five and nine full placement probes on the
draft's four- and eight-quadrupole chains, respectively, and
[one on each](survival_2026_12_30_evidence/guard.checked) after repair.
No runtime speedup was measured.

## Scope and verification

Octopus compiles element specs into runtime maps. A tracking task applies
them on CPU threads or CUDA. The host rounding reader selects the passes
to judge and checks a 256-bit reference. The backend contract checks
agreement on caller-supplied inputs. Each serves a different purpose.

The writer inspected the following seams directly. Both independent
reviews were targeted source and archive reads. Their reports above
give the additional files and unexecuted leads. This was a scoped
neighbour audit, excluding new solvers, beam physics derivations, timing
studies, changes to the graph and campaign automation.

| Requirement | Writer's coverage and executable evidence |
|---|---|
| Survival | Changed functions line by line in [lattice_magnets](../../src/elements/lattice_magnets.jl#L2735), [misalignment](../../src/elements/misalignment.jl#L407), [design roll](../../src/elements/ref_tilt.jl#L81), [assembly](../../src/elements/beam_line.jl#L1234) and [reader](../../src/contracts/rounding_reader.jl#L1089). Inspected nominal [turn forwarding](../../src/elements/turn_modulated.jl#L43), [marker identity](../../src/elements/thin_elements.jl#L41), [wrapper ownership](../../test/suite/turn_modulation.jl#L340) and the element-boundary walk in phase6d_track.jl. Probed direct, nested, rolled, compensating, additive and aperture controls. |
| Reference | Changed functions line by line in the reader, including sampling, nudge, rebuild, exact result and verdict. Inspected [triage](../../validation/rounding_triage.jl#L403), [fingerprint](../../validation/lattice_magnet_fingerprint.jl#L254) and [existing negative controls](../../test/suite/rounding_float64.jl#L450). The two-tree fingerprint benchmark is outside scope. |
| Loss | Reviewed [contract setup](../../src/contracts/Contracts.jl#L2081), line builder, [coordinate comparator](../../src/contracts/Contracts.jl#L3376), [loss summary](../../src/elements/aperture.jl#L743), [aperture kernel](../../src/elements/aperture.jl#L320), [observer turn](../../src/tasks/Tasks.jl#L2345) and corrector drift. Matched against the physical-domain and ellipse checks above and [the validation driver](../../validation/tracking_backend_consistency.jl#L237). |
| Verification and workflow | [New shared tests](../../test/suite/common.jl#L1230), both rounding files, [loss test](../../test/suite/beam_core.jl#L2772), [workflow tests](../../tools/harness/test_workflow.py#L136), migration reader and item routing. Reviewed the staged index, diff, generated snapshot, declaration manifest and accounting separately. |

With Julia 1.12.4 with four threads, NVIDIA RTX 4500 Ada and the tracked
manifests, the [extracted checkpoint](survival_2026_12_30_evidence/extracted.txt)
ran with CUDA hidden. The two new blocks passed 63/63 each and the
loss comparator passed 14/14. ForwardDiff and MPICH_jll were unavailable
to the extraction. Metadata validated 665/665 defaults and 37/37 runtime
variants. The registered radiation identity warning was visible. Both
help forms ran for line, quadrupole and sector bend. The registry
snapshot matched. The [protected manifest](../../tools/harness/protected.tsv)
matched byte for byte. The symplecticity script passed its finite
difference cases and the separate Lorentz determinant and inverse check.
The [verification excerpts](survival_2026_12_30_evidence/verification.txt)
also record the extracted architecture and control-character checks
(49/49 and 3/3), the 17 workflow tests and the
[ledger mutations](survival_2026_12_30_evidence/ledger_controls.py).
The standalone [backend script](survival_2026_12_30_evidence/backend.txt)
completed with CUDA required. Its composed-line contract at two turns
reported a maximum CPU/CUDA absolute difference of 1.3183898417423734e−16,
absolute and relative tolerances 1e−10 and zero one-sided losses.
For each precision 311 instances met the generic rule of
32 × max(envT, 1) ulps of scale with no unjudged instance. The 8- and
32-cell BBSCL cases run only on CPU. The original metadata and tracking
kernels were unchanged.

The [negative controls](survival_2026_12_30_evidence/controls.txt)
separate the earlier reader from the first candidate. On `a8ee39e6`
the final blocks had 76 passes, 46 failures and four errors. All four
errors were explicit refusals to probe a misaligned CompositeLine.
The failed assertions independently demonstrated the hook bypass,
wrong selected turns, wrong declarations and missing reference
diagnostics. The intermediate guard had eight failures in 12 tests,
and the reference control failed six of eight. They now pass 12/12
and 8/8 respectively. The [replay instructions](survival_2026_12_30_evidence/README.md)
give the commands, thresholds and initial harness mistakes. The [targeted checkpoint](survival_2026_12_30_evidence/target.txt)
ran the structural core, element tracking, beam core, turn modulation
and both rounding files with CUDA active. It counted 324 units once each,
zero failed or skipped units, 22/22 accounting and 24 files excluded by
selection. Only the documentation, evidence and Python workflow
fixture changed afterward. The Julia gate still covers the final tree.
The delivery commit records the full gate, limitations and exclusions.

## Lessons for orchestration

- Item 69 still returned exit 2 for the pending geometry decision after
  handoff approval. All four trial queries returned 0. The graph followed
  the Gaussian contract to a recorded run. Querying the hook directly
  returned 1, unknown subject. File search remained essential.
- The [interruption exercise](survival_2026_12_30_evidence/recovery.py)
  stopped a monitoring process after a live observation. The
  [two resumed adapters](survival_2026_12_30_evidence/recovery.txt)
  found a single Julia process with the same host, boot, namespace,
  PID and start. A running validation remained unverified. No native
  client session was restarted. The next round still needs to prove
  recovery across fresh sessions and after a process exits.
- Removing the four completed rows made the workflow test report
  unmatched inherited keys. Its original migration fingerprint was
  being applied to a later queue. Test that fingerprint on `a6cbcc27`,
  then reconcile the live queues plus the four archived titles and keys
  to it, retaining the live declaration and pending-decision checks.
  The standalone migration reader remains specific to the migration.
  A later campaign needs a general way to follow verified closures.
- **Minor fixture defect.** Copying a pending handoff over the approved
  temporary checkout made test_clean_public_copy stop at index creation
  with “startup approval pending”. The fixture now checks the refusal
  and absence of an index, then restores its own approved test document.
  The [session guard](../../tools/harness/session.py#L42) is unchanged.
- The writer recorded one closeout proposal linking contrary raw evidence and separating
  statement, source, run and decision in each campaign record. This
  proposal grants no new authority. Graph expansion stays separate.
  An unresolved physics choice, a missing check or an unavailable
  matching input cannot establish closure.
