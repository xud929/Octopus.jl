# U3: ordinary numbers and the stored reference

36c19eaf38f0495b91cc097f31a80d71

- Before: base clone at d8c79fe5, left clean. After: `c3/u3/after`, the
  same commit plus `candidate1.patch` (sha256 2cd0f09d6df68033).
- Start 1798869307, end 1798870922 (26 minutes). Julia 1.12, CPU, four threads.
- Scripts and raw logs are in `c3/u3/` and `c3/u3/log/`. Line numbers are
  on the patched tree.

## Verdict

- No numeric result, reference, receipt or refusal text changed.
- I found no ForwardDiff partial that reaches `beam.reference`, a strong
  beam's energy, a physical-input cavity, a receipt or a collision energy
  without a refusal.
- The refusal is right, but its remedy is incomplete for two kinds of user.
  Following the printed advice step by step leads to a wrong derivative
  with no message (U3-1 and U3-2).

## Findings

### U3-1. The remedy fails when a physics-form strong beam is in the line

Severity: moderate (text). Confidence: high on the facts, medium on the
severity. New in the patch: `src/tasks/Tasks.jl:3331` and the new paragraph
in `docs/public_api.md`. The base stopped in a bare MethodError.

Line: a station with a seeded voltage, then a `GaussianStrongBeamSpec` with
`charge` and `npart`. The referenced beam refuses and names two ways out.
Both stop (`follow.jl`, `log/follow_after.txt`):

| Step | Result |
|---|---|
| `execute!(task, rep)` | refused: "no beam is in scope ... or give kbb and klum explicitly" |
| Beam with no reference | refused: "the tracked beam's charge is 0.0 ... or give kbb and klum explicitly" |
| `rep` with `kbb` a number | runs, d(px)/dV = -5.78e-15 |
| `rep` with a dual `kbb` that follows `gamma1` | runs, d(px)/dV = 2.4646319e-13 |
| Central difference, numeric, referenced beam | 2.4646319e-13 |

The third row is what the two messages together advise. Its px derivative
has the wrong sign and is 43 times too small. The kick scales as 1/E of the
exit, and a plain `kbb` drops that. The text should say that `kbb` must
carry the exit energy's derivative.

### U3-2. The remedy does not work as written for a strong-strong user

Severity: moderate (text). Confidence: high on the facts, medium on the
severity. New in the patch, same constant.

A `StrongStrongTask` with an active station on a referenced beam prints the
same text (`ss_dual.jl`, `ss_dual3.jl`).

- `execute!(task, rep)` and `execute!(task, rep, rep)` are MethodErrors.
  The task takes Beams only.
- A Beam with no reference is refused: "beam1 E0 must be finite and nonzero
  when kbb1 is not specified" (`slicing.jl:132`).
- With `kbb1` and `kbb2` as numbers it runs. Values equal the referenced
  run exactly. The px derivatives are wrong by up to 1.607e-13 of 1.621e-13.
- A dual `kbb1` in an untyped `GaussianPoissonSolver` is a MethodError.
  In `GaussianPoissonSolver{Dual}` it is right to 4.2e-23.

A working remedy exists. It needs a Beam with no reference, a solver typed
in the dual, and a `kbb1` that follows the exit. The text also does not say
which beam's line refused. Other strong-strong refusals do.

### U3-3. A dual with no partials stops in UndefVarError

Severity: minor. Confidence: high. On the base for two bare rings. Newly
reachable through a referenced Beam, where the base gave a MethodError.

`ForwardDiff.Dual(0.01)` has zero partials slots. One thin ring tracks it
bare. Two rings, or one thin ring or station on a referenced beam, stop:
"UndefVarError: V not defined in static parameter matching". The source is
`_chain_number` in `ext/OctopusForwardDiffRules.jl`, which builds
`Partials(())`. No particle moves. A thin crab cavity works.

### U3-4. Dual strong-strong fails after particles have moved

Severity: minor. Confidence: high. On the base. The author listed the site
and wrote that the movement was not measured.

With the default `:equal_area` slicing, `slicing.jl:270` throws
`Float64(::Dual)` at the first marker. A station before the marker has
already moved the particles. PIC fails in `plan_fft!` and spectral in
`_spectral_ws_setbox!`, also after moving. `beam.reference` and
`next_turn` stay at the entrance. Gaussian with `:equal_width`,
`:equal_count` or `:normal_quantile` runs with duals.

### U3-5. Two small points

Severity: nit. Confidence: high. New in the patch.

- The refusal does not name the cavity. The chain refusals print its
  position, and `_follow_station!` has the spec in hand.
- `docs/history/todo_dual_chain_2027_01_02_evidence/review.jl:51` calls
  `_chain_plain`, which no longer exists. Its replay needs the old commit.

## Question 1: ordinary numbers

All records are byte-identical between the trees. One text contains the
checkout path and is equal once that is removed.

| Record | Cases |
|---|---|
| `numeric_u3.jl lines` | 870, of which 611 track and 259 refuse |
| `numeric_u3.jl program` | 90, of which 22 track |
| `numeric_u3.jl ss` | 14 strong-strong |
| the previous round's `numeric.jl` and `numeric_ring.jl` | 105 and 14 |
| `hook.jl`, failure after the station, then a retry | 8 |
| `small.jl`, integer, rational, BigFloat, complex, NaN and wrong types | 28 |

