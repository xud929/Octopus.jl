# After the comparison and numerical closures

**Status: awaiting approval.**

## 1. State and verification

Identify the delivery by this handoff's commit. It follows 5781a88b
and includes the full staged tree in the gate receipt. Preserve later
work and the separate paper checkout, clean and detached at 800d7465
when this was written.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
delivery=$(git log -1 --format=%H -- docs/history/audit_closure_2026_12_27.md)
git log -1 --format=%B "$delivery"
git rev-parse "$delivery^{tree}"
cat result/closure_20261227/full/full.receipt
sha256sum result/closure_20261227/full/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Use the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26)
if the shell lacks the owner's socket. Verify the exact SHA in the
push workflow, including all six CPU shards, shard 1's six MPI launches
and the join. Check the closing message for exclusions. Do not count
pending checks as passes.

## 2. Completed work

The [plan](history/closure_plan_2026_12_27.md), [audit](history/audit_closure_2026_12_27.md)
and [reproduction guide](history/closure_2026_12_27_evidence/README.md)
cover the delivery. Both comparison defects were fixed. The owner
accepted diagnostic closure for the two numerical studies on documented
limitations. Production CUDA deposition and sector tracking are unchanged.
The failed reference tune remains unavailable. No threshold change or new
public option. No cluster work belongs to this batch.

The full CUDA gate on the final tree and its push were authorized together,
conditional on CI 555 and the local gate passing. Verify the delivery and
read its own CI result from GitHub. The closing commit names the local
receipt and the tree it covers.

## 3. Next task

No further implementation is approved. Start with “Start or end a session
of a multi-session plan” in AGENTS.md. Verify this delivery, then use
“Understand current work or choose the next task” with the owner.
Reproduce any failed check at its own revision before considering a fix.

## 4. Setup

Use Julia 1.12.4 and four threads, with a private first depot. The
archived replays need Python 3.11, NumPy and h5py. Use one suite and
keep GPU timing isolated. The development checkout has the RTX 4500 Ada.
Choose the next review scope, effort and duration with the owner.

## 5. Reading list

Read AGENTS.md, the [session guide](guides/session_handoff.md),
[open ledger](todo.md), [lessons](experiences.md) and the above report.
Follow the routes for the new scope.

## 6. Decisions

The previous approval applied to these three rows only. Ask for the
next scope, production decisions, any archive additions, worktrees
and push permission in one interview before editing.

## 7. Risks

Guard record discovery and comparison coverage separately. Total charge
can be exact while a retained corner disappears. Native Float32 validator
results cannot stand in for public Float64 optics. Measure host load
before and during timing.

## 8. Approval
