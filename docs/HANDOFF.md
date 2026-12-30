# Testing the harness on rounding, survival and loss reports

**Status: approved, 2026-12-30.** Scope and delivery limits are in section 8.
Use the [session guide](guides/session_handoff.md).

## 1. Verify the transfer

Expect clean `main` with two local Markdown commits above
`a6cbcc27374bb31d9129bb94425fca54e1f86838` on `origin/main`.
The first is the field trial handoff (`948945c1`). The second records
the owner's scheduling decision for the round after the trial.
The detached paper checkout at `800d7465` is outside scope.
The local archive and receipts may be absent elsewhere. Compare
both receipt trees to the delivered tree, not the newer handoff.

```sh
git status -sb
git log -4 --oneline --decorate
git worktree list
git rev-parse HEAD HEAD^ HEAD~2 origin/main 'a6cbcc27^{tree}'
git diff --name-only origin/main HEAD
git log -1 --format=%B a6cbcc27
git show a6cbcc27:docs/HANDOFF.md | cmp - result/handoff/2026_12_30_agent_harness_consumed.md
cat result/agent29/full/full.receipt
sha256sum result/agent29/full/full.log
tools/agent resume
tools/agent doctor
```

A previous session's receipt should be unverified against a changed
tree. A fresh clone has no session state. The awaiting handoff itself
blocks `prepare --begin` until approved. Preserve subsequent work and
report differences.

## 2. Completed and owed

The [harness review](history/audit_agent_harness_2026_12_29.md) records
one closure and no inherited closures. The release commit records the
four-thread CUDA gate on `45c366e6`, all 30 files, 1,102 units exactly
once and 94/94 accounting. The [delivery record](history/harness_field_trial_2026_12_30.md#delivery-baseline)
covers CI 562. No previous suite or CI watch remains. This local handoff
rides the next batch's gate before delivery.

## 3. Next work

Use the [field trial plan](history/harness_field_trial_2026_12_30.md)
and [software ledger](todo.md). Target **57.14** (hook bypass),
**57.12** (empty reference) and **51.5** (loss attribution).
Investigate **57.13** (wrapped line) alongside them. The source numbers
are stable keys from the inherited ledger. They are not current lines.

Freeze the initial guidance and expected tests, then produce independent
witnesses in both precisions. Reproduce conflicting reports on matched
inputs. Fix only confirmed defects within the agreed scope. Keep open
items whose evidence remains incomplete. Report closures separately
from tests, investigations and referrals. Publish the comparison table
and a visual trace of the evidence that changed each decision. The
repository-wide graph expansion is a separate approved TODO.

At closeout, carry the trial's findings into the next handoff for
[multi-session campaign orchestration](history/campaign_orchestration_2026_12_30.md).
The owner scheduled implementation for the round **after** this trial.
The existing approval and delivery rules remain in force.

Apply **Understand current work or choose the next task**, **Start or end
a session of a multi-session plan**, **Diagnose or fix a defect**, **Audit,
correctness review, or post-campaign neighbour audit**, **Change public
documentation or APIs** and **Finish and commit any change**. Add the
contract, validation, CUDA or element routes where applicable. Preserve
precision guards, loss criteria, physical defaults and the five
declaration titles. Rerun all affected checks and both rounding files,
the backend comparison and the targeted neighbour audit. Code changes
owe the full four-thread gate with CUDA active for device work.

## 4. Recommended setup

Use one high-reasoning writer and independent read-only reviewers for
manual and assisted retrieval. Keep the same starting revision.
Use this checkout, Julia 1.12.4, private first depots, one suite at
a time and a free GPU for parity. Allow several hours. Recheck load
before the gate.

## 5. Reading order

Start with [AGENTS.md](../AGENTS.md), this handoff, the
[plan](history/harness_field_trial_2026_12_30.md), [ledger](todo.md),
[common lessons](experiences.md) and [workflow guide](guides/agent_workflow.md).
Read the selected topics and standing decisions. Use the commands in
the plan for each item. Take the owner interview before recording a
new local session. The handoff approval edit is the first tracked change.

## 6. Decisions for the startup interview

Confirm the three main targets and the conditional fourth, the comparison
method, review roles, permission for scoped fixes, local commits, GPU
time, push after a passing gate and CI watch. Clarify whether a changed
wrapped-line survival rule is in scope or should remain a decision.
No client installation, general graph expansion, new worktree, history
rewrite or frozen-record edit is proposed. The previous push authorization
was used for `a6cbcc27`.

## 7. Risks

[Placement](experiences/rounding.md#a-survival-check-on-the-bare-element-misses-what-its-placement-does)
can change survival. A small sample can miss every loss. A particle
and a coordinate count differ. An empty or unverified reference cannot
pass. A blocked control must remain blocked. Test interruption and
resume without starting a duplicate check, then run `tools/agent closeout`
before context is lost.

## 8. Approval

On 2026-12-30 the owner approved the trial on 57.14, 57.12 and 51.5,
the 57.13 probe, confirmed fixes, tests, documentation and local commits.
One writer and two independent read-only reviewers compare manual and
harness-guided lookup on the same starting revision, `a8ee39e6`. Record
expected tests before probing and publish the evidence and next handoff.
The owner permits a change to the wrapped-line rule only if matched
tracking proves misclassification. GPU time is approved for CPU/CUDA
comparison and the full four-thread gate. Push the batch including both
local Markdown commits to `origin/main` only after a passing gate, then
watch CI. No history rewrite, existing history edit, new worktree,
installation, graph expansion or orchestration implementation.
