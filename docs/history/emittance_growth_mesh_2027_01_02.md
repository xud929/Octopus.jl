# Late emittance growth against mesh and particle count

Row 63 asked whether the slow emittance growth of long PIC runs depends
on the mesh. In December the part that more particles do not remove was
read as a [floor of about 1e-6 per turn](../theory/slice_longitudinal_interpolation.md)
at mesh 64, perhaps higher at 128. It does not depend on the mesh, and
the fit that gave it started before the beams had settled.

Slopes are vertical, relative to the initial emittance, in units of 1e-6
per turn. The setup is that of the
[CPU harness](../../validation/slice_interpolation_emittance_growth.jl),
without radiation. The [script](../../validation/emittance_growth_grid_scan.jl)
ran on an RTX 4500 Ada from a frozen checkout of `cfb8af4f`.

## Mesh convergence

Fits of a + b/N over turns 300 to 1500, with 300 thousand to 10 million
particles and two seeds.

| | Mesh 64 | Mesh 128 | Mesh 256 |
|---|---:|---:|---:|
| Electron, a | 1.11 ± 0.04 | 1.15 ± 0.04 | 1.14 ± 0.04 |
| Proton, a | 1.66 ± 0.01 | 1.67 ± 0.01 | 1.66 ± 0.01 |
| Electron noise, b at one million | 2.99 | 4.48 | 5.99 |

The constant part agrees within 0.6 combined errors. A finer mesh raises
the noise alone, so it needs more particles to stay as quiet.

Over turns 3000 to 6000, ten million particles and seed 1, the electron
grows at 0.95 at mesh 256 and 0.81 at mesh 64. The extra noise of the
finer mesh should add about 0.27. One seed resolves nothing smaller.

## Where a fit may start

The same constant part at mesh 64 in later windows of 6000 turns, from
one and ten million particles, one value per seed.

| Turns | 300–1500 | 1500–3000 | 3000–4500 | 4500–6000 |
|---|---:|---:|---:|---:|
| Electron | 0.84, 1.01 | 0.83, 0.78 | 0.59, 0.57 | 0.54, 0.57 |
| Proton | 1.62, 1.68 | -0.35, -0.38 | 0.09, 0.10 | 0.05, 0.01 |

A window that starts at turn 300 measures settling. In this setup start
a growth fit at about turn 3000, compare runs over equal windows and
raise the particle count with the mesh. No solver default changed.

## The rule fixed before the runs

It called the constant a mesh effect if it moved steadily with cell size
by more than three combined errors. It does not. It called the constant
independent of the mesh only if every mesh also agreed with the
soft-Gaussian control within three errors. That control gives 0.48 for
the electron and 0.82 for the proton, so the second condition fails. It
compares two beam models, and the three meshes agree with each other.

By the rule alone the row would stay open. The owner closed it on January
2, 2027. The scan that the ledger asked for is complete.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Late-slope grid and particle convergence | Closed | Scan grids 64, 128 and 256 against particle count. Quantify mesh dependence from turn 300. Add a mesh-free control only if inconclusive. | [63](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L63) |

## Checks and limits

- **The GPU repeats the CPU harness.** At mesh 64, cache off, one
  million particles and seed 1, all six emittances agree to 4e-14 over
  the first 200 turns. The slopes over turns 300 to 1500 are 4.166
  against 4.162 and 1.863 against 1.863. Rounding separates the runs
  after about turn 400.
- **Null run.** With the collision off every slope is below 1e-4.
- **Precision.** The scan used Float32 solvers on Float64 beams. Against
  the stored Float64 runs at mesh 64 the electron slope differs by at
  most 0.16 and the proton's by 0.01. No Float64 run was made at 256.
- **Two seeds.** The quoted errors pool the scatter over meshes. Chi
  squared reaches 35 on 2 for the electron, so the noise follows 1/N only
  approximately. Seeds 3 and 4 were planned and not run.
- **One working point.** One pair of tunes, 15 slices and CIC deposits.
- **Two errors found on the way.** The first version of the script
  subtracted the centroid from moments that are central already, as
  `validation/float32_solver_emittance_growth.jl` did since December 24.
  A reviewer found it before the scan. Both are corrected. The effect on
  a slope is below 1e-3, and the December runs were not repeated. The
  [opening assessment](todo_assessment_2027_01_01.md) also read the
  proton's settling as a mesh effect, which it corrects.

## Evidence

[slopes.tsv](emittance_growth_mesh_2027_01_02_evidence/slopes.tsv) has
the runs used here in every window. `fit_1500.txt` and `fit_6000.txt` are
the script's output, `turn_times.txt` the cost of each scan point and
`script.sha` the two script versions that ran. Only the repeat of the CPU
run used the first. The fit was tested on planted constants of 1.0, 1.5
and 2.0, recovered within 0.01.
