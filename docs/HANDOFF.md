# Beam lifecycle and public API consistency

**Status: approved, 2026-12-28.**

## 1. State and verification

Expect a clean `main` two local Markdown commits ahead of 61bfa511.
The first is the earlier proposal at 14f95f7d. The second records the
owner's approval and expanded scope. Verify the state, report any
differences and preserve later work. The detached paper checkout was
clean at 800d7465. No job from this session remains to monitor.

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

Use the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26)
if needed. The receipt names parent 36b78dd4. Both receipt trees must
match the delivered 61bfa511 tree and the log hash in its commit message.

## 2. Completed work

The [correctness audit](history/audit_correctness_2026_12_28.md)
records the five previous fixes, the reduction from 56 to 48 ledger
rows and the beam replacement comparison. The full four-thread CUDA
gate passed 1,071 units exactly once with 94/94 accounting and 30
CUDA scripts. The [push CI run](https://github.com/xud929/Octopus.jl/actions/runs/52288898755)
passed all six CPU shards, the MPI checks and the join. The commit
records exclusions. These results cover 61bfa511 only.

The two local handoff commits ride the gate of the next push.
The [approved plan](history/beam_lifecycle_plan_2026_12_28.md) is
recorded in the [open ledger](todo.md#open-most-actionable-first).
Implementation remains open for all eleven items.

## 3. Next task

After state verification, begin the [eleven-item campaign](history/beam_lifecycle_plan_2026_12_28.md).
The plan gives acceptance checks and maps every item to the opening ledger.

1. Retire `BeamSwapAction` without backward compatibility. Keep the general
   action and scheduling interfaces. Migrate turn-boundary replacements
   to consecutive `execute!` calls and keep the MPI callback controls.
2. Apply Gaussian initialization maps and offsets on the host for CUDA
   counter draws. Verify identical seeded CPU and CUDA coordinates.
3. Distinguish recipe rebuilds in `:beam_initialization` receipts.
4. Record the actual reference-program profile in run artifacts.
5. Derive the bounded-beam numeric guard from counter RNG support.
6. Remove the internal arc-length helper from public error guidance.
7. Reject `template` labels on lines.
8. Normalize nonempty element template labels to `String`.
9. Preserve immediate MAD-X template provenance through translation.
10. Declare and test `BeamLine` placement tags in configuration metadata.
11. Define public option boundaries for both task types and verify
    constructor and schema coverage in both directions at runtime.

Start with the [replacement comparison](history/correctness_2026_12_28_evidence/swaps.jl)
before removing the action. Inventory all callers, contracts and tests
before changing admission. Capture valid behavior and demonstrate
regression failures for the intended reasons. Finish with a targeted
neighbour audit, indexed evidence, updated lessons and verified ledger
closures. Five complete rows plus two subitems could leave 43 rows.
Report actual counts and preserve the three study questions.

Apply the AGENTS.md routes “Start or end a session of a multi-session
plan”, “Diagnose or fix a defect”, “Change public documentation or APIs”,
“Add or modify a solver, policy, or public option”, “Add or modify a
contract or analysis”, “Change CUDA-reachable or concurrent code”,
“Audit, correctness review, or post-campaign neighbour audit” and
“Finish and commit any change”. Apply the element, example and validation
routes where touched. Regenerate the registry snapshot. Run applicable
targeted checks, including configuration metadata and effectiveness,
backend consistency, concurrency, and the affected contracts. Run the
full four-thread CUDA gate on the final tree. Only after it passes,
fast-forward main and verify the CPU shards, all MPI launches including
the expected three-rank refusal, both PIC contracts and the join.

## 4. Recommended setup

Use the development checkout, Julia 1.12.4, four threads, a private
first depot and the RTX 4500 Ada. Allow several hours for verification.
Use high reasoning effort for coordination and independent read-only
reviews of beam ownership, artifact provenance and schema coverage.
The coordinator reproduces findings and owns fixes. Keep one suite
on the machine at a time. Check other checkouts, load, CPU affinity
and GPU use before and during the gate. The previous [monitor](history/correctness_2026_12_28_evidence/monitor.py)
recorded conditions. No new worktree or cluster job is planned.

## 5. Reading list

Read [AGENTS.md](../AGENTS.md), the [session guide](guides/session_handoff.md),
the [approved plan](history/beam_lifecycle_plan_2026_12_28.md),
the [ledger](todo.md), [lessons](experiences.md) and the
[beam replacement review](history/audit_correctness_2026_12_28.md#beam-replacement).
Use the guides and source paths for each operation. Read the
[audit protocol](comprehensive_audit.md) before the targeted review.

## 6. Binding decisions and open questions

The owner approved all eleven items. The legacy swap read and append
requirement in the earlier proposal is withdrawn. No swap-specific
compatibility code or fixture is required. Keep ordinary artifact
continuation, the named migration diagnostic and general callback
coverage. Do not modify existing artifacts or frozen history.

The near-round and wide-core study, CUDA window tuning, a beam conversion
API and generator restart remain separate. No opening decision remains.
Record genuinely new owner questions for the following interview and
continue with independent work.

## 7. Risks

A coordinate copy retained the original reference even when the supplied
beam had another energy. A mid-turn replacement also erased a kick.
Do not silently move an in-line action to a turn boundary. Check the
actual reference, turn and ownership on each slot. Verify that schedule
controls fire. A grid rebuild has no counter key. Check forwarded
constructor keywords at their accepting builder. Run the Twiss census
selection test if a new test calls `analyze`.

## 8. Approval

On 2026-12-28 the owner declined backward compatibility for
`BeamSwapAction`, then confirmed “Ok. Then all suggestions accepted.”
The owner requested the updated handoff be committed locally and a
fresh session launched to start it. This approves the expanded plan
and its gated delivery. Proceed after verification without asking
for the same approval again.
