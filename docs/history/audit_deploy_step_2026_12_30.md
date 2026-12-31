# Rectangular bend step warning

At 61 steps the probe leaves the 0.1 m transverse limit on pass 30.
At 62 it leaves on pass 31. The current warning and its recommendation
are correct for the historical rectangular bend. The first step count
that silenced the old 1 m warning was **14**. The live docstring now
corrects the earlier comparison. No tracking, threshold or warning
behavior changed.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Rectangular bend step warning | Closed | Swept 1 through 65 for the 2 m, 1.5 rad order-2 rectangular bend. Independently tracked the probe and the exact twin. All 61 warnings named 62. Counts 62–65 were silent. | [57.5](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L57) |

## Scope and coverage

Octopus compiles magnet descriptions into maps of six particle
coordinates. This audit covers the static host warning for a single
bend repeated alone and its reported remedy. It measures the actual
map exits and the compile log separately. The [theory note](../theory/lattice_hamiltonian_and_conventions.md)
section 5.4 explains why a small per-pass residual can accumulate
in the horizontal plane of a rectangular dipole. The warning checks
a finite number of passes. It provides no ring stability guarantee.

Two reviewers read disjoint regions in separate clones of
`0b058ae3a77ad6b3b620b82a01343c510ba45b1f`. Their recorded
intervals overlapped by 32 seconds, Unix 1798679401–1798679433.
[U9](audit_deploy_step_2026_12_30_unit_reports/U9_report.md)
read `src/elements/lattice_magnets.jl:3022–3320` line by line.
[U10](audit_deploy_step_2026_12_30_unit_reports/U10_report.md)
read lines 2000–2055, 3410–3530 and 3810–3924. Both used Python
and read source. The coordinator checked the connections, reproduced
the leads and ran Julia. U9's synthetic pass pairs are a truth table,
with no claim that every pair is physically reachable.

## Subnormal chord conversion

**U10-1, Minor, open as OCT-RBEND-CHORD.** The constructor multiplies
a numeric chord by half the angle before dividing by its sine
(`src/elements/lattice_magnets.jl:3915` at intake,
`src/knobs/Knobs.jl:172–182`). For a 0.625 m chord and an angle
of twice the smallest positive Float64, the product rounds up to
the half-angle itself. Julia returned 1.0 m. Angles 0 and 1e-300
both gave 0.625 m. The limiting factor is one since sin(t)/t tends
to one. See `chord_limit` in the [trace](deploy_step_2026_12_30_evidence/trace.toml).
This independent geometry issue lies outside the warning task.
Check both signs and knob expressions before changing the fold.

## Traceability and calculation

The [fourth session](simplification_batch_s4_2026_12_13.md)
points back to [F5](simplification_batch_s3_2026_12_12.md).
Its [cost probe](simplification_batch_s3_2026_12_12_evidence/F5/probes/cost5.jl)
lines 35–36 gives the actual case, a sector bend with half-angle
faces at two steps. The coordinator traced the following boundaries
in `src/elements/lattice_magnets.jl` selectively. Lines refer to
the corrected tree.

| Boundary | Independent check |
|---|---|
| `_rbend_params` at 3893–3924 and `_lattice_magnet` at 3384–3527 | For a circular arc of length L and angle θ the radius is L/θ. The chord subtends two right triangles and has length 2(L/θ)sin(θ/2). At L = 2 m and θ = 1.5 rad this gives 1.8177033600622243 m. Check the compiled arc, both 0.75 rad faces, h = 0.75 per m, fringe bits 12, order and count. Compare all exits and warnings from the chord, arc and explicit faces at 2 and 60–64. |
| `_dk_body_design` at 2201–2212, `_dk_route` at 2528–2569 and `track_particle` at 2017–2050 and 2573–2615 | The step is L/nst. The order-2 body uses two half drifts around the dipole kick. At one step the plain split runs. The higher counts use the stored drift-kick design with K0 = h and b0 = 0. The separately compiled pure exact bend has b0 = h, no kick and one whole-arc body step. The probe checks every twin, storing just one identical trace per group. |
| `_dk_survival_lost`, `_dk_survival_pass`, `_dk_survival_c3o`, `_dk_survival_verdict` and rebuild at 3213–3321 | Start at (0.0001, 0, 0.0001, 0, 0, 0). Repeatedly call each compiled map through loss or 100 exits. For each finite six-vector store max(abs(x), abs(y)) in metres. Encode a nonfinite coordinate by positive infinity. The first entry greater than 0.1 gives the loss pass, or zero if all 100 survive. The drift-kick pass k must be in 1–30 and the exact twin must survive or first fail at or after 2k. Every twin in this sweep survived. For a warning, test successively larger counts up to 64 to find the first silent one. |
| `_warn_dk_large_step` and `_dk_step_warning` at 3178–3208, turn caller at 4499 | Capture the actual compile, using a fresh test logger per row. Compare warning count, structured fields, pass, remedy and text with the independently evaluated result. A shared logger saw counts 61 and 60 for arc 61, equivalent sector-with-faces 61, arc 60. A fresh logger saw 61 again. |

