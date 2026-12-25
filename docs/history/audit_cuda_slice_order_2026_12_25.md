# CUDA slice ordering at matching precision, 2026-12-25

## Scope and change

The owner asked to extend slice ordering to collisions in which both beams
and the solver have the same type. The
[original measurements](float32_solver_on_float64_beams_2026_12_24.md)
showed the cost of reading each slice's scattered particle coordinates for
every encounter. This follow-up changes the layout of CUDA working data.
The same solver kernels advance the particles. CPU and MPI retain their
particle-index reductions. The final rule uses slice order for the CUDA
mesh solvers and Float32 soft Gaussian when each beam has at least one
million particles and 15 slices. The thresholds follow the smallest
measured case that benefited. The exact crossover was not measured.

The CUDA subagent inspected
`src/tasks/strongstrong/collision_copy.jl` in full. The targeted review covered the collision task and segment stream joins in
`interface.jl`, the public dispatch in `pic_cuda.jl`, `gaussian_pic_cuda.jl`
and `spectral_cuda.jl`, the slicing and lost-particle paths in `pic_cuda.jl`,
and the two spectral box builders. The key paths are
`_order_native_collision` (collision_copy.jl:50),
`_strong_strong_collide!` (interface.jl:5414),
`_collide_on_copies` (collision_copy.jl:176),
`_cuda_collision_scatter_kernel!` (collision_copy.jl:241) and
`_collision_input` (spectral_cuda.jl:727 and 915).
The CPU and MPI review traced dispatch only. The field equations, kernels outside gather and scatter,
multi-device runs and MPI performance were outside this change.

## Permutation and neighbours

If the slicer returns lists S₁, …, Sₘ, the working order π is their
concatenation followed by every lost particle. Slot k holds all six
coordinates of particle π(k). The original lists are disjoint and the
complement fills the remaining slots, so the inverse scatter writes each
particle once. The index within a slice stays the same. The whole-beam
reductions defining the longitudinal slices and spectral box still see
the input order. CUDA mesh deposits use floating-point atomics, so
repeated solves can differ at rounding level.

Applying the mixed-precision update directly at matching precision would
change pz accumulation and could erase small residuals in other coordinates.
Same-precision gather and scatter therefore move complete values. CUDA
finishes the scatter before the two subsequent line segments can read it
on independent streams. The same working copies are shared between
collisions with the same type and lengths on the same device. Only the
internal copies move, preserving particle identities, stored losses and
random stream assignments on the beams.

## Verification

The testset “Same-precision CUDA collisions preserve the original particle
indices” in `test/suite/strong_strong.jl` checks both precisions with a
lost particle and a manufactured result of 1e−28, then compares two
successive Float32 collisions with one million particles per beam against
the original Gaussian wavefront. It exercises both the task and bare
`collide!`. The exact comparison applies to this deterministic fixture.

The CUDA subagent ran the 27 initial assertions on the original
`0fa7b482` sources and again with the candidate change. On the old code nine failed (the full
pz input, the manufactured output and the cache), one errored on the
missing receipt field and 17 passed. The ordered version passed all 27.
The final testset adds checks for the host path and slice-count
threshold. The review also found that passing host beams and the CUDA backend to bare
`collide!` could enter the new branch repeatedly, as a host copy has no
prepared slices. The selector now requires two CUDA beams. The final
[focused check](audit_cuda_slice_order_2026_12_25_evidence/tests.txt)
passed all 30 assertions with `--check-bounds=yes`, four threads and
CUDA active. The full gate on the integrated tree is recorded separately
in the commit message.

## Measurement and reproduction

The [comparison driver](audit_cuda_slice_order_2026_12_25_evidence/compare.jl)
uses the EIC inputs from the original campaign, seed 123456789 with
Philox, 15 normal-quantile slices per beam, longitudinal kicks and the
default launch policy. PIC uses a 128 × 128 mesh. Two warm-up turns
precede five timed calls on the same evolving pair. Each call executes
one turn and synchronizes the device. Host allocation is the median
from `@timed`. The SHA-256 digests cover all six arrays of each beam in
coordinate order after the seventh turn. Julia 1.12.4, four threads and
the RTX 4500 Ada were used for both runs.

The [baseline](audit_cuda_slice_order_2026_12_25_evidence/before.txt)
and [ordered candidate](audit_cuda_slice_order_2026_12_25_evidence/after.txt)
include the source digests. The measurements used isolated exports to
exclude concurrent changes. The [patch](audit_cuda_slice_order_2026_12_25_evidence/ordered.patch)
recreates the candidate ahead of the final dispatch guards. Applying it
to a fresh export reproduced the ordered sources exactly. The ordered
process waited after the first warm-up pair for exclusive GPU use.
Run the following commands from the repository root with the CUDA
runtime selected in `LocalPreferences.toml`.

```bash
evidence="$PWD/docs/history/audit_cuda_slice_order_2026_12_25_evidence"
work=$(mktemp -d)
git archive 0fa7b482 src ext Project.toml Manifest.toml | tar -x -C "$work"
cp LocalPreferences.toml "$work/"
(
    cd "$work"
    julia --project=. --threads=4 --compiled-modules=existing "$evidence/compare.jl"
    git apply "$evidence/ordered.patch"
    julia --project=. --threads=4 --compiled-modules=existing "$evidence/compare.jl"
)
```

