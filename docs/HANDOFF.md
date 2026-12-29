# Selectable Gaussian kicks and the remaining accuracy and speed work

**Status: approved, 2026-12-28.** The owner asked to start this work now
in a fresh session, check CI 559 there and close verified TODOs. Proceed
after verifying and reporting the state. Keep new commits local.

## 1. State and verification

Expect clean `main` with this handoff above the local TODO commit
`9cc9553ce74f670bdc589db8126c40c2564604be`. The delivered commit is
`3f64ae5346afaabd0400363343ec9e4ad2b29623`. Its tree is
`ab8fcaaf3f1388125c28a96ebc8dc264489c1008`. The detached paper
checkout was clean at `800d7465`. Leave it and other workloads alone.
At transfer no local Julia suite or GPU compute job was active.

```bash
git status -sb
git log -3 --oneline --decorate
git worktree list
git rev-parse HEAD HEAD^ origin/main '3f64ae53^{tree}'
git diff --name-only 3f64ae53 HEAD
git ls-remote origin refs/heads/main
git log -1 --format=%B 3f64ae53
cat result/gaussian_20261228/full/full.receipt
sha256sum result/gaussian_20261228/full/full.log
uptime
taskset -pc $$
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Compare both receipt trees and the log hash with the delivered commit.
If needed, see the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26).
Preserve later work. The superseded handoff is in
`result/handoff/2026_12_28_gaussian_comparison_consumed.md`.

### First action in the fresh session

Check [CI 559](https://github.com/xud929/Octopus.jl/actions/runs/52410965548)
using the GitHub connector. Query push runs for the full delivered SHA
in `xud929/Octopus.jl` and the jobs of run `52410965548`. If active,
monitor to completion while progressing independent work. Verify the
checkout, Julia version, six CPU shard logs, skips and join of all six
reports against 30 files and 1,081 units exactly once. Check the five
successful MPI launches, the expected default three-rank refusal,
the seam including callbacks, and the PIC contracts at (1,2) and
balanced (1,3). Save a receipt with job links, counts and selected
verdicts under `result/gaussian_20261228/ci559.txt`. Report the outcome
or first failure with a link. Use the [CI 558 receipt](history/gaussian_2026_12_28_evidence/ci558.txt)
as the format example. CI 558 was for the preceding push.

## 2. Completed work

The [comparison and audit](history/audit_gaussian_2026_12_28.md) and
[evidence](history/gaussian_2026_12_28_evidence/README.md) cover
reference precision, execution measurement, CPU luminosity allocation,
quadrature, fusion and all three Gaussian consumers. The successful
four-thread full CUDA gate on the delivered tree covered 30 workers,
1,081 units exactly once and 298/298 CUDA script assertions. Its
commit records the failed first attempt and exclusions.

The study left 42 open rows. The owner then requested a dedicated
selectable-kick row, bringing the [ledger](todo.md) to 43 plus three
independent slicing questions. The two local Markdown commits ride
the gate for the batch that carries them. No follow-up gate has run.

## 3. Work and closure criteria

Use the opening ledger at `9cc9553c`. Count whole rows and subitems
separately. Preserve unrelated items, including the slicing questions.

1. **Deliver the selectable evaluator if validated** (line 37). Develop
   and test a smooth transition derived from one potential for GL16
   and GL24. Reproduce the hard-cut failure at R = 3 first. Include
   derivatives of the blend in the force, covariance and longitudinal
   response, and examine both radial and anisotropy boundaries.
   Investigate the expanded nonzero-alpha residual on the standard
   path as well. Use independent converged references, step refinement
   and fault injections. Iterate on failures. A prototype alone leaves
   the feature open.
2. **Judge the near-round and wide-core defects independently** (lines
   35–36). Recheck the round-at-IP, 1 mm and 2 mm witnesses, including
   η = 0.005, axes, deep core, both original blend endpoints, η = 0.2,
   core radius one, flat beams, tails and both precisions. A validated
   opt-in method does not by itself repair the default. Close a defect
   only when production evidence supports it. Preserve ledger titles
   used by rounding declarations and verify their dependent tests.
3. **Verify speed and integration.** Repeat the matched CPU and CUDA
   comparisons for weak-strong, Gaussian strong-strong and Gaussian
   PIC including its analytic add-back. Check six coordinates,
   symplecticity, tune, emittance, losses, luminosity ownership,
   short and long timings, allocations and digests. Keep slicing
   fixed. Reuse the [option requirements](history/gaussian_accuracy_speed_plan_2026_12_28.md#4-conditional-user-choice-and-discoverability)
   for all three consumers. Validate effective selection, invalid and
   inactive requests, explicit fallback, help, configuration, snapshots,
   receipts and artifact readback including both slots and continuation.
4. **Follow up on the GPU observations** (line 48, items 3 and 4).
   Isolate the intermittent host delay and the generated-code cause of
   the unified unrolled evaluator's speedup on the continued-fraction
   path. Use the timing, sorting and homogeneous controls in the
   evidence. Keep unresolved causes open. Track any related CPU
   closure-scan work under the existing threading row (line 75).
5. **Close verified work in the same local batch.** Run targeted checks,
   the neighbor audit and the full four-thread CUDA gate on the final
   tree. Record the measurements, negative controls, exclusions,
   remaining risks and actual ledger changes. Report what closed
   and what remains. Do not remove rows to meet a numerical target.

Apply the AGENTS.md routes for session handoff, scientific validation,
benchmarking, defects, CUDA and concurrency, neighbor audit and
finishing changes. Apply the element, public option, contract and
public API routes as touched. A mixed implementation batch owes the
full gate. Leave the canceled draft fast lane alone.

## 4. Recommended setup

Use this checkout, Julia 1.12.4, private first depots, four threads
and an available CUDA device. Allow several hours. Use high reasoning
effort for numerical work and independent verification. Follow the
targeted audit protocol for disjoint read-only checks. Keep a single
suite on the machine and monitor CPU load and GPU processes during
timings. The previous run reserved four free physical cores and
their siblings for backend validation. Check current placement first.

## 5. Reading

Start with the [ledger](todo.md), [lessons](experiences.md),
[study](history/audit_gaussian_2026_12_28.md), [reproduction guide](history/gaussian_2026_12_28_evidence/README.md),
[theory](theory/near_round_bassetti_erskine_switch.md) and
[original plan](history/gaussian_accuracy_speed_plan_2026_12_28.md).
Use the routing table for the applicable guides and the
[audit protocol](comprehensive_audit.md) for the targeted review.

## 6. Decisions and open questions

Accuracy and speed carry equal weight. Preserve the current default
and the existing inquiry interfaces. The proposed `field_evaluator`
uses `:standard` by default and `:quadrature` only where validated,
on `GaussianStrongBeamSpec`, `GaussianPoissonSolver` and
`GaussianPICPoissonSolver` (analytic part only). No separate registry
or help command. No unmeasured automatic selection or owner slowdown
budget. A default change or push requires separate authorization.

## 7. Risks

A smaller core error can hide a boundary discontinuity. Check both
sides and distinguish finite-difference noise from a physical defect.
Keep the 1,024-ulp and 2,048-ulp bounds on their declared coordinates
and domains. Preserve the BigFloat and dual normalization controls.
Measure mixed and homogeneous inputs. Verify run receipts and use
the shared allocation helper. A skipped check earns no credit.

## 8. Approval

On 2026-12-28 the owner asked for the unfinished work to start in a
new session now, with local TODO commits, CI verification in that
session and closure of substantiated items. This authorizes starting
the follow-up without another interview. The earlier push approval
was for the delivered batch alone.
