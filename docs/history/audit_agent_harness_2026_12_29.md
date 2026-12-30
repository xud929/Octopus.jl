# Agent workflow and software ledger review, 2026-12-29

## Scope and outcome

**Agent harness and software ledger** is the single closure. The
[plan](agent_harness_plan_2026_12_29.md) defined five checks. The owner
approved the reading rule, one writer and parallel read-only reviews
in `b0b09948`. The changes give a contributor a terminal route from a
task to its governing guidance, evidence and closeout review.

This is a targeted neighbour audit of that workflow. Octopus derives
element relationships from Julia declarations, checks numerical
behavior through contracts and runs its suite through a separate gate.
We inspected those interfaces as consumers and producers. The scope
excluded rederiving beam physics, changing Julia test infrastructure,
retiming experiments, validating unrelated historical claims and
changing numerical defaults. No scientific tolerance changed.

## Ledger archive

The source of every inherited item is the linked line of
`157e1383:docs/todo.md` and its original finding suffix when present.
These links in the destination tables are the mapping. Counts from
[`check_ledger`](../../tools/harness/reconcile.py#L32) are as follows.

| Measure | Result |
|---|---:|
| Inherited rows | 36 |
| Rows split into multiple findings | 9 |
| Numbered findings plus unnumbered rows | 41 + 26 |
| [Active software items](../todo.md) | 49 |
| [Pending owner questions](../decisions.md) | 8 |
| [Deferred items](../deferred.md) | 10 |
| Items moved out of active work | 18 |
| Inherited closures, merges, new outstanding defects | 0 each |
| New project row at `9276e119`, now closed | 1 |

Splits are lines 50, 51, 56, 57, 58, 60, 68, 70 and 71.
The last remaining finding of 82 keeps suffix 3. Choice 50.1 is a
proposed referral. The triggers for limits 51.4, 57.18 and 58.5
specify when to review them. No owner approval of a new physics rule
is implied. Item 63 retains its numerical tests. Material outside the
table remains outside the counts. The writer verified the ignore rule
with a synthetic note, `git check-ignore` and staged paths before
transferring the separate notes and comparing their complete text.
The private workspace has its own index. Earlier Git history remains
unchanged.

## Knowledge transfer

The initial inventory at `9276e119` found 702 tracked Markdown files
including 698 within 5,904 files under docs. The line-based reader
found 8,101 headings, 3,230 internal inline references and six links
to the lessons. The original 5,598 lines contain 330 H2 and seven H3
headings. L numbers map original opening lines to the sections in
[22 topics](../experiences.md). The migration reader restores relative
targets and compares the preamble and each original section, ignoring
trailing whitespace at section boundaries. It found no orphaned or
duplicate IDs, missing original evidence or identical section bodies.
A second pass kept overlapping lessons, including the related GPU
coverage incidents L1996 and L2134. L1843 and L2551 now surface
replacement guidance at retrieval. The original text remains intact.

For old line citations use the revision cited by the reviewer.
Examples include `24e86833` for the October comprehensive audit,
`89443519` and `9016ea1e` for migration stages 1 and 2,
`439e8314` for stage 7, and `2f4c92c6` for designs at compile.
At the migration revision all 337 original headings resolve by title
and fragment. No inline destination remains unresolved by the reader.
It treats 168 links in the frozen TODO archive and two in the October
audit as relative to the docs root. Those browser links remain as
written. The check covers ATX headings and local inline links outside
fenced code, including explicit HTML IDs. It does not check remote
servers or claim a complete Markdown renderer.

## Traceability and coverage

The coordinator inventoried the public paths, read the complete lessons,
reviewed all new tooling, reproduced leads and checked the boundaries
below. The three unit reports describe independent review of the
pre-correction draft. Their line references precede formatting.

| Requirement | Authority and implementation | Executing evidence |
|---|---|---|
| Open declaration titles | [Rounding reader](../../src/contracts/rounding_reader.jl#L972-L1018), [witness table](../../test/suite/common.jl#L500), [Julia verifier](../../tools/harness/verify.jl) | [Derived manifest](../../tools/harness/protected.tsv), title mutation per distinct key, both precisions |
| Routes and discoverability | [Task table](../../AGENTS.md#task-routing), [topics](../experiences.md), [routing](../../tools/harness/routes.py#L20), [documents](../../tools/harness/catalog.py#L93) | All task rows, nested titles, old slugs and duplicate or missing evidence controls |
| Gaussian field | [Weak–strong model](../theory/weak_strong_6d_model.md), [declaration](../../src/elements/strong_beam.jl#L3506-L3515), [registry](../registry_snapshot.md#L98-L104), [tracking](../../src/track/strong_beam_track.jl#L120) | [Evaluator checks](../../test/suite/strong_beam_scales.jl#L674), [contract driver](../../validation/tracking_backend_consistency.jl#L218-L254), [archived execution](cuda_device_2026_12_29_evidence/single-output) |
| Argument and contrary evidence | [Study](audit_cuda_device_2026_12_29.md#12-the-standard-flat-w-lens), [scope](../../tools/harness/gaussian.toml), [reader](../../tools/harness/graph.py#L51) | Two disposable SQLite rebuilds, equivalent exports, missing relation, deleted measurement and dependency mutations |
| Portable recovery | [CLI](../../tools/agent), [bridge](../../tools/client), [state](../../tools/harness/session.py#L41), [process and receipt checks](../../tools/harness/checks.py#L33) | [Client fixtures](../../tools/harness/test_workflow.py#L267), killed review, stale and matched receipts, repeated review |
| Applying guidance | [Replay](../../tools/harness/replay.py), [campaign reader](cuda_device_2026_12_29_evidence/calls.py) | [Paired results](agent_harness_2026_12_29_replay.tsv) |

The Gaussian pilot ran before moving the other topics. It read the
exact constructor block, avoiding the stored kernel's earlier mention.
The first two pilot builds had 27 nodes and 34 edges each. Compilation
records, inferred source call sites, registry declarations and execution
receipts have different meanings. The graph does not infer a dynamic
call trace from a mention or certify an entire contract from a single
run. Only the pilot is curated. Search covers the wider collection.

The [repaired arm](cuda_device_2026_12_29_evidence/first-start-weak-cuda.tsv)
and [trial](cuda_device_2026_12_29_evidence/first-boundary-W-cuda.tsv)
use the loaded `b85044ca` export and its
[variant](cuda_device_2026_12_29_evidence/call_boundary.py).
For each standard isolated Float64 W case, compare inputs, loss count,
digest and luminosity, take the fifth of nine ordered device samples
and compute 100 times the ratio minus 100. The mixed flat median goes
from 42.664 to 38.393 ns per particle-turn (−10.01%), mixed round
from 75.505 to 92.339 (+22.29%). Sorted changes are −5.80% and +9.13%.
These are re-read historical observations at 131,072 particles, seven
slices and three turns. Rejection stands. Source and manifest checks
cover named dependencies. Current hardware equivalence requires an
explicit settings comparison.

## Neighbour findings and corrections

- [U1](audit_agent_harness_2026_12_29_unit_reports/U1_report.md).
  Corrected the comparison in 58.1 after computing 32768 / 17.6 =
  1861.8. Restored direction of the patch guard and sliced node meshes
  in 54 and 76. A swapped 50.1 and 50.5 originally passed the counts.
  A fingerprint now binds each reviewed source to its queue and title.
- [U2](audit_agent_harness_2026_12_29_unit_reports/U2_report.md).
  The first pilot missed quadrature edits and accepted an absent variant.
  Check the digest from the TSV and open the named experiment source.
  Direct queries omitted their starting node, losing the reason for
  rejection or an entire leaf. Traversal now returns subjects too.
- [U3](audit_agent_harness_2026_12_29_unit_reports/U3_report.md).
  Ordinary Git diff missed hidden edits. Reject suppressed file checks.
  An old gate attached to a new process. Verify a process identity
  line before associating a completed receipt with a check. A refused
  first observation and a renamed task each hid pending review. Read
  empty state safely and surface the stale route.

Nine failing assertions or subtests in the first 14-test run reproduced
the queue swap, two missing dependencies, two query omissions and four
recovery defects. The same 14 tests passed after repair. The expanded
fixtures also verify a positive process binding and forced private
staging. An initial partial-copy fixture omitted public link targets
and failed for that reason. Its replacement uses the full tracked set.

## Reproduction and limits

Run on the migration tree with both historical commits available.
Use an isolated first Julia depot, one suite at a time. The Python
measurements used 3.11.5 and SQLite 3.41.2.

```sh
python3 -B tools/harness/reconcile.py
python3 -B tools/harness/test_workflow.py -v
python3 -B tools/harness/replay.py > result/replay.tsv
cmp result/replay.tsv docs/history/agent_harness_2026_12_29_replay.tsv
julia --project=. --threads=4 tools/harness/verify.jl > result/protected.tsv
cmp result/protected.tsv tools/harness/protected.tsv
```

The Julia 1.12.4 pre- and post-move checks independently matched the
registry snapshot and returned ten title/precision pairs. Both manifests
had SHA-256 `cb4338893cf498870b631b8ca55d6ce2ab5e9c4d1bdb8439e28469253c87429e`.
The Julia gate still owns the numerical witnesses. See the release
commit for the staged tree, actual gate settings, skips and log digest.

The paired replay counts whitespace-delimited words in the old mandatory
lessons and the new common entry plus routed topic files. Other task
reads are excluded from both. Extra words count everything outside
the independently selected minimum sections, an upper bound on
unnecessary reading. Both paths contained every selected section.
The six tasks went from 61,575 words each to 6,016–13,354. Actions
were checked twice with zero repeated incorrect outcomes. In particular
the historical reader already rejected the 4/28 run despite process
success. The comparison measures retrieval and scripted actions.
It makes no estimate of human or model error rates.

The terminal and both adapters ran on local fixtures. The standalone
Codex command was absent. Claude Code was present. No native client
session, installation, hook activation or external transfer of notes
was tested. The private boundary checks used synthetic markers.
The gate fixture is a reduced parallel log. Sequential and sharded
logs require their respective readers. No new physics validation
study or benchmark speedup is claimed.