| Solver | Type | Particles per beam | Direct ms | Ordered ms | Speedup | Extra host bytes |
|---|---|---:|---:|---:|---:|---:|
| Soft Gaussian | Float32 | 1 M | 30.00 | 15.26 | 1.97 | +119,008 |
| Soft Gaussian | Float32 | 10 M | 478.73 | 183.36 | 2.61 | +119,504 |
| Soft Gaussian | Float64 | 1 M | 129.97 | 137.14 | 0.95 | +119,728 |
| Soft Gaussian | Float64 | 10 M | 1270.00 | 1242.33 | 1.02 | +120,096 |
| PIC | Float32 | 1 M | 120.98 | 116.56 | 1.04 | +120,016 |
| PIC | Float32 | 10 M | 729.89 | 412.24 | 1.77 | +120,624 |
| PIC | Float64 | 1 M | 229.81 | 200.57 | 1.15 | +120,688 |
| PIC | Float64 | 10 M | 970.72 | 710.65 | 1.37 | +121,072 |

The Float64 soft Gaussian took 5.5% longer at one million. Its ranges
overlap at ten million. The final selector keeps that solver
on the direct path. The 100,000-particle controls used the direct path in both runs. Their PIC
times varied from 101.16 to 109.75 ms (Float32) and 135.12 to 157.15 ms
(Float64), so treat small gains at one million cautiously. For the
larger beams the task keeps another 36 bytes per particle for Float32
or 60 for Float64 on the GPU, including the two index arrays. This
amounts to 720 MB or 1.2 GB across the pair at ten million per beam,
in addition to temporary slicing storage.

The Gaussian digests match for all six cases. All PIC digests differ,
including both unchanged controls. The independent one-turn check below
compares the reordering with the effect of repeating the direct run.

## Reproduction of the targeted test

To run the focused test with the checkout's current source, use

```bash
julia --project=. --threads=4 test/run_extracted_testsets.jl "Same-precision CUDA collisions preserve the original particle indices"
```

The standalone checks used the same testset and its two helpers
`_f32_solver_beams` and `_f32_solver_coords`, with the module included from
the export being checked. To reconstruct the initial assertion set, omit
the three checks of `_order_native_collision`, including their fixtures.

## One-turn agreement

The [independent comparison](audit_cuda_slice_order_2026_12_25_evidence/check.jl)
builds three identical pairs at one million particles per beam and 15
slices. It collides two in the original order by calling the existing CUDA
solver entry points directly, and one through the ordered route. For the
Float64 Gaussian that route is forced only in the comparison. The
coordinate error is the largest relative L2 norm over the six arrays of
both beams, each normalized to the corresponding direct result.
Luminosity error is relative to the same direct run. These are
measurements of one collision, with a repeat control for the atomic
deposits. They provide no long-term error bound.

Run the numerical comparison from the final checkout with

```bash
julia --project=. --threads=4 --compiled-modules=existing "$evidence/check.jl"
```

The [numerical rows](audit_cuda_slice_order_2026_12_25_evidence/check.txt)
come from the candidate with the host and Float64 Gaussian guards in
place. The final lower limit on the number of slices changed from eight
to 15. All rows below have 15 slices and retain the same dispatch.
The spectral solver warned on both axes in each precision that a
64-point mesh gives a slow transform of logical length 130 and suggested
63 points. That mesh was used for a numerical comparison only.

| Solver | Type | Coordinate error | Repeat | Luminosity error | Repeat |
|---|---|---:|---:|---:|---:|
| GaussianPoissonSolver | Float32 | 0 | 0 | 0 | 0 |
| PICPoissonSolver | Float32 | 2.12143e-05 | 2.24325e-05 | 5.96046e-07 | 7.15256e-07 |
| GaussianPICPoissonSolver | Float32 | 7.07533e-07 | 6.64961e-07 | 5.96046e-08 | 0 |
| SpectralPoissonSolver | Float32 | 1.43548e-07 | 1.35638e-07 | 0 | 0 |
| GaussianPoissonSolver | Float64 | 0 | 0 | 0 | 0 |
| PICPoissonSolver | Float64 | 3.82054e-14 | 3.8471e-14 | 2.22045e-16 | 4.44089e-16 |
| GaussianPICPoissonSolver | Float64 | 1.2304e-15 | 1.19438e-15 | 0 | 0 |
| SpectralPoissonSolver | Float64 | 2.8461e-16 | 2.86601e-16 | 2.22045e-16 | 0 |

The largest Float32 coordinate difference was 2.12e−5 for PIC, compared
with 2.24e−5 between direct runs. The largest Float64 difference was
3.82e−14 for PIC, compared with 3.85e−14. The soft-Gaussian calculations
agreed exactly in both precisions. The Gaussian-PIC and spectral routes
were checked for numerical agreement only. Their speed and the crossover
on other GPUs remain unmeasured.
