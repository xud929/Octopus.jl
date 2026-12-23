# Unit U5 report: elements, placement, field boundary (turn values)

Tree 57fedefe, 2026-12-22. Independent audit; the stage records and stage audits were opened only after the leads
below were written, to see whether a lead was already recorded.

Region: `src/elements/{lattice_magnets,thin_elements,solenoid,ptc_finite_length,patch,aperture,phase_space_reset,
misalignment,ref_tilt,beam_line,floor_plan,runtime_arc_length}.jl`, `src/tasks/turn_placement.jl`, the field boundary
of `src/knowledge/Knowledge.jl` with its consumer `src/tasks/turn_plan.jl`; decisions D3 to D6; tests T1, T8, T10, T15.

## Provenance

Read in full: turn_placement.jl, turn_plan.jl, turn_values.jl, turn_modulated.jl, misalignment.jl, ref_tilt.jl,
floor_plan.jl, runtime_arc_length.jl, phase_space_reset.jl, aperture.jl, and the numeric construction and the
realisers of the magnets, thin kinds, solenoid, correctors, PTC cavities and patch. Read by section: the magnet
kernels of lattice_magnets.jl (types and body dispatch only), beam_line.jl's selectors and splitting tools, the
docstrings of Knowledge.jl. Suite testsets read: field guards, T1 sweep, aperture, survey, placement, rolls.

Executed (`result/tva/probes/U5/`): the oracle `lib.jl` and probes p1 to p17, CPU and CUDA. Oracle: per turn a static
task is built from the turn's numbers and tracked one turn from the same beam; the live task runs one turn at a time
and once as a whole window; coordinates compared with `isequal` (signed zeros count). A guard names a case whose beam
dies. Controls: 1e-13 added to a strength reads red (190 of 240 values), 1e-12 added to a placement reads red
(200 of 240).

## Leads

### LEAD U5-1 [Moderate, confidence high] src/elements/thin_elements.jl:597
Claim: A static named strength set through `set_param!` on a thin multipole kind is tracked by the static compile and
silently dropped when any other field of the element holds a turn value.
Mechanism: the static compile folds the declared named keys (`_thin_strengths`, thin_elements.jl, F-106); the realiser
and `_turn_base` read `knl`/`ksl` only (`_magnet_slots(row,T,spec,:knl,:ksl)`), and `_check_turn_readers` inspects
live inputs only, so a static declared key nobody reads passes. The nominal element loses it too. `set_param!`
does not refuse the key (`spec.k1l = ` does). A live `k1l` through the same door is refused, loudly.
Repro: `p9.jl` part A. `s = ThinMultipoleSpec(; ksl=(0.0, tv)); set_param!(s, :k1l, 0.05)` with the table at 0:
px of particle 2 stays 5.1717e-5 (the identity, 78 of 240 values differ); the same spec with `ksl=(0.0, 0.0)` gives
-3.3159e-5, equal to `ThinMultipoleSpec(k1l=0.05)`. `p11.jl` shows it on thin_multipole, thin_dipole, thin_quadrupole
and thin_sextupole. The same door on a bend (`set_param!(b, :angle, ...)`) also splits the two routes: the live
compile rebuilds the spec and folds `angle` into `h`, the static one ignores it (8.1e-3 apart), and a quadrupole's
`k1` beside a stored `kn[2]` is refused live and ignored static.

### LEAD U5-2 [Minor, confidence high] src/tasks/turn_plan.jl:126, src/elements/beam_line.jl:936, src/knobs/turn_values.jl:366
Claim: Every refusal raised while the line compiles omits the element's name and path, and three of them omit the
field or the kind.
Mechanism: `_turn_input_keys` prints `kind.field`; `_placement_length_value` prints "L" alone; `_require_turn_column`
prints only the source; the nominal compile lets the constructors' own messages through. `_TURN_PLACEMENT` already
holds the path at that point and `_refresh_plan!` uses it for the per-turn refusals.
Repro: `p12.jl`, an element QX in a girder R/G: 13 of 13 refusals lack the name. `L`: "L feeds the line survey and
cannot be a turn value". A whole two-column source on `k1` or `x_offset`: "turn source joint needs a valid column.
Use v[i] for a scalar field." `SBendSpec(angle=tv)`: "sbend.h cannot vary by turn", a key the user did not write.
Expected: the element's path, the kind and the field as written.

