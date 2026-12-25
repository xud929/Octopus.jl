# Compensated Float32 reference ramps and neighbour audit, 2026-12-25

## Result and verification

The owner asked to close [U6-5](audit_turn_values_2026_12_22_unit_reports/U6_report.md)
for slow ramps. The reference momentum can change by less than one
Float32 rounding per turn. In 10,000 turns with a 29 keV step from
1 TeV the old line lost all the damping. After the change the fractional
error in the damping was at most 0.000146 across the following cases.
The [scripts and output](audit_float32_ramps_2026_12_25_evidence/README.md)
include the original failure and the same runs after the fix.

The table reports the ratio of measured damping to
$1-P_{\rm first}/P_{\rm last}$ for transverse momenta of 1, 1.3 and
1.9 mrad. A value of 1 is exact. Each row covers an external boundary
and one on-crest accelerating station. The Float64 controls were unchanged.

| Energy change per turn | Original range | Corrected range |
|---|---:|---:|
| +29 keV | 0 | 0.999855–1.000066 |
| +31 keV | 1.977102–3.756494 | 0.999979–1.000094 |
| +70 keV | 0.875915–1.664239 | 0.999951–1.000041 |
| +1 MeV | 0.994902–1.058214 | 1.000000–1.000004 |
| −29 keV | 0 | 0.999893–1.000078 |

## Implementation and scope

The former warning depended on the mean step over an entire program.
The new decision reads the momentum change at each actual scaling,
including stations whose gains differ within a turn. The cutoff is
the earlier warning threshold of ten Float32 precision units. Rounding
the multiplier once loses the smallest steps. Rounding its product
also loses a different fraction at each particle momentum. The
[derivation](../theory/programmed_ring.md#small-float32-steps) explains
why each particle has two relative transverse residuals and one additive
longitudinal residual.

| Site checked | Property and control |
|---|---|
| `src/tasks/reference_program.jl` | The boundary supplies the physical ratio before tracking. The compensated change includes the unit offset of longitudinal momentum. Float64 and larger steps keep the ordinary map. |
| `src/elements/rf_cavity.jl` | Each programmed station scales in place. A difference of mass shells retains the small longitudinal change. Bare and single-pass cavities have no error array. |
| `src/tasks/turn_plan.jl`, `turn_buffer.jl` | Shared errors follow one beam through its stations, rebinds and contiguous windows. A failed window cannot publish its working array. A fresh program, changed coordinate storage or repositioned cursor starts clean. |
| Tracking and strong-strong turn loops | Both paths use the same boundary method. Station-bearing lines still return no external step. A global tracking id is converted to the local slot with the shard offset. |
| Measurement preview | An independent preview originally lost the previous low parts when copying a continued beam. The [companion audit](audit_turn_buffer_2026_12_25.md) covers the fix. |

## Tests and neighbours

The [ten targeted blocks](audit_float32_ramps_2026_12_25_evidence/targeted.txt)
passed all 695 assertions with bounds checks and CUDA active on the RTX
4500 Ada. This includes the single-pass determinant and symplectic undo,
near-rest matching, invalid RF energy, and the numeric replay of larger
steps. The testset names and per-block counts are in the linked excerpt.
The full gate is recorded separately in the batch commit.

The regression in `test/suite/reference_preparation.jl` checks both
transverse momenta to one final-coordinate ulp, and longitudinal momentum
to two ulps of the largest initial momentum deviation. It includes
deceleration, a synchronous particle, a change of storage, CPU and CUDA,
and a 2,000-turn window split after 533 turns. The larger-step test
checks lazy allocation and clearing the residuals. A two-rank MPICH
probe ran the new `test/mpi_program_check.jl` block with bounds checking
on 129 particles, split after turn 13 of 32. Both ranks passed for an
external boundary and for a local station. A [two-beam control](audit_float32_ramps_2026_12_25_evidence/pair.txt)
with one profile on each line retained its five and six local slots.
Both CPU and CUDA were within one final horizontal momentum ulp.

An independent [two-station check](audit_float32_ramps_2026_12_25_evidence/neighbours.jl)
adds the gains to each particle's physical energy, then converts the
result to the final reference. Across the four 10,000-turn proton ramps
from 1 GeV to 1 TeV, the maximum absolute errors in normalised horizontal
and longitudinal momenta were 8.21e-10 and 6.90e-10 respectively.
The tolerances are one and two Float32 ulps at 0.02.

## Cost and limitations

A beam first needs three Float32 values per local particle when a small
step occurs. The two-station check used 48 bytes for four particles.
A continued window can hold the committed and pending arrays together.
The change adds arithmetic and memory traffic. No speed claim was tested.

Residuals belong to particle slots in the six coordinate arrays. Keep the
slot order when continuing a program. A large step clears prior errors and
a flat step preserves them. The correction covers normal-range reference
scaling. Ordinary tracking, RF input precision, subnormal momenta, and
other changes to the particle state retain their own rounding. A slow
ramp still needs a reference program precise enough to encode its steps.
