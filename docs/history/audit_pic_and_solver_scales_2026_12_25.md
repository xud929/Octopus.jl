# PIC mesh and solver scale repairs, 2026-12-25

The [Float32 review](float32_solver_on_float64_beams_2026_12_24_evidence/review.md)
identified two PIC refusals on healthy beams and a conversion that silently
changed a supplied scale. All three reproduced on `0fa7b482`.
The [reproduction guide](audit_pic_and_solver_scales_2026_12_25_evidence/README.md)
links the inputs, scripts and measurements. This targeted neighbour audit
covers the three repairs in isolation on that base, with Julia 1.12.4.
The batch commit records the gate on the combined tree.

## Empty MPI shards

The CPU PIC solver builds a shared grid for `interaction_grid=:source_slice`
by reducing extrema over all field slices. In
`src/tasks/strongstrong/pic_cpu.jl`, the resident form of
`_pic_union_bounds` (line 870) treated untouched extrema on an empty rank
as non-finite coordinates. The minimum of an empty shard contributes
`+Inf` and the maximum contributes `-Inf`. Those are the identities for
the two reductions. The check now tests a local box only when at least
one slice has members. Every rank still votes on invalid data before
using the exchanged bounds. Both the resident and direct forms reject
non-finite longitudinal and transverse extrema for populated slices,
including overflow of a drift from finite coordinates.

The existing `MPI-SSPOISON` fixture in `test/mpi_seam_check.jl` kills
slots 129 through 256 of the first beam. That empties a whole rank at
two, three and four ranks. The added `MPI-SOURCEEMPTY` check collides
the half-dead beam against 192 live particles on a 16 × 16 grid.
Before the change, both ranks of a two-rank run threw
`source-slice union bounds (on another rank)`. On MPICH with balanced
shards the resulting Float64 overlaps agree across ranks.

| Ranks | Overlap |
| --- | ---: |
| 1 | 1.5366400544738354e12 |
| 2 | 1.5366400544738352e12 |
| 3 | 1.5366400544738354e12 |
| 4 | 1.5366400544738352e12 |

The worst relative difference was 1.59e−16. The parent in
`test/suite/mpi.jl` uses the existing PIC luminosity allowance of
1e−12 relative with zero absolute tolerance. The all-dead refusal still
ran on every launch. The neighbouring `_pic_union_bounds_tail` and
`_pic_interaction!` already check local population before judging a box.
The CUDA PIC backend still rejects `:source_slice`.

With [two particles split across three ranks](audit_pic_and_solver_scales_2026_12_25_evidence/empty_shards.jl)
the local counts were 0, 1 and 1. On the old tree the Float32 copy
reported a range error at turn zero, caused by the same empty-shard
refusal. After the repair all final coordinates of both beams
matched the undivided two-turn calculation exactly for each solver
precision on Float64 beams. The script allows 1e−4 of each coordinate's
largest motion plus 1e−6 of its initial peak in Float32, and 1e−11 of
the larger of these scales plus 1e−18 in Float64. Each rank deliberately
runs its own one-process reference and emits the matching MPI warning.

## The lattice Green table

Both CUDA builders in `src/tasks/strongstrong/pic_cuda.jl` call
`_pic_green_lattice!` in `pic_cpu.jl` (line 3237), as do the CPU
builders. The old fixed tolerance of 1e−6 cells rejected the default
cached 32 × 32 test with Float32 beams at offsets (−3.0000007, 3.999998)
and with Float64 beams on Float32 copies at (2.9999998, −3.999998).
It also rejected both uncached cases. The integer index is unchanged.
The [rounding estimate](../theory/pic_free_space_kernels.md) in section 3.5
now uses each axis's origin and offset scale in cells.

The [scan](audit_pic_and_solver_scales_2026_12_25_evidence/scan.txt) covered
128,000 axis offsets per precision with and without grid quantization and
cache expansion. Of 16,000 Float32 offsets at size 32, the old threshold
rejected 1,017 correctly aligned cases. The largest error at that size was
2.8611e−6 cells. Across sizes 16 through 2048 the worst residual was below
1.95 times the arithmetic epsilon times the scale. The new allowance of
four times that product, capped at the square root of epsilon with the
original 1e−6 floor, passed every case. The largest Float32 residual
used 70.71% of its allowance. The displaced-grid controls still reject
0.03125 and 0.4 cells after translations of up to 65,536 cells, and 1e−5
cells near a unit offset. The separate `:standard` tie rule is unchanged.

All eight previously successful CPU fingerprints matched in luminosity and
SHA-256 over every coordinate. These were all six `:integrated` controls
and both Float64 `:lattice` controls, covering cache on and off. The four
previously refused Float32 runs now deliver finite, nonzero kicks.

Eight `StrongStrongPICBackendConsistencyContract` checks on the RTX 4500
Ada passed with `green_type=:lattice`, 4,000 particles per beam, three
slices, two turns, 32 × 32, sequential and wavefront scheduling, cache
on and off. The [receipts](audit_pic_and_solver_scales_2026_12_25_evidence/lattice_backend.txt)
confirm each type and schedule. The bounds on the coordinate comparison
are absolute plus relative times the larger magnitude at that particle.

| Type | Absolute | Relative | Luminosity relative | Worst global relative error | Worst luminosity relative error |
| --- | ---: | ---: | ---: | ---: | ---: |
| Float32 | 2e−8 | 2e−4 | 2e−6 | 1.95e−7 | 1.48e−7 |
| Float64 | 1e−10 | 1e−10 | 1e−10 | 3.50e−16 | 2.76e−16 |

The Float32 absolute floor is 2e−4 of a 1e−4 m transverse scale.
The grid sweep measures alignment only. It gives no new accuracy claim
for the lattice kernel beyond its documented experimental range.

## Typed solver scales

The untyped solver checks representability on conversion to the beam
type. The typed constructor had already lost this information before
its first collision. Direct construction with `1e40` stored `Inf32`
and `-1e-50` stored negative zero. In
`src/tasks/strongstrong/interface.jl`, `_optional_solver_value` now uses
the same `_solver_range_loss` check as untyped solver resolution. A sweep
of `src/` found the soft Gaussian and PIC constructors in this file,
the spectral constructor in `spectral.jl` and Gaussian-PIC forwarding to
the PIC constructor in `gaussian_pic.jl`. The regression derives the
families from the registry and covers `kbb1`, `kbb2` and
`luminosity_scale` on each. It verifies the stored value for a derived
scale, zero, a negative scale, a representable subnormal and the largest
finite Float32. No solver default or collision arithmetic changed.

## Regression checks

The three testsets added in `test/suite/strong_strong.jl` ran against
the original and repaired implementations. On the original there were
78 passes, 29 failures and six errors. The repaired implementation passed
all 113 assertions. Use the suite's extracted runner with the following
titles for a local check.

```bash
julia --project=. --threads=4 test/run_extracted_testsets.jl \
    "Source-slice bounds distinguish empty field shards from invalid coordinates" \
    "Typed solver scales reject range loss at construction" \
    "Float32 lattice Green tables accept rounded integer offsets and reject displaced grids"
```

A separate [CPU neighbour run](audit_pic_and_solver_scales_2026_12_25_evidence/cpu_checks.tsv)
on the working tree passed 30,774 assertions in 14 extracted blocks,
including the three new ones. It exercised the companion grid modes,
the aspect-ratio warning and refusal, cache expansion, non-finite input
guards, the untyped solver refusals and explicit scales. CUDA was hidden
for this run. No other suite file ran in it. The CUDA comparisons above
run the lattice backend contract separately.
