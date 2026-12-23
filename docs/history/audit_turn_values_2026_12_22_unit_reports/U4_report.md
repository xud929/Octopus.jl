# U4 report: element realisers (independent audit of turn values, 2026-12-22)

Region, frozen tree 57fedefe: `src/elements/turn_modulated.jl`, `rf_cavity.jl`, `crab_cavity.jl`, `linear6d.jl`,
`linear_maps.jl`, `chromaticity_kick.jl`, `lorentz_boost.jl`, `radiation.jl`, `particle_tunes.jl` (turn lines),
`strong_beam.jl` (constructors, scales, slices, realisers; not the Faddeeva kernels), `src/knowledge/LinearOptics.jl`,
`src/tasks/turn_plan.jl`, and the expression layer they read (`src/knobs/turn_values.jl`).
Decisions D3 to D6, D7 (7a), D8; tests T1, T4, T9, T14, T15.

Method. `probes/U4/oracle.jl`: a dynamic spec tracked one turn at a time by a `TrackingTask`, against a fresh static task
built from that turn's numbers (`start_turn = n`); coordinates compared bitwise (zero signs excepted), then every field
of the realised runtime element against the static compiled one, then the same turns in one window, then the element left
after the window against the static nominal. It imports no realiser. Control: a static number off by 1e-15 relative is
reported MISMATCH (`p1.out`, first row). Outputs are beside the probes (`p1` to `p11`).

Provenance: everything under "Leads" and "Clean" is MEASURED unless it says READ. The stage records in `docs/history/` were
opened only after the leads were written; none of the leads below is recorded there or in `docs/todo.md`.

## Leads

### LEAD U4-1 [Minor to Moderate, confidence high] src/elements/linear6d.jl:675 (against :464)
Claim: a Float32 `Linear6D` in the optics form whose stored optics hold a Float64 number does not equal, turn by turn, the
element built from the turn's numbers; its refresh at the nominal value does not even reproduce its own base element.
Mechanism: the static compile forms the matrix in `promote_type(numeric_type(spec), typeof of every stored optics entry)`
(`_linear6d_matrix_from_optics`, :464) and rounds once to Float32; the realiser calls `_linear6d_transfer(T, ...)` with
`T = Float32` (:675), so the whole derivation runs in Float32. A purely typed `Linear6DSpec{Float32}` stores Float32 numbers
and agrees; `set_param!`, `with_overrides` / a placement override and the flexible `ElementSpec{:linear6d}(; numeric_type =
Float32, ...)` store the Float64 they are given, and there the two routes part. Float64 lines are unaffected. The suite's T1
only builds the typed form with one source of one value.
Repro: `OCTO_UNIT=U4 /dev/shm/octo-tva/jl --project=. --threads=4 .../probes/U4/p6_more.jl` prints
`entries differing between base and refresh at the same value: 8 of 36; max ulp 31.0` (correct: 0) and
`override dynamic == override static: false` (correct: true). `p5_sweep.jl`: 42 of 42 MISMATCH rows are this one (every
optics field in Float32 through `set_param!`), 0 in Float64.

### LEAD U4-2 [Moderate, confidence high on the measurement, medium on the class; static elements too] src/elements/strong_beam.jl:3177, src/tasks/turn_plan.jl:493
Claim: a physics-form (`charge`, `npart`) Gaussian strong beam placed after an accelerating cavity on a single pass without a
`reference_program` is kicked at the line's ENTRANCE energy, not the energy at its own position.
Mechanism: without a program the scale reads `_strong_energy(factors)`, the executing beam's reference before the pass, in
the static compile and in `_turn_strong_scale` alike, and the chain hands a strong beam `chain.program === nothing`
although it already holds `chain.exit`. The same line under a program uses the local energy (`ring.refs[station]`), and
`docs/public_api.md` says strong-strong collisions use the local energy "including after an upstream gain on a single pass".
The docstring at :870 ("the weak beam's current energy at the entrance of each turn") describes the no-program case and is
wrong for the per-cavity program.
Repro: `p6_more.jl`, 2.5 GeV proton, station of 1 GV, then the strong beam: single pass `kbb = -9.7918e-8`, one turn of a
program over the same station `kbb = -6.9941e-8` (correct at 3.5 GeV); ratio 1.40 = 3.5/2.5. rms py after the kick
9.36e-4 against 6.68e-4. A dynamic gain gives the same wrong scale (`p4_lifecycle.jl`).

