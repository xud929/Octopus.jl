# Gaussian beam accuracy and speed, with CI 558 monitoring

**Status: approved, 2026-12-28.** The owner requested this local
handoff commit, a fresh session to start the expanded plan and transfer
of the active CI watch. Proceed after verification.

## 1. State and verification

Expect clean `main` one local Markdown commit above delivered
`377fe2e186baa5aa790983a3336462360ae0c4f6`. Compare with the remote
and preserve later work. The detached paper checkout was clean at
`800d7465`. No local suite or CI watcher process remains to manage.

```bash
git status -sb
git worktree list
git log -3 --oneline --decorate
git rev-parse HEAD 'HEAD^{tree}' origin/main '377fe2e1^{tree}'
git ls-remote origin refs/heads/main
git diff --name-only 377fe2e1 HEAD
git log -1 --format=%B 377fe2e1
cat result/lifecycle_20261228/full/full.receipt
sha256sum result/lifecycle_20261228/full/full.log
head -5 result/lifecycle_20261228/ci558-progress.txt
uptime
taskset -pc $$
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Both receipt trees must equal `145fbf10f3bdbaadd1358c50b7451f219ecce5aa`.
Check the log hash against the delivered commit. See the
[SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26)
if the shell missed an existing agent.

### First action in the fresh session — resume the CI watch

Watch [GitHub Actions CI 558](https://github.com/xud929/Octopus.jl/actions/runs/52364494131)
for the **push of 377fe2e1**, even when local HEAD differs. At 15:07
Eastern, shards 2, 3 and 6 had passed with 263, 120 and 216 units
respectively and zero exactly-once violations. Shards 1, 4 and 5 were
running and the join was pending. This is a checkpoint only.

1. Use the GitHub connector to fetch commit workflow runs for
   `xud929/Octopus.jl`, event `push`, full delivered SHA above.
   Fetch the jobs for run `52364494131`. Recheck about every three
   minutes until terminal. Continue independent host work between checks.
   The partial receipt is in `result/lifecycle_20261228/ci558-progress.txt`.
2. Verify all six job conclusions and their logs. Check the checkout SHA,
   Julia version, skips and worker counts. For the MPI shard require five
   zero exits (default 1, 2 and 4 ranks, balanced 2 and 3) and the expected
   default three-rank refusal. Verify the seam test passed, including
   one-rank callback counts and divided refusals. Require the PIC contracts
   for (1, 2) and balanced (1, 3).
3. Verify the join used all six reports and accounted for 1,076 units
   exactly once. Record its verdict and the run conclusion. Save selected
   log lines with job links and counts in
   `result/lifecycle_20261228/ci558.txt` and report to the owner.
   A red job needs the first diagnostic and a link. Investigate before
   attributing it to the new study. Do not infer CI from the local gate.

## 2. Completed work

The [beam lifecycle audit](history/audit_beam_lifecycle_2026_12_28.md)
covers all eleven items. The full Julia 1.12.4 CUDA gate at four threads
passed 30 workers, 1,076 units exactly once, 94/94 accounting, 30 CUDA
scripts and 29 examples. Both local MPI PIC checks passed. The commit
records exclusions. The [ledger](todo.md) fell from 48 to 43 rows
with two further subitems closed. Three study questions remain open.

The delivered tree was pushed by fast-forward. This local handoff rides
the gate of a future authorized push. The owner canceled the Markdown
fast lane on an earlier draft. It stopped with exit 137 and gives no
verification credit. Do not restart it for this handoff.

## 3. Next task

Execute the [approved accuracy and speed plan](history/gaussian_accuracy_speed_plan_2026_12_28.md).
It defines the three potential full closures and ten related subitems.
Use the pinned opening ledger and report actual closures. Complete
success could leave 40 rows. The three slicing questions are independent.

1. Make the transition test independently runnable, validate the
   high-precision reference and complete all four `measure_execution`
   follow-ups. Establish separate setup and per-turn costs and verify
   ranking, failures and comparisons.
2. Reproduce near-round and wide-core errors. Compare the current field,
   earlier optimized variants and direct quadrature. Cover the response,
   longitudinal term, switch regions, axis, flat beams and both precisions.
3. Investigate CPU/CUDA differences, host timing spikes, GPU branch cost
   and flat crossings. Test weak-strong fusion independently of the
   evaluator. Compare all three Gaussian consumers and long-turn tunes,
   emittance, luminosity, losses and cost on identical starting particles.
4. Where validated speed and accuracy trade off, offer explicit options
   through the existing element and solver schemas. Keep the current
   default. Give users selection guidance through Julia docstrings,
   `element_help`, `solver_help`, `solver_configuration` and
   `configuration_report`. Record requested and actual choices.
   No separate help API. See the plan for the conditional option design.

Apply AGENTS.md routes “Start or end a session of a multi-session plan”,
“Perform scientific validation or a numerical study”, “Benchmark,
profile, or optimize”, “Audit, correctness review, or post-campaign
neighbour audit”, “Change CUDA-reachable or concurrent code” and
“Finish and commit any change”. Apply the defect, element, public option,
contract and API routes as touched. Show negative controls and recheck
callers and sibling consumers. Include parser and layout checks, metadata,
both help forms, effectiveness contracts, snapshot, backend and
symplecticity checks and the full four-thread CUDA gate. Preserve
provenance, harnesses, reports, numbers, exclusions and ledger updates.

## 4. Recommended setup

Use the development checkout, Julia 1.12.4, four threads, private first
depots and high reasoning effort. Allow several hours. Check host load,
affinity, worktrees and GPU processes again. A separate paper job used
the GPU during drafting. At 15:07 no Julia or GPU compute process was
visible. Avoid competing with a production run. Keep one suite at a
time and monitor the timed interval. No new worktree or cluster job.

## 5. Reading list

Read [AGENTS.md](../AGENTS.md), the [handoff guide](guides/session_handoff.md),
[plan](history/gaussian_accuracy_speed_plan_2026_12_28.md),
[ledger](todo.md), [lessons](experiences.md), the
[theory](theory/near_round_bassetti_erskine_switch.md) and
[validation notes](../validation/README.md). The plan links the
measurement history and previous probes. Read the
[audit protocol](comprehensive_audit.md) before the targeted review.

## 6. Decisions and open questions

Accuracy and speed are coequal. Preserve the current default and require
evidence for any option. Reuse existing schemas. Do not invent an owner
threshold. State the numerical and practical timing criteria before
ranking candidates. If there is no qualifying alternative, report the
trade-offs and retain current behavior. Keep slicing fixed and leave
short-window caching, mixed-precision PIC, beam conversion and generator
restart separate. The owner authorized a local handoff commit and
starting work. A later push requires authorization and its gate.

## 7. Risks

Preserve the ledger titles used by rounding declarations. Keep the
near-round 1,024-ulp bound on px and py and the core's 2,048-ulp bound
on x, px, y, py and pz within their declared domains. Independent
references must distinguish cancellation in the field from error in the
underlying function. Retain luminosity and schedule semantics under
fusion. The extracted transition test previously needed a
[prelude](history/simplification_batch_s4_2026_12_13_evidence/W/probes/prelude_transition.jl).
Reproduce that failure before fixing it.

## 8. Approval

On 2026-12-28 the owner requested equal priority for accuracy and speed,
selectable validated trade-offs, queryable documentation and reuse of
the existing schema. After discussing the expanded scope the owner
requested integration of the suggested items, a local commit, a fresh
session to start the handoff, navigation to that session and transfer
of the CI watch. This supersedes the unapproved draft. No repeat
approval is needed to start.
