# Beam replacement after the correctness campaign

**Status: awaiting approval.**

## 1. State and verification

The delivered revision is 61bfa511. Expect clean main one local Markdown
handoff commit ahead of that remote tip. Verify before editing. Report
differences and preserve later work. The detached paper checkout was clean
at 800d7465. No job from this campaign remains to monitor.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main 61bfa511^{tree} 61bfa511^
git ls-remote origin refs/heads/main
git diff --name-only 61bfa511 HEAD
git log -1 --format=%B 61bfa511
cat result/correctness_20261228/second/full.receipt
sha256sum result/correctness_20261228/second/full.log
head -6 result/correctness_20261228/ci557.txt
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Both receipt trees must equal 61bfa511's tree. The recorded HEAD was
its parent 36b78dd4. Use the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26)
if needed. The [tracked evidence](history/correctness_2026_12_28_evidence/README.md)
includes the probes and the earlier failures.

## 2. Completed work

The [audit](history/audit_correctness_2026_12_28.md) covers the five
approved fixes, the 56 to 48 row reconciliation and all three study
questions. The final four-thread CUDA gate used eight workers, with all
1,071 units exactly once, 94/94 accounting and 30 CUDA scripts passed.
The first gate missed a Twiss census title. The rerun included it.
See the delivery commit for the exclusions.

[Push CI 557](https://github.com/xud929/Octopus.jl/actions/runs/52288898755)
passed on 61bfa511. All six CPU shards and the join reported the same
1,071 units exactly once. All six MPI launches and both PIC contracts
were checked, including the expected refusal at three default ranks.
The two added CPU-only skips concern the CUDA slice buffers and ran in
the local CUDA gate. The local log extract is
`result/correctness_20261228/ci557.txt`.

The local handoff commit rides the gate of the next push.

## 3. Proposed next task

The owner asked for a comprehensive check of whether the built-in
`BeamSwapAction` is still needed. My recommendation is to retire it
subject to the decision below. See [the open row](todo.md#open-most-actionable-first)
and [the removal checklist](history/audit_correctness_2026_12_28.md#removal-checklist-if-approved).
The action is still available and its source is now protected.

1. Confirm the remaining use cases and rerun the
   [comparison](history/correctness_2026_12_28_evidence/swaps.jl) before
   removal. Save a small legacy artifact with a swap row as a compatibility
   control. Inventory all callers, schema and TOML exclusions, scopes,
   wrapper and reference handling, and tests before changing admission.
2. If approved, replace routine turn-boundary use with consecutive
   `execute!` calls on the same task and the incoming beam. Document
   continuation, attachment, absolute turns, storage ownership, reference
   and file-backed output. Give the removed spelling a named migration
   diagnostic under the [owner's API rule](history/owner_decisions_2026_12_05.md).
   Keep generic actions, schedules and both MPI callback tests. Use a
   counted test action for the one-rank run and multi-rank refusal.
3. Remove only the action-specific implementation. Retain read and append
   support for existing `source = "swap"` records. Verify the old artifact
   with the new reader. Check the partner beam, loss and persistent-label
   ownership, ramp corrections, error recovery and fresh-beam reuse.
   Regenerate the registry snapshot. Revisit every affected test and
   contract on CPU and CUDA.
4. Apply the AGENTS.md routes “Change public documentation or APIs”,
   “Change CUDA-reachable or concurrent code”, “Audit, correctness
   review, or post-campaign neighbour audit” and “Finish and commit any
   change”. Apply the example and configuration routes where touched.
   Finish with indexed evidence, ledger updates, a targeted neighbour
   audit, the required targeted checks, and a full four-thread CUDA gate
   on the final tree. Only after it passes, fast-forward main if approved
   and verify the push CI shards, MPI launches, PIC contracts and join.

The near-round strong-beam and wide-core accuracy study remains a separate
follow-up. The current declared limits and row titles must stay in force
until tested replacements are accepted.

## 4. Recommended setup

Use the development checkout, Julia 1.12.4, four threads and a private
first depot on the RTX 4500 Ada machine. Allow several hours for the full
gate and push CI. Use high reasoning effort and independent reviews of
artifact compatibility and lifecycle coverage. Keep a single suite on
the machine at a time. Check other checkouts before launch and monitor
host load, CPU affinity and GPU users. The [monitor](history/correctness_2026_12_28_evidence/monitor.py)
was used for the last gate. No new worktree or cluster job is proposed.

## 5. Reading list

Read [AGENTS.md](../AGENTS.md), the [session guide](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md), and the
[beam replacement review](history/audit_correctness_2026_12_28.md#beam-replacement).
Read the relevant guides before editing and the [audit protocol](comprehensive_audit.md)
before the review. The review names the affected code and tests.

## 6. Decisions for the opening interview

Ask together before editing.

* **Retire the concrete action?** The owner reports no production use.
  Consecutive windows reproduced all six final coordinates and first
  moments in the boundary comparison. A replacement between elements
  erased one kick, and a coordinate copy kept the original reference
  even when the provider's beam had another energy. Confirm whether
  anyone needs this in-line or single-window behavior. If yes, keep the
  action and document that use case.
* **Approve the proposed scope and gated delivery?** Include legacy artifact
  compatibility, the migration diagnostic, test and documentation updates
  and a fast-forward push after the full CUDA gate. No history rewrite,
  other checkout edits or change to numerical thresholds is proposed.

## 7. Risks

A new beam replaces a physical object. The old action only copies equal-length
coordinates into existing storage. Do not silently translate an in-line
replacement into a turn boundary. A reference program can reject the
incoming beam at the next turn. A memory image and file-backed append have
different history behavior. Keep the test for each control capable of
failing. In particular, check the active turn and distinguish the initial
coordinates. Run the Twiss title-selection test if a new test calls
`analyze`.

## 8. Approval
