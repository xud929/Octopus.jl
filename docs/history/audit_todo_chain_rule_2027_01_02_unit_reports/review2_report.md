# Review of the replacement rule (`out/rule.patch`, sha256 8916141b...)

**Verdict: do not integrate it as it is.** It repairs every case of my first
review, R1 to R6. It still accepts a derivative that is 99.9 % wrong on a plain
Float64 line (N1). The line that follows the exit is right to a few per cent there.

**I would ship neither this rule nor the bare strict rule.** The strict rule needs
two small corrections, or its printed remedy fails. With them it accepted no wrong
line that following the exit would have repaired, and the remedy passed on all 12,670 random lines. It needs no
error type and no state carried along the line.

CPU, four threads, patch applied to `d8c79fe5`. Scripts and outputs are in
`out/review_rule2/`. Run one with
`TREE=<patched checkout>; source env.sh; run $PWD/<name>.jl`.

## Findings

### N1. A real derivative hides behind phase terms that cancel. Confirmed, moderate.

Source: `ext/OctopusForwardDiffRules.jl`, `_fd_given`, `_rounded` and
`Octopus._chain_leave`.

R1 had every station on crest, where the sine is an exact zero. Off crest the
phase terms `V sin(phase) 2 pi f` are real and can cancel between stations. Each
leaves a bound of about 5.5 eps of its size. The bound stays when the terms
cancel exactly, and a real derivative below it is lost.

**An energy-recovery line (`m6_erl.jl`), Float64.** An injector of 5 MV with a
fixed phase drifts as `V (1 + r t)`. Two stations of +500 MV and two of -500 MV
follow at the phase `0.35 + 2 pi f t`, 2.856 GHz. A dump cavity has a plain `e0`.
Seed: time in seconds. Error of pz' or pz'' at z = 0 against numeric lines:

| Order | Injector | Plain `e0` | Error, plain | Error, followed |
|---|---|---|---|---|
| 1 | r = 0.01 /s | refused | | 0.3 % |
| 1 | r = 0.0025 /s | **accepted** | 99.9 % | 2.6 % |
| 1 | r = 0.001 /s | **accepted** | 96.9 % | 4.5 % |
| 2 | curvature, tau = 50 us | refused | | 0.5 % |
| 2 | curvature, tau = 100 us | **accepted** | 99.2 % | 1.6 % |

- At second order a live plain `e0` is accepted as well.
- At z = 1 mm the accepted plain lines are wrong by 112 to 251 %. Followed lines
  are noisy there too, 12 to 151 %.
- At tau = 1 ms the followed line is itself all noise, so nothing is lost there.

**Other lines (`m1_chirp.jl`).** Largest drift that a plain `e0` passes:

| Line | Float64 | Float32 |
|---|---|---|
| 10 stations at +0.35 and -0.35 rad, all drifting | 8.2e-6 /s | 1.6e3 /s |
| two bunchers at +90 and -90 degrees, then a station on crest | 3.6e-5 /s | 8.6e3 /s |
| energy recovery at 0.05 rad | 5.2e-4 /s | 1.2e5 /s |
| energy recovery at 0.35 rad, 5 stations each way | 9.7e-3 /s | 1.7e6 /s |
| the chirped or the energy-recovery line with every phase at 0 | 0 | 0 |

- At 0.8 of these drifts the real tasks were 78 to 192 % wrong when plain and 3
  to 84 % wrong when followed. Energy recovery in Float32 was not run as a task,
  since its energies already differ in value.
- The size is about `5.5 eps 2 pi f tan(phase)` for the chirped line. For energy
  recovery multiply by the volts of the main linac over those of the injector.
- The linac of R1 hid 6.4e-5 /s under the old rule. The last injector line hides
  150 times more under the patch. The old rule would be about seven times looser on
  that line (estimated from its formula, not run).
- The report says an error "up to the compile's own loss" is accepted. Here it is
  40 to 60 times the error of the followed line.

### N2. A phase near a quarter period loses its real derivative. Confirmed, minor.

Source: `sincos(::_Rounded)` and the 4 in `_fd_cos(_fd_given(g.phase, T), 4)`.
Script `m3_snap.jl`.

The window is `2 eps |phase|`. In Float32 at 6000 periods it reaches 0.31 degrees.
A plain energy behind the stored phase `2 pi 6000 + 0.0053` is accepted with
pz' = 1.227e-7 per rad. Following gives 1.48250e-7 and central differences at the
same phase 1.48250e-7, so the accepted value is 17 % wrong. In Float64 the window
matters only for absolute phases. At `t0` = 100 s it takes 3.4e-4 rad, and
dgamma/df = -0.006 per Hz is lost.

## Your questions

