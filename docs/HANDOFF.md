# Correctness and validation campaign and TODO cleanup

**Status: consumed, 2026-12-28.**

## 1. State and verification

The delivered revision is d21f202e. Expect clean `main` one local
Markdown handoff commit ahead of that remote tip. Preserve later work
and the detached paper checkout, last verified clean at 800d7465.
No job from the previous session remains to monitor.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main d21f202e^{tree}
git ls-remote origin refs/heads/main
git diff --name-only d21f202e HEAD
git log -1 --format=%B d21f202e
cat result/closure_20261227/full/full.receipt
sha256sum result/closure_20261227/full/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Use the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26)
if necessary. Check the receipt against the delivered tree, including
both tree hashes. The recorded HEAD is its parent 5781a88b. Report
differences and protect any newer work.

## 2. Completed work

The [closure audit](history/audit_closure_2026_12_27.md) fixed both
comparison defects and retained two numerical experiments as diagnostics.
Production deposition, sector tracking, thresholds and tune status stayed
unchanged. The first gate hit the 1,800 s watchdog. A fresh four-thread
full CUDA gate with `parallel=8` passed on the same tree, with 1,064 units
exactly once and 94/94 accounting. See d21f202e for the exclusions.

[Push CI 556](https://github.com/xud929/Octopus.jl/actions/runs/52206430819)
passed on d21f202e. All six CPU shards, the six MPI launches including
the expected three-rank refusal, both MPI PIC contracts and the join
were verified. The local extract is `result/closure_20261227/ci556.txt`.
The handoff commit rides the gate of the next push.

## 3. Next task

After verifying the state, start the [approved five-item plan](history/correctness_plan_2026_12_28.md#five-targets-in-order).
Work through these [open rows](todo.md#open-most-actionable-first) in order.

1. Make `survey` refuse compiled runtime objects by name. Start with
   `survey((compile_runtime(DriftSpec(L = 2)), DriftSpec(L = 1)))`.
2. Align static input guards with programmed maps for invalid beta,
   overflow and raw chromaticity tuple lengths.
3. Prevent silent `BigFloat` narrowing in hand-written typed constructors.
4. Reject non-callable runtime operations before tracking or analysis.
5. Protect a `BeamSwapAction` source from concurrent tracking during copying.

Reproduce each on the current tree. Before changing admission rules,
inventory callers, contracts and tests, capture valid behavior and show
each regression failing for its intended reason. Confirm older fixes
by identifying the fixing revision and rerunning the original probe.
If a row is blocked, record why and continue with the others.

**Clean up the full TODO ledger** as part of this campaign. Follow the
[closure rules](history/correctness_plan_2026_12_28.md#ledger-and-delivery).
Review mixed and duplicate rows, preserve outstanding work and append
verified closures with evidence to the dated archive. Report actual
before and after counts separately from subitem closures and merges.

Apply the AGENTS.md routes “Diagnose or fix a defect”, “Change
CUDA-reachable or concurrent code”, “Audit, correctness review, or
post-campaign neighbour audit” and “Finish and commit any change”.
Apply the element, analysis, contract and documentation routes where
touched. Finish with the neighbour audit, indexed evidence, ledger and
lessons in the same commits as the work. Run the matrix's targeted
checks, then the full four-thread gate with CUDA active on the final
tree. Fast-forward `main` only on a pass and verify the new push CI
through all shards, MPI launches and join.

## 4. Recommended setup

Use the development checkout, Julia 1.12.4, four threads, a private
first depot and the RTX 4500 Ada. Allow several hours. Use high
reasoning effort for coordination and independent reviews of geometry,
input validation and concurrency. The coordinator verifies leads and
owns fixes. Keep one suite on the machine at a time. Check other
checkouts, CPU affinity, host load and GPU users before and during
the gate. No new worktree or cluster job is planned.

## 5. Reading list

Read [AGENTS.md](../AGENTS.md), the [session guide](guides/session_handoff.md),
the [approved plan](history/correctness_plan_2026_12_28.md), the
[ledger](todo.md) and [lessons](experiences.md) before editing.
Use the plan's references and only the guides and source paths for
each operation. Read the [audit protocol](comprehensive_audit.md)
before the targeted review.

## 6. Decisions and scope

The five fixes, ledger cleanup, evidence-backed archive additions and
gated delivery are approved. Preserve valid physics, supported limits,
callable objects and existing numerical thresholds. Do not rewrite
frozen history. Retain the three open study questions. The near-round
strong-beam and wide-core study follows separately.

No opening decision remains for this scope. Record genuinely new owner
decisions for a later interview and continue unblocked work.

## 7. Risks

Historical counts can drift. Recheck the registry, preserve references
to active rounding declarations and distinguish a closed subitem from
a closed row. On Julia 1.12.4 avoid rendering a `missing` callee's
`MethodError` inside its catch. Synchronize the beam-swap test explicitly.
The previous timeout did not establish whether another GPU user was
involved. Keep the watchdog and record resource use.

## 8. Approval

The owner requested this handoff on 2026-12-28 and confirmed “All you
suggested are approved, including the campaign and todo ledger cleanup.”
This approval covers the next session's [recorded plan](history/correctness_plan_2026_12_28.md).
Proceed after state verification without asking for the same approval again.
