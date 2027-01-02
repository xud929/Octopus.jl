# The agreement rule of a cavity reference chain

A chain of RF cavities compares neighbouring reference energies. With
ForwardDiff duals it also compares their derivatives, because the next
map would otherwise lose one in silence. The rule that decided whether
two derivatives agree was wrong three times. This record replaces it
with a strict one. It corrects `d8c79fe5` and the section "Roundoff and
agreement" of its [record](audit_todo_dual_chain_2027_01_02.md), before
either was pushed.

## What was wrong

A derivative that cancels is roundoff, so it never equals zero. Each of
the first three rules forgave roundoff by an estimate of its size.

| Rule | How much it forgave | What broke it |
|---|---|---|
| First repair | 1e-10 of the cancelled terms | 17% wrong, found by [U2](audit_todo_dual_chain_2027_01_02_unit_reports/U2_report.md) |
| `d8c79fe5` | 16 eps of their size | 99.9% wrong, [first review](audit_todo_chain_rule_2027_01_02_unit_reports/review1_report.md) |
| Running error bound, never committed | its own bound, per operation | 99.9% wrong, [second review](audit_todo_chain_rule_2027_01_02_unit_reports/review2_report.md) |

The coordinator reproduced the case against `d8c79fe5`. Ten stations of
500 MV at 2.856 GHz stand on crest. The seed is time in seconds, and the
voltage drifts by 1e-5 to 5e-5 per second. A plain energy behind them
was accepted with `pz' = -9.61e-10`. Numeric lines give -9.557e-7.

The cause is common to all three. A seed in seconds multiplies every
phase term by `2 pi f`, about 2e10. Roundoff of terms that large exceeds
a real derivative, so any allowance for it hides that derivative. Before
`d8c79fe5` such a line stopped in a `MethodError`.

## The rule now

1. Two partials agree when `|a - b| <= (1e-10 + 4 eps)(|a| + |b|)`, at
   every order. One that is not finite never agrees. Nothing is carried
   along the line.
2. The chain compares with the exit as compiled, which is the number the
   printed remedy gives, in every precision.
3. A cavity that declares `e0` and `mc2` may agree in eV instead, to
   four roundings of its own two numbers. No phase enters. Seven
   spellings of `gamma0*mc2` needed at most 2.7.

The code is shorter than before. Ordinary numbers keep their bits,
messages and allocations. The 192 bytes that one build showed per
`execute!` come from the package image. An unused constant moves the
same number.

## What it costs

A plain energy is refused where a derivative cancels and leaves
roundoff. Examples are a zero crossing, a closed bump, whole periods in
a phase and an energy-recovery pair. The message says how to follow the
exit, and the line then passes. The [strict rule report](audit_todo_chain_rule_2027_01_02_unit_reports/strict_rule_report.md)
lists the spellings. Of 4,000 random Float64 lines where nothing
cancels, none was refused in first order.

What can still pass unseen:

- **The compile lost the derivative.** Its exit has a partial of exactly
  zero. The remedy gives the same number, so no check can see it. The
  third review found 7 such lines among 17,721.
- **Below the tolerance.** A wrong part under 2e-10 of the partial
  passes, 1e-6 in Float32.
- **The eV comparison** hides about 9 eps of the mass term for a first
  derivative at equal energies. Energies that differ by the allowed
  1e-10 raise that to 1e-10 of it.

## Third review and integration

The [third review](audit_todo_chain_rule_2027_01_02_unit_reports/review3_report.md)
said to ship. It compared 46,443 wrong partials and followed 19,300
lines with the printed remedy. Four small findings remained.

- **S1, fixed.** Behind a ring declared by voltage, "the same gamma0"
  was no usable advice. The message and the [public text](../public_api.md)
  now ask for what the ring declares.
- **S2, recorded above.**
- **S3, fixed.** A rule that took the precision of a coarser neighbour
  passed every test. Two lines now catch it.
- **S4, left.** Two Float32 refusals print another last digit.

The remedy for a programmed gain failed beyond one turn and now says so.
A dual without partials counts as its value.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Duals without partials in a cavity chain | Closed | Track two bare thin rings, and one ring and one station on a referenced beam, with strength ForwardDiff.Dual(0.01). Treat such a dual as its value, also nested. | [U3-3](audit_todo_dual_beam_2027_01_02.md#duals-without-partials) <!-- task: OCT-DUAL-EMPTY --> |
| Roundoff derivatives formed before a cavity energy | Closed | Asked to accept two spellings that differ by roundoff. The strict rule refuses them by design and prints a remedy that works. See the [standing decision](../experiences/decisions.md). | [Neighbour](audit_todo_dual_chain_2027_01_02.md#residues-formed-earlier) <!-- task: OCT-CHAIN-RESIDUE --> |

## Checks

Before integration, on the CPU with four threads, the author ran
`Pkg.test` with `only=` on `turn_modulation`, `reference_preparation`,
`ptc_elements`, `beam_reference` and core. It passed 13,777 assertions,
with 43 skipped for lack of CUDA. Sixteen of seventeen mutants failed
and the last is equivalent. After S1 and S3 the coordinator reran the
changed testset (310 pass), the surviving mutant (now caught) and both
campaign verifiers. The full CUDA gate covers the rest before the push.

The scripts are under the [evidence directory](todo_chain_rule_2027_01_02_evidence/strict/spellings.jl).
Each `lib.jl` names the checkout and depot it needs.