### LEAD U4-3 [Minor, confidence high] src/tasks/turn_plan.jl:139 and :401
Claim: a refusal of a realised value names neither the turn value nor the placement, and for a strong beam not the field,
where D6 promises "the field, the element, the turn value and the turn" and T15 "the field, the element and n".
Mechanism: the label is kind, the spec's own `name` and the list of ALL dynamic fields; the placement path and index computed
a few lines below for the record (`name`, `placement`) are not used. A Gaussian's label is "constructor inputs" (beta, alpha,
sigma, covariance) or "thin" (kbb, klum, center, angle). A broken cavity chain is caught with `current == 0`, so the message
lists every binding and does not say which cavity broke it.
Repro: `p4_lifecycle.jl`, "messages": two unnamed cavities, the second bad: `thin_rf_cavity  (frequency) refused turn 1`, no
index, no `the_bad_source`; two cavities both named CAV: `thin_rf_cavity CAV (frequency) refused turn 1`; C1 good, C2 bad:
`turn source for thin_rf_cavity C1 (frequency), thin_rf_cavity C2 (gamma0) refused turn 1: ... gamma0 = 2.6911 follows 2.6645`.

### LEAD U4-4 [Minor, confidence high] src/tasks/turn_plan.jl:10, src/knobs/turn_values.jl (`TurnValue(values; nominal=0)`)
Claim: a table of legal values on a field that must be positive is refused at compile for its default nominal 0, with a
message that never mentions the nominal.
Mechanism: the base element is compiled at the nominal; the constructor's own refusal is passed on unwrapped.
Repro: `p4_lifecycle.jl`: `sigma = (TurnValue([1e-4, 2e-4]; name="sx_table"), 1e-5)` gives "strong-beam transverse sizes must be
positive (sigma)"; `beta1` from `[1.0, 2.0]` gives "matrix must be finite and canonical symplectic ... residual=Inf"; a
frequency table gives "frequency must be positive and finite, got 0.0 (... a knob frequency resolves here ...)". A correct
message would say the nominal value 0 of source `sx_table` is illegal and to give `nominal=`.

### LEAD U4-5 [Minor, confidence high] src/elements/strong_beam.jl:3138 (`_turn_base`)
Claim: a turn-dependent `sigz` beside explicit slices is accepted, recorded as a varying field, and changes nothing.
Mechanism: explicit `slice_center`/`slice_weight` replace every use of `sigz`. The sibling field `slice_width` is refused
as dynamic in exactly this situation (:3143); `sigz` is not. `offset_slices` / `offset_slices!` store explicit slices, so
"offset the slices, then vary the bunch length" reaches it. A static `sigz` there is inert too.
Repro: `p7_big.jl`: `dynamic sigz beside explicit slices: no error`, `tracks exactly the element without sigz: true`;
`offset_slices then dynamic sigz: no error`, `equals the static 7 mm beam: true` (7 to 9 mm asked). Expected: a refusal.

### LEAD U4-6 [Minor, confidence high, out of hypothesis, static too] src/elements/beam_line.jl:935, from rf_cavity.jl (stored `L`)
Claim: D8(3)'s "a dual static field passes" does not hold for a thin RF or accelerating cavity built by its constructor: any
dual parameter dies in the task compile, dynamic field or not.
Mechanism: the untyped constructor stores `L = T(0)` in the promoted type, a Dual, and the survey calls `Float64(L)`. A raw
spec storing no `L` works. Turn values run only in a task, so the constructor form cannot combine the two.
Repro: `p8_dual.jl`: `MethodError: no method matching Float64(::ForwardDiff.Dual...)` at `_placement_length_value` for all 8
static and dynamic cases; bare compile passes. `p9_misc.jl`: the raw spec passes with equal value and derivative
(0.3297359656395619) for the static and the dynamic phase.