### LEAD U5-3 [Minor, confidence high] src/elements/aperture.jl:561, src/tasks/turn_plan.jl:10
Claim: A table whose every row is valid is refused because its default nominal, 0, is outside the field's domain, and
the message reads as if the table held the bad value.
Mechanism: `TurnValue(table)` defaults `nominal=0`; the base element is built at the nominal (D3). Nothing in the
refusal says "nominal".
Repro: `p12.jl` last part. `ApertureSpec(x_limit=TurnValue([1e-3]; name="x"))`: "aperture x_limit must be positive;
got 0.0". `RFCavitySpec(..., gamma0=TurnValue([20.0]; name="x"))`: "gamma0 = 0.0 is below 1". A 20 m bend of
h = 0.1 with b0 = [0.1]: refused as a quarter-turn drift. The static element at the table's value compiles in all three.
Expected: the refusal names the nominal and the remedy (`nominal = ...`).

### LEAD U5-4 [Moderate, confidence med: the nominal rule may be intended here] src/analysis/one_turn_matrix.jl (seam, outside the region)
Claim: `one_turn_matrix` and `analyze` on a line with a live field silently analyse the nominal machine, and a table's
default nominal is 0, so a quadrupole driven by `TurnValue([0.6, ...]; name=...)` is analysed switched off.
Mechanism: the analyses compile outside a task and get the base element (D3). No docstring in `src/analysis/` mentions
turn values or nominals, no warning is emitted and the status is `passed`. D3 names the contextless `track!` only;
`survey` refuses a live roll in the same position.
Repro: `p14.jl`, `p16.jl`, a FODO cell. Horizontal half trace: 1.576 with the live QF, equal bit for bit to K1 = 0;
0.834 with K1 = 0.6, which every row of the table is within 0.1 % of. Log empty in both.