The [Julia probe](deploy_step_2026_12_30_evidence/probe.jl) and
[Python verifier](deploy_step_2026_12_30_evidence/verify.py)
use the production maps. The independent calculation tests the
warning, without rederiving the six-dimensional map. Comparisons
use zero tolerance for the discrete rule and the repeated identical
inputs. The direct predicate check covered 34 vectors including both
signs of x and y one Float64 below, at and one above the limit.
Equality survived. Each NaN or infinity in any coordinate lost.
U9's Python transcription reproduced 34 cases, zero differences
and four differences each for strict survival and the old limit.

## Measured results and neighbouring cases

The [trace](deploy_step_2026_12_30_evidence/trace.toml) contains
120 paired compiles, 94 warnings and 26 silent drift-kick compiles.
All 120 exact compiles were silent. The largest exact excursion in
the main sweep was 0.00010000589827136018 m. The observed step
length equals 0.1 m at 20 steps. Counts 19, 20 and 21 lost the
probe on passes 10, 10 and 11. All warned.

| Steps | L/nst (m) | Transverse maximum of x and y at pass 30 (m) | First loss | Warning |
|---:|---:|---:|---:|---|
| 60 | 0.03333333 | 0.1058859952 | 30 | 62 |
| 61 | 0.03278689 | 0.1027351645 | 30 | 62 |
| 62 | 0.03225806 | 0.0997185247 | 31 | silent |
| 63 | 0.03174603 | 0.0968288147 | 31 | silent |
| 64 | 0.03125000 | 0.0940592393 | 32 | silent |

At 62, the pass-31 excursion was 0.1058848358 m. Count 65 first
lost on pass 32. An initial verifier draft compared the old-limit
diagnostic on the arc with a missing field on the other spellings.
The final probe also ran it for both spellings and the full rows
matched. None of the six comparisons per spelling differed.

| Change from main case | Counts measured | Warnings | First silent count observed |
|---|---|---:|---:|
| No face angles | 1–5 | 3 | 4 |
| Order 4 | 1–13, 61–64 | 11 | 12 |
| Arc length 1.9 m | 59–65 | 2 | 61 |
| Angle 1.53 rad | 59–65 | 5 | 64 |
| Angle 1.55 rad | 59–65 | 6 | 65 |

At 1.53 rad the search included 64. At 1.55 rad, 64 still
crossed on pass 30, so the warning correctly offered only the exact
model. The search stops at 64 even though the probe at 65 survives
through pass 30. No extrapolation to unmeasured counts is assumed.

## Historical correction

**Minor, corrected.** The [F5 report](simplification_batch_s3_2026_12_12_evidence/F5/report.md)
line 154 and [timing annotation](simplification_batch_s3_2026_12_12_evidence/F5/out/cost5.out)
line 4 give 3 for the old remedy. The timing driver muted the log.
The live docstring repeated that number at line 3083. The
[historical replay](deploy_step_2026_12_30_evidence/historical.jl)
loaded the source at `df4f7f0a08ddddf987ff9436523f8d05f5d26e04`
with identical project and manifest files. Its [16 measurements](deploy_step_2026_12_30_evidence/historical.toml)
show the first 13 counts warning and naming 14. The probe became
nonfinite on pass 3 at two steps and pass 6 at three. At 13 and
14 steps it first failed on passes 30 and 33. The first two
comparisons also matched today's exit sequences under a 1 m limit.
The docstring check failed on the incoming text with
`docstring disagrees with first silent nst 14 at 1 m`.
The old timing record remains intact. No cost was remeasured.

