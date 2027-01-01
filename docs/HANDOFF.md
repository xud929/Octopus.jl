# TODO closure loop · second batch, round four

**Status: approved, 2027-01-01.** Continue within the existing approval
and amendment in section 8.

## 1. Verify the transfer

On acnlinj4 use the private checkout. Expect a clean local main at
the commit containing this handoff and no remote. Verify the fresh
client, reservation, preceding closeout, three prior checks, schedule
and remaining time against the private records. Check for a stop,
active suites and GPU workloads before taking the ticket.

```sh
git status -sb
git log -5 --oneline --decorate
git worktree list
git remote -v
tools/agent resume
tools/agent doctor
date +%s
```

## 2. Done and owed

This plan has three substantive commits. The reviews cover
[magnet writes](history/audit_todo_magnet_strengths_2027_01_01.md),
[fixed cavity lengths](history/audit_todo_dual_cavities_2027_01_01.md)
and [typed global draws](history/audit_todo_typed_rng_2027_01_01.md).
The first two passed targeted CPU and CUDA checks. Two CPU-only
case L rows per precision remain for the suite. The RNG check
passed 24 execution probes, six live checks and 126 neighbour checks.
The targeted four-thread package run used one worker and active
CUDA. The 26 core units passed 431 assertions. The fast lane
skipped the CUDA validation scripts. The selection omitted the
28 other files named in the [summaries](history/todo_typed_rng_2027_01_01_evidence/checkpoint.txt).
The extracted negative control lacked ForwardDiff and MPICH_jll.
The layout replay printed its one synthetic skip.

The original attended coordinator owns the four-thread full CUDA
gate on the assembled batch, delivery and reconciliation of
[CI 567, attempt 1](https://github.com/xud929/Octopus.jl/actions/runs/53094635893)
on `9ce676c1`. No push from this plan. No suite or review carries over.

## 3. Next work

Finish [OCT-MIGRATION-FORMAT](todo.md). Use evidence independent of
the `turn_modulation` format to distinguish stripped stage-7 controls
from real older controls. Test two stripped records and report missing
provenance explicitly. Keep tolerances and archived inputs unchanged.
Recheck all four task predicates on the assembled commit. Leave an
awaiting handoff for the original attended coordinator to review
the plan and deliver the batch. This is the last task in the plan.

## 4. Setup

Use the approved model at high effort, one private writer, two
independent read-only reviewers in separate clones, private first
depots, four threads for coordinator Julia tests and one CPU thread
per reviewer. One suite and one GPU workload on the host. The
remaining estimate is 55 minutes including transfer. The forecast
showed 64,963 seconds left including the protected 18,000.
Recheck on arrival.

## 5. Reading

Use the Start the TODO closure loop, Start or end a session,
Understand current work, Audit, Diagnose, Change public documentation
and Finish and commit routes in AGENTS.md. Include the validation
route for the comparison work. Read the private operations, the
[ledger](todo.md), [lessons](experiences.md), [campaign guide](guides/campaign.md),
[older records](history/audit_todo_migration_repeats_2026_12_31.md#older-records)
and U4-2 there. Use the frozen evidence paths and verification matrix.

## 6. Decisions

Only the original attended coordinator owns shared delivery and
the next plan. Preserve the open signature and suite binding checks
for later triage. Exclude protected declarations, scientific rewrites,
pending decisions, tolerance changes, live client trials and OCT-LOOP.

## 7. Risks

The format name alone cannot date the producing code. Check what
the producer recorded before interpreting missing output. Run
the exact transfer command with one thread, CUDA hidden and
separate output streams. Keep the Julia depot exclusive during
each check. The 71.6 verifier loads ForwardDiff offline.

## 8. Approval

The owner approved the proposed TODO closure scope on December 31,
extended the run to 24 hours and explicitly requested automatic fresh
coordinators without a session count limit. Start at the first approval
clock reading, 2027-01-01 01:42:08 UTC (1798767728). Expire at
2027-01-02 01:42:08 UTC (1798854128), including verification, CI and
closeout. No transfer, pause, retry or new plan resets this clock.

Start with OCT-SHARD-HEADER, then prioritize OCT-MIGRATION-REPEATS,
OCT-MIGRATION-ARITY and OCT-FIXTURE-RANGE. Each coordinator checks
the live TODO ledger, ranks eligible engineering work by impact,
dependencies and time, and carries on in fresh sessions while work
fits. Use successive bounded plans with the existing scheduler.
Review each completed plan before admitting the next from the live
ledger. Keep frozen plans intact. Preserve the OCT-LOOP trial for
its own approval. Exclude scientific rewrites, decisions, protected
declarations, deferred work, private inputs and live client trials.
Record discoveries separately and repair small confirmed defects
within scope. Preserve all numerical tolerances.

Use acnlinj4, a private execution clone without a push remote,
local state with tested backups, project files and reproducible
evidence. One writer integrates scoped fixes, tests, validation,
indexed evidence, lessons, ledger and handoffs in local commits.
Use the current model at high effort and two independent read-only
reviewers in separate clones per round. Allow one suite on the host,
one GPU workload, private first depots, four threads and up to eight
suite workers. Require negative controls, targeted checks, neighbour
audits and cumulative verification. Reconcile existing work on every
transfer. Release the writer, reserve one launch, then verify the
actual new client and claim. No speculative retries.

Budget up to 19 hours for engineering and at least five hours total
for verification, delivery, CI and closeout. Price these again as
work progresses. Review batches at three to five substantive commits.
Only the original attended coordinator may fast-forward shared main
and push each 3–5 substantive commit batch to unchanged upstream
after a passing four-thread full gate on the exact batch. Include the
five local Markdown commits in the first delivery.
Check CUDA and all applicable matrix requirements. Watch CI by SHA
and attempt through the join. Prioritize failures. Independent work
continues during CI. Reconcile its verdict before the next delivery.
Carry a short batch forward locally.

Allow one reviewed retry per task and one gate retry within time.
Stop after two consecutive attempts without progress, on ambiguous
ownership, pause, revocation, expiry or no eligible work that fits.
Leave an awaiting handoff at a stop. No unattended shared-history
writes, service, schedule, history rewrite or standing authority.

### Owner amendment, December 31

The owner requested incremental attended delivery after **every**
three to five substantive commits, including multiple pushes during
the original 24 hours. Do not wait for the deadline. Continue
independent development during CI. Before the next publication verify
the preceding CI result, the exact passing tree and unchanged upstream.
The original deadline, resources, stop rules and other terms remain.
The owner also requested removing the scheduler's eight-session ceiling.
Keep each plan bounded by the eligible task count and any explicit
lower owner limit. Test more than eight tasks, update the operator
guide and preserve the current frozen schedule.