## Clean (measured)

- Central property, Float64 and Float32, nominal zero with nonzero turns and back, sign changes, several independent sources
  at once: RF strength, voltage, physical-input, `reference=`, `harmon` 1 and 7, dynamic `e0`, `mc2`, `gamma0`, raw form;
  crab N = 1, 2, 3, 40, raw form; accelerating cavity, one pass; `Linear6D` with all 39 optics inputs dynamic in the four
  form pairs, entrance only, exit only, point pairs, matrix, `dmu` to 1e4; both dispersions; coupling in both modes; boosts;
  chromaticity (18 inputs, raw form 2, optics); radiation (24 inputs, three methods, both flags). 73 + 99 ok rows in
  `p1.out`, `p2.out`, the only failures being U4-1.
- Gaussian beam, 139 ok rows (`p3.out`): 7 slice methods x ns 1, 2, 5 with 16 or 17 inputs dynamic; three virtual drifts;
  coupling as spec, matrix, runtime; optics points with coupling (forms 1, 2) and dispersion; 4 x 4 and 6 x 6 covariances
  whose cross terms vanish on some turns; explicit slices, per-slice offsets, compiled kernel; placement overrides on a
  dynamic beam equal the same overrides on the static one (`p6.out`); one spec placed twice; a compiled kernel shared by two.
- Metadata sweep, every numeric slot of every eligible field of the 12 kinds except the four below: turn 1 moves as the
  static rebuild does (`p5.out`, 442 ok). Slots inert in both: `beta[3]`, `alpha[3]` of the chromaticity kick
  (documented), `mc2` on the strength route (documented), `covariance[6,6]`. Not in the sweep: accelerating `charge`,
  `matrix`, `slice_width` and `thin`, of which the last three are covered in `p2.out` and `p3.out`.
- Validation parity: 28 + 19 + 14 refusals agree with the static constructor, and 21 non-finite expressions are refused at
  the right turn with the beam bit for bit untouched, an upstream corrector included (`p7.out`). Stricter than static: zero
  chromaticity beta (the known `docs/todo.md` row), a strength overflowing Float32.
- Optics matrix against a BigFloat dense product written from the theory note: 40 random coupled, dispersive transfers with
  all inputs dynamic, worst error 6.1e-16 of max |M|, each equal to the static compile bit for bit.
- 7a: `kbb` equals a fresh task at the moved reference (2.5 to 5 GeV, ratio 0.5), alone and with a dynamic size; under a
  program `kbb` and `klum` equal the static element at each turn's energy, with dynamic `npart` too; explicit scales fixed.
- Nominal fields and object identity after a window, a source error in turn 2 and `turns = 0`; contextless call and `track!`.
- Radiation draws are the static element's on every turn. T14: every realised leaf in the 256-bit reference is BigFloat and
  equals the BigFloat static build in all 9 cases (`p7.out`; RF field by field in `p11.out`, its NaN in `p7.out` is a bare
  element's unbound survey), while the Float64 build differs.
- Dual static beside dynamic field: value and derivative equal static for crab, `Linear6D`, coupling, chromaticity, Gaussian.
- Luminosity rows equal the static element's per turn, isolated and fused. Moving placement with moving body: 5 kinds, equal.
- CUDA, 3 turns, both precisions: 3 Gaussian lines and an RF + `Linear6D` + radiation line equal static CUDA bitwise.
- Structural fields (N, harmon, L, ns, slice_method, virtual_drift, flags, forms, modes, rng_id, coupling) are all refused;
  `XYCouplingSpec(mode=...)` by a TypeError rather than by a named message.

## Unchecked

- Allocation of the refresh (T10), the buffer, generators, MPI, strong-strong, per-cavity programs over several turns: other
  units. The accelerating cavity on more than one turn. `particle_tunes` beyond its refusal of dynamic optics.
- Constructor warnings: only the inert-radiation warning was exercised (once, as static). D8(1)'s RF voltage difference was
  READ (it is recorded in `docs/history/turn_values_stage2_2026_12_21.md`), not re-measured.
- The suite's own testsets were read, not run.