## Reproduction and verification

Run at the audit commit on acnlinj4, Julia 1.12.4, four CPU threads,
Float64, Python 3.13. The current probe uses package mode. The old
one includes the archived module. No MPI or GPU workload is needed.

```bash
set -euo pipefail
e=docs/history/deploy_step_2026_12_30_evidence
tmp=$(mktemp -d)
mkdir "$tmp/base" "$tmp/depot"
git archive df4f7f0a08ddddf987ff9436523f8d05f5d26e04 -- src ext Project.toml Manifest.toml |
  tar -x -C "$tmp/base"
export CUDA_VISIBLE_DEVICES=''
export JULIA_DEPOT_PATH="$tmp/depot:$HOME/.julia:"
julia --startup-file=no --project=. --threads=4 "$e/historical.jl" "$tmp/base" > "$tmp/old.toml"
cmp "$tmp/old.toml" "$e/historical.toml"
julia --startup-file=no --project=. --threads=4 "$e/probe.jl" > "$tmp/trace.toml"
python3 -B "$e/verify.py" "$tmp/trace.toml"
python3 -B "$e/verify.py"
python3 -B "$e/contraries.py"
```

Two fresh processes agreed on all 232183 bytes of the final current
trace, SHA-256 `f86f9340ca260ab0955a8b7a991432cdb22035af37f8fd6c80c76445509bc485`.
The offline verifier checks the recorded inputs, driver and source
hashes, exits, logs and first silent counts. It does not execute Julia.
All [19 mutations](deploy_step_2026_12_30_evidence/controls.txt) in
[contraries.py](deploy_step_2026_12_30_evidence/contraries.py) failed
for their named reasons. A separate process with the first recorded
62 changed to 63 in the remedy field exited 1 with empty stdout
and named `arc 1 log.nst_needed`. The valid command printed only
`57.5 verified`.

The permanent regression in `test/suite/elements_tracking.jl:6590–6623`
checks the full search domain and the next two passes. With the
test dependencies on the load path, the negative control runs in
its own fresh process. Omit the prelude for the ordinary test.

```bash
OCTOPUS_EXTRACT_PRELUDE="$e/old_rule.jl" julia --startup-file=no --project=. --threads=4 \
  test/run_extracted_testsets.jl 'Rectangular bend warning finds the first silent step count at order 2'
```

The [old rule](deploy_step_2026_12_30_evidence/old_rule.jl)
produced 67 passes and 14 failures with no errors. Warning coverage
differed and each of the 13 warnings gave the wrong recommendation
for today's rule. At two steps the measured (loss pass, twin pass,
recommendation) was (3, 0, 14) against (1, 0, 62). The original
test dependency lookup missed ForwardDiff. A private stacked
environment exposed already installed ForwardDiff 1.5.1 and
MPICH_jll 5.0.1+0 to the extraction runner.

The [negative summary](deploy_step_2026_12_30_evidence/negative.txt)
and [extracted summaries](deploy_step_2026_12_30_evidence/extracted.txt)
give the individual checks. To repeat all 12 blocks use the same
extraction command without the prelude and pass the titles before
each vertical bar as separate arguments. The CPU run passed 579
assertions, including 129 in the new test. It ran all four existing
warning blocks, both pole-face and fringe controls, the RBEND block,
the live magnetic warning window, architecture, registry snapshot
and detached-docstring checks. The pole-face device comparison
skipped because CUDA was hidden. Expected large-step and inactive
radiation warnings were visible. Ledger coverage and documentation
checks initially missed the untracked report and passed after staging.

The new files are the scoped record, reviews and evidence. Changes
outside them are the docstring, regression, index, lesson, ledger
and handoff. The supervised 57.8 repeat, backend scripts, full
four-thread CUDA gate on the combined tree, attended push and CI
remain with the original coordinator. No performance, MPI, GPU,
whole-ring survival or other suite coverage is claimed here.