1. **Either of two exits.** I found no wrong line that passes by switching exits.
   A drift equal and opposite to the roundoff of the phases passes, but then the
   derivative of the stored line is zero. The window was one step in a scan of 4000.
   The snapping itself gives N2. A Float32 phase stored in Float64 is not moved
   and a plain energy is refused. `f` seeded behaves as N2. `L` enters no energy.
2. **One rounding per input.** It is the larger part of the 5.5 eps in N1. The
   strict rule hides nothing beyond 1e-10 of the partial itself.
3. **Growth.** The bound is linear in the number of stations: 6.3 to 5.5 eps of
   the summed terms for 2 to 400. Near rest it follows the true slope. After 200
   steps up and down it is 4e-9 of the partial at gamma - 1 = 0.1 and 1 % at 1e-7.
   A plain energy was refused in all of them (`m4_bound.jl`). Infinite and NaN
   bounds are refused, and I found no user route to one.
4. **Second order.** See N1. The shortest time scale that is lost is 70 us in
   Float64 and 4.4 ns in Float32, on crest as well as at 0.35 rad (`m2_second.jl`).
   Third order was covered by the random search alone.
5. **Ordinary numbers.** Nothing changes. `numeric.jl` (110 lines) and
   `numeric_ring.jl` (14) are identical to `d8c79fe5`. `live_cost.jl` gives the
   same bytes per check and per `execute!` in all nine rows.

**Replay.** R1 lines are all refused when plain and accepted when followed. R2, R3,
R4 and R5 have no refusal left. The new R6 text names the way out. The new testset
passes its 170 assertions.

## Which rule to ship

Three rules on the same random lines (`fuzz.jl`, `remedy.jl`, seeds of my own).
The search is built around cancellation, so its refusal rates are far above those
of ordinary lines.

| | Patch | Strict | Strict with two corrections |
|---|---|---|---|
| Plain energy behind a real derivative, accepted (Float64, order 1) | 35 of 4759 | 0 of 3058 | 0 of 3545 |
| The same in Float32, order 1 | 98 of 2437 | 2 of 1252 | 2 of 1511 |
| Correct lines refused as first written (Float64, order 1) | 97 of 4000 | 2012 of 4000 | 1511 of 4000 |
| **Printed remedy refused** (Float64, order 1) | 0 | **989 of 4000** | 0 |
| Printed remedy refused, all six runs, 12,670 lines | 0 | 3072 | 0 |
| Energies summed by the user, voltage route, order 1 | 0 of 16,000 | not run | 0 of 16,000 |
| The same at order 2 | 0 of 12,000 | not run | 2520 of 12,000 |

In the two Float32 lines the compile itself has lost the partial: its exit has an
exact zero, so the remedy gives the same plain number (`m7_two.jl`). The patch
accepts them too. No rule that compares with the compile can see this.

The bare strict rule fails your own criterion. With a seeded `mc2` its remedy
`e0 = gamma0*mc2` is refused, which is U2-1 again.

**The two corrections** (`mutant_local.jl`, a prelude of about 20 lines):

1. Compare with the exit as compiled, `op.gamma1`. The check forms it again in
   Float64, which breaks the remedy for Float32 lines.
2. Allow a declared `e0/mc2` four roundings of its two terms, at that cavity only.
   No phase enters this size, so a seed in seconds cannot inflate it.

Nothing is carried. From `d8c79fe5` this removes `_chain_gain`, `_chain_larger`,
`_chain_advance` and `carried`, and keeps `_chain_size` for the quotient alone.

**Why I prefer it.** Any bound on roundoff hides what lies below it, and a seed in
seconds multiplies the bound by `2 pi f`. Each of the three rules so far had such
a case. My own direction in the first review has the same defect, as the author's
`phase_as_bound` mutant shows. The corrected strict rule errs only towards a
refusal whose remedy works, which you named as the worst acceptable outcome.

**What it costs.**

- A plain energy behind a zero crossing, a closed bump or whole periods is refused
  again (R2, R3, U2-2). On crest at phase 0 it still passes.
- R4 and R5 lines are refused again. The remedy serves all of these.
- In the three testsets that change, 82 assertions fail. 79 expect a plain or
  hand-written energy behind roundoff to pass. The other three join that with a
  refusal. They would have to ask for the refusal and for the remedy.
- The message could say that a derivative which is only roundoff is refused too.

Keep the R6 text of the patch in either case.

**Limits of this advice.** I ran the corrected rule through the search, real tasks
(`m5_local_tasks.jl`) and the six testsets with duals, not as a reviewed patch. The
factor four is a choice. No remedy needed more, and I have not proved it.

## Not checked

CUDA, MPI, `Pkg.test`, a referenced `Beam`, strong-strong tasks, and the patch on
`9787056a`. Tracked files hold only the patch.