- The line cases cross Float64 and Float32 with bare, coordinate-only,
  flat, referenced and referenced-without-`npart` carriers.
- They cover thin ring, harmonic, accelerating, crab and PTC cavities, and
  static, knob and live fields, including live `gamma0`.
- They cover physical-input cavities behind stations, one to three stations,
  and misaligned, ref-tilted, nested and repeated placements.
- Strong beams, static and live, sit before, between and behind stations.
- Each case prints coordinates and reference in hexadecimal and the strong
  beam scales and reference receipts. It then reruns on the cached line,
  runs the same moved beam again, and runs `turns=0` on a new task.
- `_accelerating_exit_reference`: 336 comparisons with the old formula on
  lines of 0 to 6 stations, two references each. None differ.
- `_refresh_at!`: a wrong `local_ref` (other charge, mass or energy) gives
  the old formula's bits in both precisions and on both trees.

Allocations (`alloc_u3.jl`), before and after:

| Case, Float64 | Before | After |
|---|---|---|
| live station, per turn refresh | 1248 B | 1248 B |
| three live stations with strong beams, per turn refresh | 3744 B | 3744 B |
| live station, whole `execute!` | 26256 B | 26128 B |
| static chain, whole `execute!` | 28512 B | 27776 B |
| `_strong_beam_factors` | 0 B | 0 B |

Every other row is equal or lower, in Float32 too. Inferred types of the
factors, `_survey_length`, `_station_exit_reference` and
`_at_local_energy` are unchanged.

## Question 2: can a partial be dropped?

The test was mechanical (`dual_u3.jl`). A dual run on a referenced beam that
completes is a leak if a numeric step of the same seed moves
`beam.reference.E0`. No active seed leaked.

- Refused before any particle moves: strength, voltage (all three forms),
  phase, `gamma0`, `e0`, `mc2` and `charge`, static or beside a live
  field, also with a live nominal of zero gain. Also nested lines,
  ref-tilt, a second station, and two seeds whose gains cancel.
- Refused at any level: second seed, zero outer partial, mixed and triple
  nesting, NaN, Inf, subnormal, integer, Float32 and BigFloat duals.
- Completed, correctly: seeds in frequency, offsets, rolls, a ring behind a
  plain station and a strong beam's `npart`. Derivatives match central
  differences and the exit energy equals the numeric run's.
- TurnValue tables, nominals and functions, knobs and expression literals
  refuse duals themselves. So a live value cannot gain a partial that its
  nominal compile did not see.
- Fields assigned after construction are refused like constructor ones.
- A line compiled for a bare pass, or for a strong-strong pair without
  references, is recompiled and refused for a referenced beam.
- Programs refuse active voltage, strength and phase, also at zero nominal
  gain. Seeds elsewhere keep the program's energy exactly.
- Receipts of a dual run with an artifact equal the numeric ones. Float32
  duals give the Float32 run's energy, kick scales and coordinates.

Callers, by reading:

| Function | Callers | State |
|---|---|---|
| `_station_exit_reference` | `turn_plan.jl:110,587`, `Tasks.jl:1365,3393,3634` | refuses. The first runs at compile. 587 and 1365 are then a second guard. |
| `_accelerating_exit_reference` | `Tasks.jl:1347`, `interface.jl:4220` | last station only. Every station was checked at compile. |
| `_turn_exit_gamma` | `Tasks.jl:3628`, `turn_plan.jl:596`, `interface.jl:5299` | keeps partials. The last refuses. |
| `_transition_reference!` | `Tasks.jl:1374`, `interface.jl:4432` | takes a Float64 reference |
| `_chain_value` | `turn_plan.jl:368,639,697`, `reference_program.jl:491`, `Tasks.jl:3588,3596,3792` | digests, comparisons, messages, and program numbers already refused |
| `Float64(` of fields in `src/tasks` | none left on a station's fields | |

## Question 3: the collision energy line

`interface.jl:5299` is reached with a dual station. I recorded its input.

- Zero partials, static and live: it receives
  `Dual(3.0285700070965715, 0.0)`, returns the plain energy, and a Gaussian
  collision finishes. The stored E0 is that of the numeric run.
- Active partials: never reached. The first statement to stop is
  `_follow_station!` (`turn_plan.jl:110`) through `_station_exit_reference`
  (`Tasks.jl:3339`), before tracking, for either beam's line.
- It cannot be reached by another path. Without a reference the line
  returns two statements earlier. The compile cache is keyed on the
  reference, and `beam.reference = x` is refused.
- A direct call with an active station gives "a collision needs a plain
  energy at its station", so the guard itself works.
- A solver typed Float64, or beams of different types, stop earlier with
  their own messages.

## Tests

The five new testsets pass (48, 72, 11, 33 and 32). Three older ones on the
exit pass too (15, 4 and 66). Two mutants of mine:

| Mutant | New testsets | Older testsets |
|---|---|---|
| exit taken from the first station | all pass | two fail |
| live exit read from the nominal map | all pass | one fails |

Both are caught, by the older tests in `reference_preparation.jl`. The new
ones compare a dual run with a numeric run, so they miss a fault common to
both.

## Not checked

- CUDA, MPI, the fast lane and the full gate.
- RandomWalk or other generators as live station fields.
- `MomentObserver`, `BPMObserver`, snapshots and `write_beam_coordinates`
  with duals, which the author lists.
- Whether derivatives of nested duals are right. I checked only refusal.
- Complex strengths beyond an equal error text on both trees.
