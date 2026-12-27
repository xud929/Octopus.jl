# Numerical validation and reproducibility

**Status: approved.**

First check [GitHub CI #552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
for `ec4b8251`. The owner left its result for this next batch. The
[plan and previous closures](history/numerical_validation_plan_2026_12_26.md)
and [open ledger](todo.md) define the work below.

## 1. State and verification

Expect clean `main` one local Markdown planning commit ahead of
`origin/main` at `ec4b8251`. Preserve any later work and the detached
paper checkout at `800d7465`.

```bash
git status -sb
git worktree list
git log --oneline -5
git diff --name-only origin/main..HEAD
git rev-parse HEAD origin/main ec4b8251^{tree}
git ls-remote origin refs/heads/main
git log -1 --format=%B ec4b8251
cat result/artifact_mpi_20261226/full1/full.receipt
sha256sum result/artifact_mpi_20261226/full1/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Use the run link or the GitHub connector for `xud929/Octopus.jl`, push
SHA `ec4b82510f0d3340f94504764144b675cb5e640c`, run ID `52051354534`.
If still running, monitor to completion while doing independent work.
Check every CPU shard and the accounting join against
[`ci.yml`](../.github/workflows/ci.yml). Record the conclusion, skipped
checks and any failures in the next batch's dated record. For a failure,
identify the job, first failing test and any unrun units. Reproduce it
on the pushed revision before attributing it to new changes.

## 2. Completed work

The [artifact and MPI audit](history/audit_artifact_mpi_2026_12_26.md)
covers all six tasks. The heartbeat and post-run rank/timing rows closed,
as did the MPI memory-save test, eight-reader harness, subprocess waits
and launch deadline, and the reader's product list. The suite checks
task keywords in both directions. Runtime schema coverage, memory sizing
and a live text mirror remain open.

The four-commit push through `ec4b8251` was verified over SSH. Its local
full gate passed with four threads and CUDA active. All 30 workers
finished, 1,057 units ran exactly once and accounting passed 94/94.
The closing message lists the exclusions. That receipt covers
`ec4b8251`. This handoff's Markdown-only commit remains local and owes
its gate before push. The next batch's integrated full gate can cover it.

## 3. Next task

Follow “Start or end a session of a multi-session plan” in `AGENTS.md`.
After the startup interview, record approval here before implementation.

1. **Restore validation on misaligned lines.** Reproduce RV4-9 with the
   two-bend girder in Float32 and Float64. When the misalignment wrapper
   is the only operation with a declared bound, apply that bound only
   to the coordinates it names. Retain the 256-bit reference and
   unchanged-coordinate checks wherever applicable. Inject an error
   on an unaffected coordinate and show that the check catches it.
   Cover a line with a separately declared member as a control.
2. **Check integration accuracy around a ring.** Reproduce the three
   silent losses and three false alarms reported at order 2. Compare
   tunes and survival at orders 2 and 4 against matched `:exact` rings,
   varying the step count. Include rectangular bends. Distinguish
   physical instability from numerical loss and report unavailable
   tunes explicitly. Establish the evidence for a ring-level analysis
   before fixing acceptance criteria or publishing an interface.
3. **Investigate diagnostic reproducibility.** Repeat the affected CPU
   mesh and CUDA spectral moment cases on unchanged source first. Check
   recorded inputs, seeds, precision, thread settings and coordinate
   endpoints. Isolate accumulation order and other causes separately.
   Keep the original thresholds and report every discrepancy, including
   any that remain unexplained.
4. **Repair the extracted-test runner.** Do this early enough to use
   the runner for the checks above. Reproduce the missing second
   `_sbs_scales` method, load each required definition once, and
   compare the extracted results with the suite file. Add a regression
   with two methods of one helper and repeated testset selection.

Apply “Diagnose or fix a defect”, “Perform scientific validation or a
numerical study” and “Audit, correctness review, or post-campaign
neighbour audit”. For analysis, concurrency or API changes also follow
“Add or modify a contract or analysis”, “Change CUDA-reachable or
concurrent code” and “Change public documentation or APIs”.

Show failing controls before fixes. Run targeted checks, including the
runner's layout and skip reporting, both rounding suites and applicable
backend comparisons. Finish with a targeted neighbour audit, indexed
evidence and updated ledger. Follow “Finish and commit any change”.
Test infrastructure and validation require the full gate on the final
tree before any approved push, with CUDA active on this machine.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

## 4. Recommended setup

Use Julia 1.12.4, four threads and the local RTX 4500 Ada. Allow several
hours including the gate. Use high reasoning effort for the coordinator
and independent numerical reviews. Keep fixes in the development
checkout. Divide read-only reviews by the three physics questions.
Run one suite at a time and leave the gate's source and depot untouched.

## 5. Reading list

- Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
  [ledger](todo.md) and [lessons](experiences.md) before editing.
- For RV4-9, read the [review](history/faces_offset_horner_2026_12_13.md#3-the-review)
  and [rounding policy](design/rounding_policy.md). Trace
  `_rounding_declared_of` and `_rounding_read` in `src/contracts/rounding_reader.jl`.
- For the ring comparison, start with the [U7 probe](history/simplification_batch_s2_2026_12_11_evidence/U7/probes/lattices2.jl)
  and its [results](history/simplification_batch_s2_2026_12_11_evidence/U7/out/lattices2.out).
- For diagnostics, use [stage 8 preservation](history/turn_values_stage8_2026_12_22.md#preservation),
  the [reproduction guide](history/turn_values_stage8_2026_12_22_evidence/README.md)
  and [original observable bounds](history/turn_values_stage0_2026_12_20_evidence/observables.tsv).
- For extraction, compare `test/run_extracted_testsets.jl` with
  `test/suite_structure.jl` and `test/suite/strong_beam_scales.jl`.

## 6. Decisions and open questions

At startup confirm scope, whether the ring work should include a public
analysis in this batch, and authorization for a fast-forward push after
the gate. The previous push authorization covered the previous batch.
Keep near-axis Gaussian kick accuracy, the PIC grid and particle-count
study, CUDA optimization and generator restart for later decisions.

## 7. Risks

CPU/CUDA agreement can conceal a shared rounding error. A ring that
loses particles may have no meaningful tune. A change between versions
can be smaller than the spread on one version. Preserve negative controls
and same-source repeats. If SSH cannot reach the owner's running agent,
check [the socket and configured key](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26).

## 8. Approval

On 2026-12-26 the owner approved all four tasks in section 3 and
local commits in the development checkout. Preserve the detached
paper worktree. Keep the diagnostic thresholds unchanged.

The owner chose B for the ring study. Include a public analysis and
its tests if the measurements support the interface. Establish the
evidence first.

The owner authorized a fast-forward push of the planning commit
and this batch to `origin/main` after CI #552 is resolved and the
final four-thread full gate passes with CUDA active.