### LEAD U5-5 [Minor, confidence high] src/tasks/turn_plan.jl:402
Claim: A per-turn refusal does not name the turn value, which D6 promises ("names the field, the element, the turn
value and the turn").
Mechanism: the message is built from `b.label` (kind, element, live fields) and the inner error. The source is in
`plan.columns` and is not read. T15 as staged asks for field, element and turn only, so no test sees it.
Repro: `p14.jl`. Sources "ok_source" and "regulator_ch7" on `hkick` and `vkick`, the second 1e300 at turn 1 in Float32:
"corrector C1 (hkick, vkick) refused turn 1: ArgumentError: corrector: vkick must be finite". Expected: "regulator_ch7".

### LEAD U5-6 [Minor, confidence high; Float32 only] src/elements/templates.jl:132, src/elements/lattice_magnets.jl:3873
Claim: A typed Float32 RBEND derived through the class form does not reproduce the static derivation bit for bit.
Mechanism: `RBendSpec(template; ...)` subtracts and re-adds `angle/2` on each face. The static path rounds the stored
face to Float32 before that arithmetic; the live path keeps one Float64 expression rounded once.
Repro: `p16.jl`. `RBendSpec(q; name="b")` with q a `RBendSpec{Float32}` of live `e1`: 548 of 2000 face angles differ
from the static build (809 of 2000 with a new angle), 0 in the direct form, 0 in Float64. One coordinate of 240 moves
by 2.3e-10. The differences are of the size of a Float32 ulp of `angle/2`. D8 (2) allows Float32 lines to move against
the old tree, not against the static construction (T1).

## Clean, with what was measured

- Central property, elements (CPU, both precisions). 162 randomised magnet cases (`p2`) and 152 others (`p3`), six
  turns each, zero in 30 % of the entries, signed zeros, 1e-60, sign changes, nominal zero against value nonzero and
  the reverse: 0 values differ. Covered: named strengths and tuples on every thick kind, body strengths on a drift,
  `b0` through zero with `h` fixed, `:exact` and `:drift_kick`, orders 2 and 4, `curved` true and false, faces, both
  fringe models, wedge coefficients, RBEND by arc and by chord, solenoid straight and curved, every thin kind,
  corrector with and without length, patch, three aperture shapes and a predicate, both PTC cavities on both routes.
  Two further cases were refused on both sides at the same turn (curved solenoid too strong).
  No case reached "magnet shape was absent from the compiled turn plan".
- Static partners. 1078 cases (`p11`): one live field, up to three choices per kind, beside every other declared numeric
  field held at a static nondefault number. No difference when built through a constructor; 141 were refused on both sides.
  Strong beams, markers and accelerating cavities were not in this sweep.
- Placement (`p4`, 140 cases, both conventions, both precisions): all seven inputs at once on eight kinds, girders in
  girders with an aperture and a marker inside, rolled bends under a static girder, repeated placements with
  overrides, reversed and repeated lines, `expand=false`. 0 values differ; no override leaked. In the `:bmad` nested
  case an aperture leaves 3 to 11 of 100 particles at the worst turn. Small assemblies (thin only, marker only): clean.
- Edits after the task is built (`p9` C): numeric to live to numeric on `kn`, `x_offset`, `ref_tilt`: clean.
- Buffer 0, 1, 3, 7, :auto from `start_turn=4` over two windows on nested girders (`p9` D): equal to the static runs.
- Contextless `track!` follows the nominal element, and every cell is back at its base after a window (`p9` E).
- T10: 0 bytes per turn on 40, 130 and 300 entries with 52, 169 and 390 bindings of nine kinds (`p9` F). Exact and
  drift-kick bends with a live `b0` were not in it (known open item).
- Survey: harmonic and fixed-frequency cavities inside moving girders (`p8`), aperture positions (`p14`), an in-line
  BPM's readings and `s_positions` after a moving girder (`p17`): equal to the static runs.
- Long lines (`p8`): 120 and 360 entries and a girder of 240 members, both conventions and precisions: 0 values differ.
- Loss (`p7`): 1932 and 1951 losses over five turns with a moving jaw in a moving girder; counts, names, turn, element
  and all six coordinates equal on CPU. On CUDA the particle, turn, element and counts are equal and the recorded
  coordinates agree to 4.8e-18 (Float64) and 1.4e-9 (Float32).
- Routes: `with_overrides`, `spec.field =`, `line[i].field =`, `@elements`, class forms, `deepcopy`, raw
  `ElementSpec`, live knob times source: clean apart from U5-1 and U5-6. `show`, `knob_report`, `placement_table`,
  `element_help` accept a live spec. `survey` refuses a live roll, as documented.
- Field boundary (`p5` lists every kind and key): every refused physical field is a length, a curvature, a bend angle or
  a patch input, all documented. No integer, flag, symbol or method field is accepted.

## Observations, not leads

- CUDA: with several live fields at once the live and the static run differ by rounding (at most 5.6e-17 in Float64);
  cases with one or two live fields were bitwise (`p13`). Recorded by the stage 4 record (two kernels contract products differently).
- A bend with a gap and a FINT crossing zero loses its beam near zero (|FINT| <= 1e-12 at hgap 0.02) and keeps it at
  zero. The static magnet does the same (`p15`); only a program that ramps FINT makes it easy to reach.
- The unread-integrals warning repeats once per window, so five one-turn calls print it five times (the stated rule).

## Unchecked

- Strong beams, `Linear6D` optics, radiation, thin cavities and reference programs beyond the scalar field sweep:
  other units. Thin accelerating cavities inside moving girders.
- MPI and strong-strong tasks with moving placements.
- CUDA beyond ten short cases; device compile time of a magnet with 8 to 16 native shapes in one kernel.
- BigFloat working type and dual parameters through the placement realiser.
- The magnet kernels themselves (shared by both sides of the oracle, so an error there is invisible to it).
