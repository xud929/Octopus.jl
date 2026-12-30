# Pending owner decisions

These questions are open. Measurement can proceed where separately
authorized. Hold the affected change until the owner decides. Record
the answer, scope, date, evidence and reopening condition in a dated
record, then link it from the [standing decisions](experiences/decisions.md).
See [active work](todo.md) and [deferred work](deferred.md).

The first number in each source link is the line in the delivered ledger
at `157e1383`. A suffix preserves the original finding number.
Follow the link for the original title, qualifications and measurements.

| item | state | Decision needed before adoption | Source |
|---|---|---|---|
| Bend exit as b0 tends to zero | Pending | Choose a survival rule for the drift loss versus survival at b0 = 1e−12, x = 6.8e11 m. Hold exit changes until the limiting test is specified. | [50.1](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L50) [record](history/design_signals_2026_12_10.md) [2](history/simplification_batch_s1_2026_12_11.md) |
| Large-turn bend cancellation | Pending | Decide whether to adopt cancellation removal and which large-turn witnesses must pass. | [56.2](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L56) [record](history/simplification_batch_s4_2026_12_13.md) [2](history/faces_offset_horner_2026_12_13.md) |
| Pitched exit momentum | Pending | Decide whether to compute it from small quantities and which pitched-momentum tests govern adoption. | [56.3](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L56) [record](history/simplification_batch_s4_2026_12_13.md) [2](history/faces_offset_horner_2026_12_13.md) |
| Curved frame rewrite | Pending | Decide whether to adopt small rotations for curved frames under 53 after assessing 58.1. | [56.5](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L56) [record](history/simplification_batch_s4_2026_12_13.md) [2](history/faces_offset_horner_2026_12_13.md) |
| Translation steering | Pending | Decide whether to form steering analytically and specify the required translation checks. | [56.6](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L56) [record](history/simplification_batch_s4_2026_12_13.md) [2](history/faces_offset_horner_2026_12_13.md) |
| Solenoid momentum and rotations | Pending | Decide whether to carry kinetic momenta across steps and merge half rotations. Specify near-pi checks. | [56.7](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L56) [record](history/simplification_batch_s4_2026_12_13.md) [2](history/faces_offset_horner_2026_12_13.md) |
| Sources of fifteen registry examples | Pending | Verify all recalled settings and record sources or corrections before treating them as sourced. Resolve the octupole discrepancy explicitly. See the values below. | [65](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L65) [record](history/gpu_segments_2026_12_08.md) |
| Turn values and surveyed geometry | Pending | Keep lengths, frame curvature, bend angle and spatial patch inputs refused. Choose fixed geometry, a priced typed per-turn bind with versioned positions, or separate fixed-length floor changes. The existing 300-entry rebind took 545–717 μs and 1.96–2.11 MB plus position updates. | [69](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L69) [record](history/turn_values_stage4_2026_12_21.md#what-the-existing-rebind-costs) [2](history/audit_turn_values_stage4_2026_12_21.md) |
| Standing campaign authority | Pending | Decide whether to allow a persistent coordinator or any unattended writes after host approval. Specify eligible tasks, limits, expiration, revocation and who can authorize publication. Preserve current restrictions until adopted. | [Operating boundary](design/campaign.md#acceptance-and-rollout) <!-- task: OCT-AUTH --> |

## Settings awaiting verification in 65

Plan step 8 (unit CV and fix R1-7) moved fifteen registry examples to machine values at a 275 GeV proton beam (B rho 917.3 T m), the magnet fields from machine classes recalled, not looked up: quadrupole 71.2 T/m (a RHIC arc quadrupole), dipole 3.78 T over 9.45 m, sextupole 1380 T/m^2 (a third of an LHC MS's ~4400), octupole 4.6e4 T/m^3 ("two thirds of an LHC MO's ~6.9e4"; the 2026-12-08 interview flagged ~6.3e4 as the recalled figure), solenoid 2 T, the EIC crab pair 197 + 394 MHz, the strong beam at the EIC 10 GeV x 275 GeV point. The values: `example_spec(kind)` for each kind, each example's source in the comment beside it (the magnets in `src/elements/lattice_magnets.jl`); the table with old and new values: unit CV's report, `result/plan8_2026_12_08/units/CV_report.md` (untracked, in the main checkout); the unit: [`history/gpu_segments_2026_12_08.md`](history/gpu_segments_2026_12_08.md), section 2.
