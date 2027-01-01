# Returned beams in the API migration driver

The attached route accepted an empty tuple even when it expected
two beams. A short return or extra beams could also pass if every
object in the common prefix was the right one. OCT-MIGRATION-ARITY
adds a count check before the identity check. This corrects the
validation driver. The real task calls returned the expected objects.

## Scope and traceability

Octopus can track a live beam supplied to `execute!` or resolve the
beam attached to the source lattice. A strong-strong collision has
two ordered slots. The [public execution table](../public_api.md)
and [stage 5 record](api_migration_stages5_6_2026_12_03.md) describe
the routes. The [original lead](audit_deploy_migration_2026_12_30.md#neighbour-audit)
used Python to model the Julia comparison. This review tested the
Julia wrapper itself, the runtime return sites and their callers.
It covers the return contract and its evidence. No accelerator
equation, tracking method, acceptance tolerance or production
execution path changed.

Two independent read-only reviews ran in separate clean clones of
`4b713778`. Their reported intervals overlap by four seconds, Unix
1798770377–1798770381. The coordinator traced the following paths
and repeated both reports' commands before and after the change.
Line numbers below refer to the repaired tree except where marked.

| Boundary | Direct checks and disposition |
|---|---|
| [U5](audit_todo_migration_arity_2026_12_31_unit_reports/U5_report.md) and the consumer | U5-1 confirmed, minor. In `validation/api_migration_preservation.jl:310–333`, `preservation_execute!` counts lattices before the call. At intake line 319, `zip` stopped at the shorter input and `all` accepted zero pairs. Lines 319–321 now check count, then identity. `observed_run` retains receipts and discards the return. |
| Single beam | [U6](audit_todo_migration_arity_2026_12_31_unit_reports/U6_report.md) and the coordinator checked `src/tasks/Tasks.jl:1249–1312,1447–1486,1530–1552`. U6-1 confirmed, minor. The docstring said only `Returns rep.` The attached and explicit beam calls both return the tracked beam. Only the bare representation call returns the representation. The docstring now distinguishes them. |
| Ordered pair | The coordinator followed `src/tasks/strongstrong/interface.jl:4095–4194,5004`. The common resolver passes slots 1 and 2 in order and the executor returns the pair. U6 traced the intervening dispatch. Two successive attached calls ended at turns 1 and 2 and returned the same ordered objects. An explicit two-turn call produced identical coordinates. |
| Records | The coordinator checked the driver header, arguments, constructors and execution loops at `validation/api_migration_preservation.jl:1–154,248–309,339–424,486–548,744–804`. The `route` field identifies attached records. The comparator ignores it, so the [live check](todo_migration_arity_2026_12_31_evidence/live.py) verifies its presence or absence separately and checks the recorded settings and hashes. |

## Return controls

The [verifier](todo_migration_arity_2026_12_31_evidence/verify.jl)
runs the actual test at `test/suite/task_selection.jl:598–640`.
The suite parser selects the driver's wrapper without running its
top-level command. Stub tasks and lattices allow arbitrary returns.
For one beam both the scalar and singleton tuple still work. For
two, both the count and the order must agree. The check uses `===`
on each object, with no numerical tolerance.

The [control transcript](todo_migration_arity_2026_12_31_evidence/controls.txt)
preserves the failing assertions and the two independent replays.

| Wrapper | Passed | Failed | Observation |
|---|---:|---:|---|
| Intake | 6 | 9 | Six wrong counts passed silently. Three more also had the wrong first object and reported the identity error. |
| Count first, but with value equality substituted in a scratch copy | 13 | 2 | Equal-valued copies were accepted in the single slot and the second slot of the pair. |
| Repaired | 15 | 0 | All wrong counts named both counts. Reordering or replacing a beam at the right length still failed identity. |

U5's different set of 16 inputs yielded 11 acceptances before and
three afterwards. All eight false acceptances were wrong counts.
The 16 explicit forwards, missing and mismatched lattice refusals,
invalid and inactive route refusals and initial digest checks
retained their results. U6's real CPU probe printed the same results
on both trees, including `r === a` true and `r === a.rep` false.

Run from the project root with Julia 1.12.4 and a private first
depot. To repeat the negative controls, export the tested files to
a fresh directory. Leave the suite and verifier fixed and replace
only the wrapper's file in each disposable copy.

```sh
e=docs/history/todo_migration_arity_2026_12_31_evidence
driver=validation/api_migration_preservation.jl
export JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES=""
julia --startup-file=no --project=. "$e/verify.jl"
for variant in original equality; do
    trial=$(mktemp -d)
    git archive HEAD test/suite_structure.jl test/suite/task_selection.jl "$driver" "$e/verify.jl" |
        tar -x -C "$trial"
    if test "$variant" = original; then
        git show "4b713778:$driver" > "$trial/$driver"
    else
        sed 's/all(t===b for/all(t==b for/' "$driver" > "$trial/$driver"
    fi
    (cd "$trial" && julia --startup-file=no --project=. "$e/verify.jl") # expect exit 1
done
```

## Live reproduction

Start from the project root at this audit's revision. Use a fresh
work directory and one process at a time. The original CPU run
preceded both the driver repair and the return docstring correction.
For replay, the old driver below uses the same Julia implementation
with the corrected docstring. The files under `work` include the
coordinate bytes, compiled projections and HDF5 products.

```bash
work=$(mktemp -d)
e=docs/history/todo_migration_arity_2026_12_31_evidence
driver=validation/api_migration_preservation.jl
git show "4b713778:$driver" > "$work/intake.jl"
export JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:"
for backend in cpu cuda; do
    stages=(after)
    workers=()
    if test "$backend" = cpu; then
        stages=(before after)
        workers=(threads=4)
        export CUDA_VISIBLE_DEVICES=""
    else
        unset CUDA_VISIBLE_DEVICES
    fi
    for stage in "${stages[@]}"; do
        script=$driver
        routes=(attached explicit)
        if test "$stage" = before; then
            script=$work/intake.jl
            routes=(attached)
        fi
        for route in "${routes[@]}"; do
            for fixture in ws_derived GaussianPoissonSolver; do
                julia --startup-file=no --project=. --threads=4 "$script" backend="$backend" \
                    "${workers[@]}" mode=numerics precision=64 n=257 turns=3 repeats=2 \
                    case="$fixture" route="$route" out="$work/$stage-$route-$backend-$fixture"
            done
        done
    done
done
python3 -B "$e/live.py" "$work"
```

For each record, `validation/turn_value_preservation.py:179–287`
checks the execution receipts, ordered beam slots, binary files,
control windows, recorded inputs and resolved phases. The command
line of `validation/api_migration_compare.py:724–867,1024–1078`
compares records within each backend without relaxed configuration
checks, declarations or device allowances. Its exact verdict
covers the initial and final coordinate bytes, physical state,
losses, compiled projections, saved observations and nonvolatile
execution receipts. Elapsed times are excluded.

## Neighbour audit

- Flipping only `route = "attached"` to `"explicit"` in a copy of
  the repaired bare CPU weak-strong record still gave `exact` in the
  comparator, as designed. The live check separately refused that
  file. This distinction matters when comparing identical physics
  reached by two different calls.
- The other uses of `zip` in the driver operate on coordinate
  snapshots. At lines 419 and 522, both control paths first check
  the complete initial digest list and then map over the same
  beam tuples. The performance check at line 585 compares two
  snapshots of its one input tuple. The ramp comparison at
  `validation/api_migration_ramp_preservation.jl:84–114` compares
  snapshots of one beam. Neither it nor the explicit caller at
  `validation/api_migration_acceleration_baseline.jl:48–54`
  consumes an attached return. These were source checks. No new
  claim about arbitrary coordinate array counts follows.
- A search of `src/`, `test/` and `validation/` found no registered
  contract calling `preservation_execute!`. The contract comment at
  `src/contracts/Contracts.jl:2610` points to a performance fixture.
  The CUDA script gate uses the default explicit route. The new
  suite test supplies malformed attached returns on a CPU as well.
- The [historical verifier](deploy_migration_2026_12_30_evidence/verify.py)
  printed `68.6 verified` using its recorded sources at `a6190c5d`.
  The earlier repeat change replaced its comparator. This round
  changes two more recorded source hashes, for the driver and
  `src/tasks/Tasks.jl`. The [separate replay](audit_todo_migration_repeats_2026_12_31.md#neighbour-audit)
  of the four historical arms and all 43 refusals still matched.
  Four stage-7 predictions loaded and the TOML companion's self-test
  passed. Existing evidence and declarations remain unchanged.

## Measurements

On acnlinj4 the [ten executions](todo_migration_arity_2026_12_31_evidence/live.txt)
recorded Julia 1.12.4 in package mode, four threads, one rank, BLAS
64 and FFTW 1. Each ran Float64 for three turns with Philox seed
123456789, 257 particles on the first beam and 385 on the second
where present. The bare and artifact records each included one split
and one whole control. The first beam lost 21 particles at the scraper
and retained 236. The second retained all 385. The [manifest](todo_migration_arity_2026_12_31_evidence/SHA256SUMS)
verified 120 files totalling 5,478,504 bytes under the private
`result/evidence_store/audit_todo_migration_arity_2026_12_31` directory.
Paths, times and HDF5 metadata can vary on regeneration. Use the
live check on the original output directories for a fresh run.

| Comparison | Weak-strong `ws_derived` | Two-beam `GaussianPoissonSolver` |
|---|---|---|
| CPU attached before and after | 2 exact | 2 exact |
| CPU attached and explicit after | 2 exact | 2 exact |
| CUDA attached and explicit after | 2 exact | 2 exact |

Each cell counts the bare and artifact comparisons. Every split and
whole repeat reproduced its own final coordinate hashes. On CPU the
counterfactual changed four workers to three. The number of receipts
at four workers that disappeared was three per weak-strong record and
18 per two-beam record. On the NVIDIA RTX 4500 Ada Generation, driver
580.119.02, the corresponding launch counts were six and 51. All
recorded 128 threads. These are same-backend comparisons. CPU and
CUDA have different final coordinate hashes.

## Targeted testsets and limits

The [extracted summaries](todo_migration_arity_2026_12_31_evidence/testsets.txt)
give every title and assertion count. Use
`julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl`
with the listed titles as separate arguments. With CUDA hidden,
eight task-selection blocks and five core blocks passed 213
assertions. One device-view check at `test/suite/task_selection.jl:382`
was skipped. With CUDA available, the coverage block passed three
assertions and the missing-slot and shared-storage block passed
all 27, including the device views. The [layout replay](todo_shard_header_2026_12_31_evidence/layout.jl)
with `lane=fast parallel=off` passed eight assertions and announced
its single synthetic skip, `shard control`.

The CPU extraction warned about a duplicate claim on stream 1
and an inactive lumped radiation map. Neither warning was a
migration run result. Both extractions reported unavailable
`ForwardDiff` and `MPICH_jll` imports. The architecture check verified
the index and unchanged generated snapshot. The document checker
initially missed the new untracked report. Staging the report
alongside its links resolved both references.

This review did not run MPI, the full solver and precision matrix,
a performance benchmark, or a complete suite lane. The count check
runs on the host after tracking in numerical mode only. The full
four-thread CUDA gate on the assembled batch and subsequent CI
remain with the attended delivery coordinator.

## Ledger archive

| Item | State | Evidence | Source |
|---|---|---|---|
| Attached migration return count | Closed | Both arities reject missing and extra objects before checking identity. Correct scalar and tuple results survive. The two live routes agree on CPU and CUDA. | [U11-1](audit_deploy_migration_2026_12_30.md#neighbour-audit) <!-- task: OCT-MIGRATION-ARITY --> |
