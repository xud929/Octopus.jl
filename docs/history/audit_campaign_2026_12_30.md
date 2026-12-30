# Supervised campaign trial and neighbour audit

**Result, 2026-12-30.** A single consumer executed two dependent tasks
in fresh Codex sessions while accepting 100 other proposals. The writer
interrupted the coordinator during the first verifier, observed that
same verifier alive, and resumed without another attempt. The second
session calculated 5,370 NaN coordinates for 895 particles from the
first session's output. The fully assembled change passed both checks
and was staged only in a disposable repository. This demonstration
does not grant ongoing authority to operate on the shared branch.

## Ledger archive

| Item | State | Completion evidence | Source |
|---|---|---|---|
| Multi-session campaign orchestration | Closed | Bound the two-session goal, eligibility and resources. Test interruption, exhaustion and identity. Stage verified work privately and exercise the delivery boundary with fixtures. | [Original scope](campaign_orchestration_2026_12_30.md) and [combined design](../design/campaign.md) <!-- task: OCT-CAMPAIGN --> |

One project item closed. The two trial tasks are fixtures. No accelerator
physics task closed in this round. The owner approved a single writer,
two read-only reviewers, local commits, the read-only import, the
bounded live trial and delivery of this batch after its gate in
[the interview](https://github.com/xud929/Octopus.jl/blob/c94c3746/docs/HANDOFF.md#8-approval).
The [previous trial](audit_survival_2026_12_30.md) was delivered at
`b1d7a70d`. [CI 563](https://github.com/xud929/Octopus.jl/actions/runs/52736349487)
passed six CPU shards. Its [join](https://github.com/xud929/Octopus.jl/actions/runs/52736349487/job/163281148001)
accounted for 30 files and 1,104 units exactly once. The
[MPI job](https://github.com/xud929/Octopus.jl/actions/runs/52736349487/job/163218334900)
passed 3,085 seam assertions and the two PIC configurations.

## What ran

The [scope](campaign_2026_12_30_evidence/scope.txt) covers scheduling,
evidence and publication. Octopus uses Julia to compile accelerator
models and compare CPU and CUDA tracking. The orchestration code runs
outside that runtime. The [operator guide](../guides/campaign.md) defines
the worker contract and the separate publication step. No Julia code,
scientific threshold, reference value or physics policy changed.

| Observation | Evidence and qualification |
|---|---|
| Local submission | Twenty concurrent producers submitted [100 distinct keys](campaign_2026_12_30_evidence/timeline.tsv) during the first attempt. A separate test delivered each key twice and recovered the original 100 IDs. CLI, Claude and Codex entry points deduplicated a shared key. |
| Eligible work | The disposable ledger added two named tasks to the 47 open at the time of the live trial. The old decision 69 stayed pending. Only the two explicitly selected digests were approved. |
| Ownership | A competing consumer was refused while a foreground verifier held the inherited lock. The interrupted parent was separate from the verifier. The same verifier identity was running before and after interruption. |
| Fresh handoff | [Live output](campaign_2026_12_30_evidence/live.txt) and [private-record extracts](campaign_2026_12_30_evidence/receipts.json) show two different session digests, two claims, two positive checks, two assembled checks and one staging. The second attempt names the first and consumes its tree. |
| Recovery | An [offline replay](campaign_2026_12_30_evidence/offline.txt) used a standalone JSON worker. The process tests also resume after exit, interrupt the transition after staging and repeat confirmation after commit. |
| GitHub | The public read-only [import](campaign_2026_12_30_evidence/github.json) returned no matching proposals. Synthetic responses exercised the form prefix, label, duplicate, edited condition, missing condition and pull-request cases. No issue was created or changed. |
| Clients | Codex CLI 0.180.0 ran live. Claude Code 2.1.358 reported no login. Both adapters ran with controlled CLI substitutes and the generic process ran end to end. A live Claude response remains unverified. |

The two live sessions ran between 11:30:14 and 11:30:38 local time.
The approved maximum was 1,800 seconds, two CPU slots, three attempts,
one retry and two consecutive attempts without progress. Each task used
one CPU slot. No retry was needed. No worker requested a GPU or a Julia
suite. The live observation used the repaired working copy before
final scope checks and the issue-form addition. The generic replay
and automated tests covered the final implementation. Timing here
identifies the run. No throughput or model comparison is inferred.

The independent verifier reads the [recorded exit trace](survival_2026_12_30_evidence/current.trace).
It extracts the counts at slots 33 and 36 and checks the first file.
The second file must satisfy 259 + 636 = 895 particles and
6 × 895 = 5,370 coordinates exactly. The greater priority of the
dependent task cannot override its unmet dependency. These are integer
checks of stored evidence. No new particle simulation is claimed.

## Traceability and review coverage

The writer reviewed the changed functions, the original CLI, state,
receipt, index and routing consumers, and the ledger and gate guards.
The two read-only units independently inspected the draft at `42031500`.
Their [scheduler report](audit_campaign_2026_12_30_unit_reports/U1_report.md)
and [publication report](audit_campaign_2026_12_30_unit_reports/U2_report.md)
give initial line numbers, reproduction recipes and exclusions.
This is a targeted neighbour audit. The table links the final source.

| Responsibility | Implementation | Test boundary |
|---|---|---|
| Admission and deduplication | [Storage and source keys](../../tools/harness/campaign_store.py#L134), [routes](../../tools/harness/routes.py#L44), [GitHub form](../../.github/ISSUE_TEMPLATE/octopus_task.yml) | Duplicate delivery, edited inputs, protected rows and [mixed clients](../../tools/harness/test_campaign.py#L277) |
| Scheduling and limits | [Approval](../../tools/harness/campaign.py#L70), [claim](../../tools/harness/campaign.py#L160), [dispatch](../../tools/harness/campaign.py#L187), [resource locks](../../tools/harness/campaign_store.py#L80) | Competing consumers, idle wait, priority around a busy GPU, timeout, no progress and retry cap |
| Session and verifier | [Adapter parser](../../tools/worker#L19), [launch](../../tools/harness/campaign_run.py#L100), [replay](../../tools/harness/campaign_run.py#L35) | Client fixture events, [fresh session trial](../../tools/harness/campaign_trial.py#L101), edited worker and wrong process |
| Publication | [Final recheck](../../tools/harness/campaign_publish.py#L80), [publication](../../tools/harness/campaign_publish.py#L179), [full receipt reader](../../tools/harness/checks.py#L110) | Altered output, wrong gate tree, unrelated PID, staged crash, confirmation twice, archived keys and relative links |

## Corrections from the audit

The [negative results](campaign_2026_12_30_evidence/negative.txt)
record four development checkpoints. The first 17-test run had
11 failures including subtests. Three of the next four controls
failed. The first launch-delay probe could not tell immediate
termination from no launch, so the writer replaced its file check
with a launch counter. That control failed once. Four later scope
controls all failed before correction. These are overlapping test
observations, not counts of independent defects.

- **Major, ownership and freshness.** In the draft an exiting leader
  could leave a child alive across a retry and a failed verification
  could release its session ID. Pass locks through the launch chain,
  stop surviving group members, reserve the returned session early
  and register child identities before exec. A verifier is counted
  only after its own exit and required verdict. Reject repeated
  Codex turns, extra answer messages and tool activity.
- **Major, closure.** A first test requiring absence of the second
  output passed before the second task created it. The first draft
  accepted both. Recheck every predicate after all patches and ledger
  changes. A zero exit with a missing verdict, stale check file,
  changed tree or mismatched gate process cannot publish.
- **Major, archive.** Preserve stable source keys when moving rows,
  rebase their relative links and set the state explicitly. Reject
  protected titles before dispatch. The coverage check now finds
  additional four-column ledger archives. A first generalization
  also read older two-column tables and failed, so only matching
  archive schemas participate.
- **Moderate, interrupted and partial work.** Reserve uncertain work
  until an explicit review. The old partial batch could neither
  publish nor release completed work. Retirement retains the full
  attempt history and allows a new reviewed plan without claiming
  partial closure. Recheck both per-attempt and campaign clocks.
- **Moderate, execution inputs.** Reimporting an edited unapproved
  issue changes its digest. Pin external program files and protect
  verification programs and nested control files from worker outputs.
  Reject a proposal reusing a pending item's title. A Python
  optimization flag once suppressed the trial assertions. The
  verifier now tests values with explicit failure exits.

## Reproduction and verification

Use a quiet Linux checkout with a local temporary directory. Python
3.11.5 and SQLite 3.41.2 ran the controls. Use a fresh private Julia
first depot. The live variant below requires its own permission and
authentication. It sends only the selected fixture data to the client.

```sh
python3 -B tools/harness/test_campaign.py -v
python3 -B tools/harness/test_workflow.py -v
python3 -B tools/harness/replay.py
python3 -B tools/harness/campaign_trial.py
python3 -B tools/harness/campaign_trial.py --adapter codex --binary "$(command -v codex)"
julia --project=. --threads=4 tools/harness/verify.jl > result/protected.tsv
cmp result/protected.tsv tools/harness/protected.tsv
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate julia --project=. --threads=4 validation/tracking_backend_consistency.jl
```

The [43 campaign tests](campaign_2026_12_30_evidence/tests.txt)
and [17 existing workflow tests](campaign_2026_12_30_evidence/workflow.txt)
passed locally. The [six paired replays](campaign_2026_12_30_evidence/replay.tsv)
found no missing lesson in either arm. The final client compatibility
fixture ran each adapter through verification with a local substitute
for provider I/O. The [offline CI job](../../.github/workflows/ci.yml)
runs both suites, the paired replays and a generic trial without a
client login or GPU. The campaign suite includes
the interrupted monitor and a **synthetic** gate in a disposable
repository. The gate fixture has one file and two test units. It
checks delivery mechanics and cannot certify the Octopus tree.
The [Julia checkpoint](campaign_2026_12_30_evidence/targeted.txt)
matched the protected titles and registry snapshot. The extracted
architecture, control-character, Core.Box and thread-count checks
passed with CUDA hidden. ForwardDiff and MPICH_jll were unavailable
to the extraction. The existing radiation-identity warning was visible.
The standalone backend comparison passed 311 cases per precision
using G, with zero unjudged. Two BBSCL cases per precision were
CPU-only. The prior gate receipt failed against this changed tree.
The delivery commit records the real four-thread CUDA gate and skips.

## Remaining work

No persistent service, installation, unattended publication permission
or remote private queue was introduced. The local directory must be
backed up and retained on its host. Locks are cooperative within one
Unix account. SQLite and a clone cannot confine hostile programs.
Use trusted adapters and reviewed commands. Interruption tests did
not simulate hardware loss or restore a production backup. A failed
bound gate needs attended recovery. The live trial staged in a fixture.
The project delivery still used the ordinary human-authorized commit
and push procedure. A real campaign publication and authenticated
cross-client run remain [open](../todo.md). Standing permissions remain
a [decision](../decisions.md).
