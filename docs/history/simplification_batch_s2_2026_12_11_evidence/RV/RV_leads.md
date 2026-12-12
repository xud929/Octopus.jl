# Reviewer RV: leads on the rounding simplification batch, first review pass (2026-12-12, trees 283465a and 532849c, read-only)

The batch's first independent review (`docs/design/rounding_simplification.md`; scope approved by the owner: units UF,
U6, U2 and U1 with the neighbour audit of the routes and the warning; U3 and U5 read where they touch it). Format of
`docs/comprehensive_audit.md` and of the precedent `../simplification_note_2026_12_11_evidence/review/R_leads.md`: each
lead with its id, severity, the note's line and the code anchor, the claim, the reproduction and its output, the
suggested direction (never a patch). Probes in `probes/`, outputs in `out/` (first line of each: the command, the
pinning, the tree). Every Julia run through `result/simplification_batch_s2_2026_12_11/bin/jl-RV` (a depot of its own),
`numactl --cpunodebind=1 --membind=1`, 4 threads unless stated, on tree `283465a` (the session's base, no file outside
this directory changed; line numbers are `283465a`'s unless a lead says `main`: on `main` after U1b the reader's lines
before `_rounding_g` sit 2 lower). The GPU (RTX 4500 Ada) was shared: unit U1b's suite process (pid 2559396, depot
`sb2-U1b`) was on it from about 03:45, other units' later; each output names the processes it saw. No timing claim
below rests on a GPU measurement.

Unit U1b landed on `main` during the pass (`f431b28` .. `cb2c049`, then the coordinator's `f57d577` and `532849c`); its
review is the section "U1b", run on this branch rebased onto `532849c`.

## Summary

| id | severity | one line | unit |
|---|---|---|---|
| RV-1 | Major | Both rounding suite files are red on `283465a` (fixed by `f57d577` since): the declarations' tripwire asserts 12 parsed declarations, the tree has 11 since U3 removed the device class; `rounding_float64.jl` then skips its last three testsets (the reader's red witnesses, its constants and scale hook, the coverage tripwire); the same stop hid 81 units of `elements_tracking.jl` from U5 to U1b, 82 of 83 green extracted | U3 / U1a / U5 |
| RV-2 | Major | The 256-bit reference's verification cannot see a data path narrowed in code: a reference whose BigFloat w(z) goes through the arm's Float64 function verifies, and X then reads a 53,600-ulp defect of the arm as 6.78 ulps | U2 / U1a |
| RV-3 | Major | The near-round declaration's exact bound, 8192, is 8 times the census's rule on this tree (worst 145.6 ulps at N = 2000 -> 1024), its evidence the removed device algorithm; its witness reads 1.03 of the bound; the skew body's Float32 bound is 2 times the rule after U5 | U1a / U3 / U5 |
| RV-4 | Minor | Seven of the eleven declarations hold inside instances that read A (5.8 to 64 ulps against bounds of 2048 to 65536): a guard broader than its B hides a future B there up to 97 to 11,400 times the reading | U1a |
| RV-5 | Minor | The element-boundary scale counts particles a later element loses: on a witness line the survivors' px scale is 10 times below the reader's, and a 300-ulp CUDA defect of every survivor reads 37.5 ulps (X passes it; G catches it by 17 %) | U1a |
| RV-6 | Minor | The widening through T misses values resolved at compile from a non-float container: a `SpectralNoise` table and a knob expression keep their Float64 values in a Float32 instance's reference (up to 5.3e-8 relative), and the leaf check, the note's tripwire for this, is blind to both | U2 |
| RV-7 | Minor | Five branches of the reader that suppress a judgement (a line's declared member, a declared instance above its turns, category C, a declared no-route reason, a turn with no survivor) are reached by no instance of the set and no testset; the suite's only NAMED sentence is the phase-space reset's (driven here, four of them behave as the note says; C was not reached) | U1a |
| RV-8 | Minor | After U5, ten marker rows per precision compile to the bare marker and measure the identity, and no magnet row lies above the pitched-frame declaration's 10 mrad edge | U1a / U5 |
| RV-14 | Minor | The instance table's turns are derived at run time from the survival check and pinned nowhere (14 rows per precision below 3 turns): a defect that shortens a magnet's survival lowers its row's turns silently instead of reading red | U1a |
| RV-9 | Note | The aperture exemption is per instance (any loss of an aperture row passes the survivors check: a beam an aperture kills whole reads green with no particle judged), and a line holding a declared member also skips X's comparison of the arms' losses with the reference's | U1a |
| RV-10 | Note | Compile-time 256-bit design formation is threaded BigFloat outside `_with_exact_reference` (the memo forms outside its lock); U6's eight-task testset forms twin and remedy designs concurrently | U6 / U5 |
| RV-11 | Note | Hand-copied lists in the suite with no tripwire: the witness table's `precisions`, the red-witness testset's seven todo rows (one of them named by no declaration since U3), the regime count of RV-1; the triage's copy of the suite's rule differs on a declared no-route reason | U1a / U1c |
| RV-12 | Note | A task-managed instance is judged at its last turn only; the named sentence names 1 turn, turns 2 to turns - 1 go unnamed; a `:cpu` row's G is not named NOT RUN | U1a |
| RV-13 | Note | `_merge_declared` takes the union of the coordinates with the larger bound, so a merged declaration bounds a coordinate by a cause that does not act on it (a Float32-only regime's text appears on a Float64 instance) | U1a |
| RV-15 | Minor | Six drawing rows of the set (`rf modulated`, `crab modulated`, four radiation rows) take a stream id from the process's counter: two whole builds in one process differ on them, and five built alone through `labels=` differ from the whole set's, against U1b's "each exactly as the whole set builds it" | U1b (pre-existing ids) |
| RV-16 | Note | The backend script's per-instance arm passes an instance NOT JUDGED for any reason (its line arm accepts only a declared member) | U1b |
| RV-17 | Note | G has two implementations, the reader's and `_rounding_g` (which calls itself the one); a change to one does not reach the other | U1b |

Counts: 3 Major, 7 Minor, 7 Note (RV-15 to RV-17 from U1b's review, section "U1b"; RV-1 fixed on `main` by
`f57d577`). Sound (re-verified, sections "Checked and found sound" and "U1b: checked and found sound"): the warning on
every compile route, its memo under concurrency and its remedy's cost; UF's faces; the widening on every spec instance
of the set; the line-member rule's behaviour; the reader's thread-count invariance; the CUDA arm on the device for
every row; every declared instance within its bounds at N = 2000 on both arms; the declarations' witnesses beyond
C_A(P) max(envX, 1); the contract's G; the removal's readers.

## Major

### RV-1 (Major): both rounding suite files are red on `283465a` (fixed since by `f57d577`); the testsets after the failing one do not run, and U3's "green" for the declarations rested on a testset that never ran

- Note: section 4.1 (the declarations' tripwires), section 10 (the two rounding workers); `AGENTS.md`, "A check only
  counts while it executes" and "Do not hand-copy knowledge".
- Code: `test/suite/common.jl:486` (`@test length(regimes) >= 12  # the parser read the declarations`), read by
  `rounding_suite_declarations` in both `test/suite/rounding_float64.jl` and `rounding_float32.jl`. Unit U3's
  `faa1774` deleted the twelfth declaration (`_STRONG_BEAM_DEVICE_ALGORITHM_DECLARED`) and its witness entry and left
  the count; the parser now reads 11 literals (the eleven listed in `out/regime_literals.out`).
- Claim: on `283465a`, `only=rounding_float64` fails `Evaluated: 11 >= 12`; the failing top-level testset stops the
  file, so the next three testsets of `rounding_float64.jl` do not run (the reader's constants, metric, members and
  element-boundary scale with its 1-versus-4-worker invariance; the reader's red witnesses; the coverage tripwire over
  every concrete track op): the parallel driver's accounting reads "testset units expected: 30; exactly-once
  violations: 3". Every other check of the declarations testset passed (52 of 53, every witness beyond its bound, every
  outside row outside, every row open). Before this tree the same testset had not run either: U3's runs on its rebased
  tree failed at the judge testset (the misaligned markers' two rows, U5's to remove) and the driver reported
  "exactly-once violations: 4" (`U3/out/rounding_float64.excerpt.out:78`), yet U3's report and the message of
  `faa1774` say "the declarations' witness and outside rows green". No run of either rounding file on the integrated
  tree (U3 and U5 together) is recorded before this one.
- Reproduction: `probes/run_suite_file.sh rounding_float64` (output `out/suite_rounding_float64.out`, 16.8 min wall
  for the file, 15m56s for the set's testset: "1096 / 1096"; then "Test Failed at .../common.jl:486, Expression:
  length(regimes) >= 12, Evaluated: 11 >= 12"; "rounding_float64.jl failed 16.8 min done 1 ... pass 1148 failed 1";
  "not run: rounding_float64.jl unit 3 ..., unit 4 ..., unit 5 ..."). `rounding_float32`: see
  `out/suite_rounding_float32.out` (16.7 min wall, the set's testset 15m57s, "1096 / 1096", the declarations
  testset 52 of 53 with the same `11 >= 12`; it is the file's last testset, so nothing else is skipped there). The
  three testsets the Float64 file skipped pass when run extracted on this tree (`test/run_extracted_testsets.jl`, `out/extracted_skipped_testsets.out`: 31, 21 and 1 passes, the hook's
  receipts `:elementwise` at one worker and at four, 4 exits each; R1-1 x 607 ulps red in the turn-end scale; case L
  at 16 cells x 487 red in it), so nothing else is red behind the count, within the extracted runner's limits.
- The same pattern in `elements_tracking.jl` on `283465a` (`out/suite_elements_tracking.excerpt.out`): the file fails
  at the old measurement-point testset (line 5201; the four asserts U5's report announced, "every regime has a measured
  row" and "every regime edge has a measured row on each side", the pitch edges' rows now bare markers) after 27.0 min,
  and the driver reports "testset units expected: 156; exactly-once violations: 81": since U5 landed (`98fb46f`),
  every later unit of the file had stopped running on `main`, among them U5's own two testsets, U6's and U7's warning
  testsets, UF's twins, the 256-bit pins of plan steps 8, 9b and 9d. Run extracted on this tree (the 83 titles after
  line 5201, `probes/run_unrun_extracted.sh`, ForwardDiff stacked from a scratch environment;
  `out/elements_tracking_unrun_extracted.out`): 82 pass, the 83rd errors for the extracted runner's known limit (a
  file-level `TRANSITION_NODES` it does not carry), so nothing was hiding there. U1b removed that testset; its report
  reads `elements_tracking.jl` ok, 131 units, on its tree.
- Fixed on `main` after this pass began: the coordinator's `f57d577` makes the floor `!isempty(regimes)` (U1b found the
  same red independently and reported it).
- Direction: derive the floor from the witness table (the two `setdiff` checks beside it already hold the parser and
  the table equal; a floor of `length(ROUNDING_DECLARATION_WITNESSES)` or `!isempty` keeps the parser's non-vacuity
  without a hand count); read both rounding files whole on the integrated tree before the session's gate, and record a
  unit's "green" only for testsets the accounting says ran (U3's two sentences corrected in the ledger, not the frozen
  report). A judge testset that fails keeps the file's later tripwires from running: splitting the declarations
  tripwire ahead of the set's 16-minute judge, or into its own testset that does not follow it, would keep one red
  from hiding the other.

### RV-2 (Major): `_verify_exact_reference` passes a reference whose data path is narrowed in code, and X then passes the arm's defect

- Note: section 1, item 3 ("It counts only when verified to have run in 256 bits ... a 2^-180 relative nudge of the
  inputs moving the output by less than 2^-100 ... a failed verification is red by name (a narrowed data path), never a
  skipped check"); section 3 (the floors: "The 512-bit check cannot see a series both runs share").
- Code: `src/contracts/rounding_reader.jl:241-280` (`_verify_exact_reference`): the leaf walk (stored floats only), the
  nudge `moved < 2.0^-100` over every coordinate and particle together (`moved` is the largest relative change, and a
  narrowed term's zero response is never larger than the identity part's 2^-180), the 512-bit run (the same code, so
  the same narrowing); its docstring says "a narrowed data path moves it by 0 or by at least 2^-53", and the code tests
  only the second.
- Claim: a Float64-grade function inside the BigFloat path (the case unit M's Float64 proxy was, and U2's seams
  removed) verifies. Witness, the elliptic strong beam of the set (60 x 20 um, eta 0.8), Float64, CPU arm, 400
  particles, one turn: (1) as on the tree, verified, CPU px 7.36 / py 11.8 ulps from exact; (2) the arm's Float64 w(z)
  degraded by a relative 1e-11 (`@eval`), against the genuine 256-bit w(z): verified, 4 violations, CPU px 53,600 /
  py 44,400 ulps (X sees the defect); (3) the same degraded arm against a reference whose `faddeeva_w(::Complex{BigFloat})`
  calls the arm's Float64 function: **verified true, 0 violations, CPU px 6.78 / py 2.21 ulps**. The per-input nudge
  responses show the narrowing (nudge x: response of px 4.7e-55 on the genuine reference, 2.2e-57 on the narrowed one),
  but no check reads them: the identity part of each coordinate carries the nudge through.
- Reproduction: `probes/rv_nudge.jl`, output `out/rv_nudge.out` (the three reads and both nudge tables).
- Direction: make the nudge a test of the response, not of its size: nudge one input coordinate at a time at two step
  sizes (2^-180 and 2^-120, say) and require each output coordinate's response to scale with the step within a factor
  (a Float64-narrowed term answers 2^-120 and not 2^-180), or compare the reference's response to a 2^-120 nudge with
  the T arm's finite difference (a Jacobian check). Print the nudge's and the 512-bit gap's numbers in the reader's
  output as the triage did (U1c removed them), so a reader of a log can see them. This is the only guard the note
  gives against a narrowed function in the reference. Tried here (`probes/rv_nudge_linearity.jl`,
  `out/rv_nudge_linearity.out`, src of `283465a`): one input coordinate nudged by 2^-180 and by 2^-40 on 16 particles,
  every output's response compared with the other's times 2^140. On five genuine references in both precisions (a
  quadrupole at order 4, the misaligned bend, the solenoid's class point, the elliptic and a near-round strong beam)
  the 432 response pairs each agree within |log2(ratio) - 140| of 2.4e-10 at most; with the BigFloat w(z) narrowed
  through Float64 the elliptic beam reads 13.1 and the near-round beam 10.6 (factors of 8800 and 1550): a threshold of,
  say, 2^-20 separates them by many orders, at the cost of two more 16-particle runs per input coordinate.

### RV-3 (Major): the near-round declaration's exact bound is 8 times the census's rule on this tree; its witness reads 1.03

- Note: section 4.1 (`exact_bound`: "the census's worst at every count up to `turns`, x 4, to 2^k"); section 4.2
  ("The near-round B is declared apart, in Float64"); the brief's item 2 ("each bound the census's worst x 4 to a power
  of 2 on THIS tree").
- Code: `src/elements/strong_beam.jl:1338-1349` (`_declared_class(::GaussianStrongBeam)`, exact bound
  `(8192, nothing)` on px and py, eta below `_DECLARED_NEAR_ROUND_ETA = 0.2`). U1a took 8192 from the census's 1029
  ulps (`U1a/out/declared_reread.out`: "strong beam round at IP, alpha (F-118) | d 1029 / 8192"), read when the
  instance carried the device algorithm's class merged with it; U3 replaced the device's and the host's w(z) and
  deleted the device class, and the comment above the method records U3's "1.73 times at most" without re-deriving the
  bound.
- Claim: on this tree, over the 17 near-round instances at N = 2000 (both arms, every turn up to 3), the worst distance
  from exact is 145.6 ulps (`strong beam near round beyond the 0.01 eta edge`, t3, px), so the rule gives 1024 (4 x
  145.6 = 582); at N = 400 (the suite) no instance reads more. The declared 8192 admits a near-round regression of 56
  times the current worst (and the removed device algorithm's 1029-ulp error would pass it again). The witness reads
  1.03 of C_A(P) max(envX, 1) at N = 400 (`strong beam round at IP, alpha (F-118)`, CPU py, 3 turns, envX 1.31): the B
  is barely beyond X now, and a small change of rounding makes the declaration "stale" and the file red.
- Reproduction: `probes/rv_reread.jl Float64 2000 declared` (output `out/rv_reread_f64_n2000.out`, e.g. "strong beam
  near round beyond the 0.01 eta edge ... DECLARED worst d 145.6 (t3 px) -> 4x pow2 1024 against exact bound 8192");
  the aggregate over both N and both precisions `probes/rv_bounds.py` -> `out/rv_bounds.out` ("Float64 | a strong beam
  nearly round ... | 17 | 145.6 ... -> 1024 | 8192 ... LOOSE exact x8"); the witness line in
  `out/suite_rounding_float64.out` ("witness strong beam round at IP, alpha (F-118) at 1.03").
- Also: the skew-content declaration's Float32 exact bound is twice the rule on this tree (worst 231 ulps at N = 2000,
  `drift-kick body under Forest-Ruth with a skew gradient k1s 1, 0.1 rad per step`, t1 py; 1024 by the rule, declared
  2048): U5's Forest-Ruth set moved it from the census's 391, and its Float32 witness from U1a's 5.48 to 3.05. Every
  other declaration's bounds, both precisions, equal the rule's once a declaration's merged instances are counted
  (`out/rv_bounds.out`: quarter turn, many steps, pitched frame, translation, misaligned curved, faced rolled frame,
  solenoid, damping, patch; CPU-CUDA bounds included).
- Direction: re-derive the bounds on the integrated tree by the rule (near round 1024, skew Float32 1024), and decide
  with the owner whether a B at 1.03 to 1.75 times the bound is still declared (its row "The strong beam's Faddeeva
  difference loses digits in Float64 near round" then carries the 1.03); re-read every declaration's bounds whenever a
  unit moves a kernel the declaration covers (U3 and U5 here), as a step of that unit.

## Minor

### RV-4 (Minor): seven declarations hold inside instances that read A; the guard then hides a future B there up to the bound

- Note: section 4.1 ("its guard reads the kernel's own quantity"; "A declaration is removed when its rewrite lands");
  the brief's item 2 ("Is any declaration broader than its B ... a declaration then hides future B's there?").
- Code: the guards, `src/elements/lattice_magnets.jl:3065-3098`, `src/elements/misalignment.jl:338-373`,
  `src/elements/strong_beam.jl:1338-1349`.
- Claim: at N = 2000, both arms, every turn up to 3 (P = 3, so C_A = 64 and any reading at or below 64 is A whatever
  envX), these inside instances read A on the coordinates their declaration bounds, against bounds of 2048 to 65536:

  | declaration (bound F64 / F32) | inside instance reading A (F64 / F32, ulps) | bound over reading |
  |---|---|---|
  | quarter or half turn (65536 / 32768) | `sbend at the quarter-turn edge` 5.76 / outside in F32 | 11,400 |
  | drift-kick body with skew content (2048 / 2048) | `drift-kick body under Forest-Ruth with a sextupole k2 5` 15.3 / 15.1 | 134 / 136 |
  | curved body of 32 or more steps (4096 / 8192) | `added: dk body h 0.1 K0 h nst 32 o2` 42.1 / 62.0; `... nst 32 o4` 63.3 (F64; 169 in F32, a B) | 97 / 132 |
  | pitched frame up to 10 mrad (8192 / 8192) | `added: sextupole x_pitch 0.0001` 22.9 / 11.3; `... 0.0002` 58.6 / 42.6 | 358 / 728 |
  | translation above 0.1 mm (4096 / 4096) | `sextupole translated beyond the 0.0001 m edge` 9.25 / 10.0 | 443 / 409 |
  | misaligned curved element (8192 / 8192) | `backlog: sbend faces 0.1 with tilt 0.3` 17.3 (F64; 133 in F32, the Float32 face B) | 473 |
  | strong beam near round (8192 / -) | eta 0.1 62.2, eta 0.2 63.8 (inside: the guard reads the smallest eta over the collision points), round at IP beta 22.5, the series blend 26.2, three slices 48.0 | 132 to 364 |

  The `sbend at the quarter-turn edge` reading is the reader's own red witness for a stale declaration
  (`rounding_float64.jl`, "(5)"), so the suite depends on this guard being broader than its B. The added row "strong
  beam near round, eta 0.2", meant by the note as the guard's outside row (section 4.2, "the guard's outside row at
  0.2"), is inside it. The census chose the guards; the effect is that a regression in these ranges is judged against
  the declaration's bound, 97 to 11,400 times what the instance reads now.
- Reproduction: `probes/rv_reread.jl` (`out/rv_reread_f64_n2000.out`, `out/rv_reread_f32_n2000.out`, the DECLARED
  lines per instance).
- Direction: for each guard, the owner decides between moving its edge to the B's onset measured on the kernel's own
  quantity (and the stale-declaration witness of the reader's testset to an instance made for it), or keeping the
  edge and stating the factor in the declaration's `why`; a per-coordinate bound read from the instance (the reader
  already records `declared_worst`) would cap the hiding at 4 times the instance's own reading.

### RV-5 (Minor): the element-boundary scale counts particles a later element loses

- Note: section 1, "The metric" ("the largest |c| of the 256-bit reference over the beam's particles at the input and
  at every element boundary up to turn t").
- Code: `src/track/phase6d_track.jl:351-370` (`_record_element_boundary!`: the largest |c| over every particle finite
  at that exit), `src/contracts/rounding_reader.jl:35-61` (`_rounding_distance`: the distance over the particles finite
  at turn t on both sides).
- Claim: a particle lost downstream of an exit enlarges the scale its survivors are judged in. Witness line: a thin
  quadrupole k1l 99, a 1 m drift, a 1 mm aperture, Float64, 400 particles, one turn: 30 survive; the reader's scale over
  the survivors' own is 9.99 (x), 10 (px), 3.35 (y, py), 2.09 (z). A synthetic CUDA arm moving every survivor's px by
  300 ulps of the survivors' px scale reads 37.5 ulps from exact and 37.5 ulps CPU against CUDA in the reader's scale:
  X passes it (C_A 64), G fails it only because 37.5 > 32 x max(envT 0.125, 1) = 32. On the set's three aperture
  rows the ratio is at most 1.75 (`aperture killing`, x and y; the composed line keeps all of its first 400 particles).
- Reproduction: `probes/rv_scale_loss.jl` (the recorder extended by `@eval` in the probe's process only to keep each
  particle's largest |c|), output `out/rv_scale_loss.out`.
- Direction: take the scale at each exit over the particles alive at the judged turn (a per-particle maximum, folded
  after the turn), or state in the note that a lost particle's pre-loss extent sets its survivors' scale.

### RV-6 (Minor): the widening through T misses values resolved at compile from a non-float container

- Note: section 3, "The widening through T" ("every stored parameter through T first ... rule parameters, sources and
  table entries included") and "The leaf check stays strict ... a parameterized type left out of the widening is then
  red by name at the leaf check, the tripwire".
- Code: `src/contracts/Contracts.jl:3065-3076` (`_widen_through`: a fallback `x -> x` for every type without a method);
  `src/elements/turn_modulated.jl:2196-2201` (methods for `TurnTable`, `WhiteNoise`, `PinkNoise`, none for
  `SpectralNoise`); `turn_modulated.jl:587-615` (`_spectral_synthesis`: the table formed in Float64 and converted,
  `table = T === Float64 ? x : T.(x)`, so a BigFloat compile widens the Float64 table, not the Float32 one);
  `src/knobs/Knobs.jl:52` (`KnobConst(value::Float64)`, kept by the fallback, resolved in Float64 at compile).
- Claim: on the 270 spec instances of the Float32 set every float leaf of the reference's spec is a Float32 value (the
  rule holds there). Outside the set: a crab cavity with `SpectralNoise` on phase and strength, an RF cavity with
  `SpectralNoise` on strength, and a quadrupole whose k1 is the knob expression `0.3 * 4`, each built in Float32: the
  reference's tables hold 64 of 64 entries that are not Float32 values, up to 5.31e-8 relative from the arm's entry
  widened; the knob quadrupole's compiled reference differs from its literal twin's (k1 = 1.2) in one float leaf by
  3.97e-8 relative. Each reference verifies (the leaves are BigFloat after the compile), so the leaf check, the note's
  tripwire for a type left out, does not fire. The effect on X was small here (CPU distances 2.07 to 5.01 ulps, both
  precisions); it is the parameters' rounding the note keeps out of X.
- Reproduction: `probes/rv_widen.jl`, output `out/rv_widen.out`.
- Direction: a `_widen_through` method for `SpectralNoise` (its sigma and band rounded through T, and the compile in
  BigFloat synthesising the table in T and widening it), knob expressions rounded at resolution where the spec is a
  reference's (or `KnobConst` given a method), and a tripwire on the spec rather than the compiled leaves: every float
  of the widened spec, at any depth, a value of T (the walk of `out/rv_widen.out` is one).

### RV-7 (Minor): the reader's suppressing branches are reached by no instance and no testset

- Note: section 1, item 5 ("Named, never passed"); `AGENTS.md`, "A check only counts while it executes".
- Code: `src/contracts/rounding_reader.jl:387-390`, :459-460, :480-481 (a line's declared member: G and X NOT JUDGED),
  :439-441 (a declared instance above its turns), :514-516 (category C), :405-408 (a declared no-route reason),
  :435-437 (no survivor).
- Claim: in the Float64 suite run the only NAMED sentence is the phase-space reset's "the class protocol refuses 1
  turn"; no instance of the set holds a declared member (U3 removed the two `cuda.jl` lines' member), none is read above
  its declared turns, none has a coordinate in category C, no kind declares a no-route reason, no beam dies; the
  red-witness testset of `rounding_float64.jl` exercises G, the untouched check, the turn-end scale, a stale
  declaration, a closed row and a failed verification, none of these five. A branch that suppresses a judgement and
  misfires reads green. Run here on six lines (both precisions, CUDA active), the line-member branch does what section 1
  item 5 says: a quarter-turn bend between drifts reads G and X NOT JUDGED and named at every turn in both precisions;
  a pitched sextupole or a near-round beam (Float64) between drifts reads X NOT JUDGED, G judged; the near-round beam in
  Float32 is judged by G and X; a one-entry `:line` holding the bend is the declared instance; a misaligned two-entry
  line holding the pitched sextupole finds its member through the wrapper. Three more branches, driven on the CPU arm in
  Float64, also do what the note says: the quarter-turn bend read at 4 turns names turn 4 "NOT JUDGED: above its
  declared class's 3 turns"; a 1 nm aperture names both turns "NOT JUDGED: no survivor on the CPU arm"; an octupole given
  a no-route reason by `@eval` names "exact check NOT RUN: no 256-bit route (...)" and returns `verified = false` with
  no violation (the suite's `@test r.verified` would read it red: RV-11). Category C was not reached: a thin sextupole
  and a drift over 3 turns at k2l 1e3 to 1e5 read envX at most 116 before the beam starts to die.
- Reproduction: `probes/rv_lines.jl`, output `out/rv_lines.out`; `probes/rv_branches.jl`, output `out/rv_branches.out`;
  the NAMED count in `out/suite_rounding_float64.out`.
- Direction: one red-or-named witness per branch in the reader's testset (a line with a declared member in each
  precision, a declared instance read at `turns + 1`, a map with envX above 1024, a declared no-route reason on a test
  kind, a beam an aperture kills whole), asserting the NAMED sentence and that nothing else is suppressed.

### RV-8 (Minor): after U5 ten marker rows per precision measure the identity, and no magnet row lies above the pitch edge

- Note: section 2 (the row rule: "a row stays where it reaches a kernel branch, option or range no other row reaches";
  "every declared class keeps a row inside its guard and one outside").
- Code: `src/contracts/rounding_reader.jl:633-636` (`_ROUNDING_KEPT_EDGES` keeps the pitch and translation edges'
  inside rows, which were markers); `src/elements/misalignment.jl` (`_misalignment_wrap` returns the bare marker,
  U5's `98fb46f`).
- Claim: in both precisions `marker x_offset`, `marker z_offset`, `marker x_pitch`, `marker y_pitch at / beyond the 1
  mrad edge`, `marker y_pitch at / beyond the 10 mrad edge`, `marker roll`, `line markers` and `marker at x_offset 1 cm`
  compile to `Marker` (the class point's), so they reach no misalignment branch; of the set's 33 misalignment frames
  one has a pitch sine above 0.01 (`backlog: sbend faces 0.1 with tilt 0.3`, 0.0148, a roll of a curved frame), none a
  pitched straight magnet, so the pitched-frame declaration's upper edge (10 mrad) has no outside row of its own; a
  magnet pitched beyond it (13335 ulps at 30 mrad in the old class's measurement) is undeclared and in no row.
- Reproduction: `probes/rv_set_audit.jl`, output `out/rv_set_audit.out` (parts (1) and (2)).
- Direction: U5's suggested patch moved nine such rows onto the misaligned zero-zeta crab dispersion for the old table
  (`result/.../U5/suggested_regime_rows_for_U1.patch`); U1b's move of the kept rows into `_rounding_instances` is the
  place to do the same, with a pitched magnet just beyond 10 mrad as the declaration's upper outside row.

### RV-14 (Minor): the instance table's turns are derived at run time and pinned nowhere

- Note: section 2 ("The turns of an instance are the table's (3 unless stated); the survival tripwire (section 6.3)
  holds every instance's beam alive on the CPU over its turns, so a dying instance is a red row of the table, not a
  rounding result"); section 6.2 ("the rule that chose it is the survival check ..., which the table's tripwire
  re-reads").
- Code: `src/contracts/rounding_reader.jl:693-699` (`_rounding_survival_turns`: the largest count up to 3 at which
  every lattice magnet survives, 0 only when one fails at one pass), :703-708 (`_rounding_add!` stores it as the row's
  turns); `test/suite/common.jl:412` (`@test inst.turns >= 1`); `test/suite/rounding_float64.jl:49` pins one magnet's
  value (the long quadrupole, 2).
- Claim: 14 rows per precision run below 3 turns on this tree (the three accelerating cavities' rows and the
  thin accelerating cavity's two at 1, a single-pass line; the drift-kick body at 0.5 rad per step at 1; the composed
  line at 2 by its label; seven magnet rows at 2: the strong long magnets, the drift-kick pure dipoles at and beyond the
  1.2 rad per pass edge, the order-2 body beyond the 0.4 survival edge). A defect that makes a magnet's probes leave
  the survival threshold one pass earlier lowers its row's turns by one and the row stays green; only a magnet dead at
  the first pass reads red. Before the batch each row's turns were its class's, a written number.
- Reproduction: `probes/rv_set_audit.jl`, output `out/rv_set_audit.out` (part (4)).
- Direction: pin each row's turns (a stated turns per row, the derived value asserted equal to it), so the survival
  check selects nothing silently; a row whose survival moves reads red by name.

## Note

### RV-9 (Note): the aperture exemption is per instance, and a line with a declared member skips X's loss comparison

- Code: `test/suite/common.jl:396` (`dying = inst.aperture ? Int[] : ...`: any loss of a row holding an aperture at its
  top level passes the survivors check); `src/contracts/rounding_reader.jl:480-488` (the comparison "loses or keeps
  particles the 256-bit reference does not" sits in X's branch, which a line holding a declared member skips);
  `_rounding_series` runs the task with `loss_report = false`, so the reader has no attribution of a loss to the
  aperture.
- Claim: on an aperture row, a loss in another element passes the survivors check; X still compares each arm's losses
  with the reference's, so only a loss the reference shares (a defect in generic code) passes, and on a line that also
  holds a declared member not even X compares. No instance of the set is both (the three aperture rows hold no declared
  member, `out/rv_set_audit.out` (4) and `out/rv_reread_*`). The extreme case reads green with nothing judged: a drift
  and a 1 nm aperture lose every particle at turn 1, the reader names both turns "no survivor" and returns no violation
  and `verified = true` (`out/rv_branches.out`, (b)), and an aperture row is exempt from the survivors check, so the
  suite's four assertions pass on a row that judged no particle.
- Direction: exempt only losses attributed to an aperture (the task's loss records), require at least one survivor at
  some judged turn, and keep the loss comparison outside X's branch.

### RV-10 (Note): compile-time 256-bit design formation runs threaded BigFloat outside `_with_exact_reference`

- Note: `docs/experiences.md`, "Threaded BigFloat code can deadlock in MPFR's constant cache" ("any threaded BigFloat
  computation raises the precision only after warming MPFR's constants at that precision on the main thread").
- Code: `src/elements/lattice_magnets.jl:2270-2276` (`_formed_design_wide`, `setprecision(BigFloat, _DESIGN_PRECISION)`,
  256 bits), :2351-2370 (`_memoized`: "the formation does not [hold the lock]"); U5 made the drift-kick design walk a
  256-bit coefficient set; `test/suite/elements_tracking.jl:7307` (U6: `_dk_survival_verdict` on eight tasks with
  `_DK_SURVIVAL_FORMING` false, so the twin's and the remedy's designs are formed into `_DESIGN_MEMO` concurrently).
- Claim: a compile on several tasks forms 256-bit designs on several threads with no warming of MPFR's caches; in the
  suite the eight-task test runs after other testsets have warmed them to 4096 bits, but its order is not a guarantee
  (U1b moves testsets between files). Not reproduced (a deadlock needs a cache growth under a collection); rv_warn's
  48 magnets compiled on eight tasks agreed with the serial verdicts (`out/rv_warn.out`, (2)).
- Direction: warm the caches once at `_DESIGN_PRECISION`'s largest working precision in `__init__` (cheap, and the
  caches only grow), or form designs under `_warm_mpfr_constant_caches`.

### RV-11 (Note): hand-copied lists in the suite with no tripwire

- Code: `test/suite/common.jl:427-466` (`ROUNDING_DECLARATION_WITNESSES`: each entry's `precisions` written by hand;
  `rounding_suite_declarations` skips a precision the entry does not list); `test/suite/rounding_float64.jl`, "(6)":
  seven todo-row titles asserted open by hand, among them "The rounding policy's simplification batch", which no
  declaration names since U3 removed the device class (the declarations' own rows are checked, derived, in
  `rounding_suite_declarations`); `common.jl:486` (RV-1's count); and the suite's rule copied into the triage
  (`validation/rounding_triage.jl:496-500`), which differs from it in one clause: the triage exempts an instance with a
  declared no-route reason from "the reference did not verify" (`(rd.verified || declared !== nothing)`, `declared`
  the `_no_exact_route` reason), the suite does not (`common.jl:413`, `@test r.verified`); on the first kind that
  declares a reason the suite reads red where the note's section 1 item 5 says named and the triage says green.
- Claim: today every entry's precisions equal its declaration's (`out/rv_set_audit.out`, (3); the one "DIFFERS" line
  is the Float64 inside row of the Float32-only face declaration, which carries it merged with two others, RV-13).
- Direction: derive the precisions from the inside row's declaration (`_declared_in` in each T) and drop the
  hand-listed rows.

### RV-12 (Note): unnamed gaps in a task-managed instance's turns and in a `:cpu` row's G

- Code: `src/contracts/rounding_reader.jl:380-382` (`judged = task_managed ? [turns] : collect(1:turns)`; the named
  sentence names 1 turn only); :396-404 (G NOT RUN named only when `arms === :both`).
- Claim: the phase-space reset at 3 turns is judged at 3 only, and turn 2 is neither judged nor named; the two case L
  rows (`arms = :cpu`) carry no sentence saying G did not run (the suite prints their count once).
- Direction: name every unjudged turn and the `:cpu` rows' G in the instance's own named list.

### RV-13 (Note): `_merge_declared` bounds a coordinate by a cause that does not act on it

- Code: `src/track/Track.jl:1447-1456` (the union of the coordinates, the larger bound in each precision).
- Claim: `backlog: sbend faces 0.1 with tilt 0.3` in Float64 reads "declared: a transverse translation above 0.1 mm;
  and a misaligned curved element ...; and a faced curved body in a rolled frame, Float32", its y bounded at 8192 by
  the merge although the translation's own bound is 4096 and the misaligned curved element does not bound y; it reads
  17.3 ulps (RV-4). Documented ("the larger bounds and both rows"); the merged text names a Float32-only regime on a
  Float64 instance.
- Direction: merge per coordinate (each coordinate the larger of the bounds of the causes that name it).

## Checked and found sound

- **The large-step warning (U6, U7) on every compile route** (`probes/rv_warn.jl`, `out/rv_warn.out`): an order-2
  SBend of 1.5 rad in one step warns once per logger with the remedy nst 2 through `compile_runtime`, a recompile (memo
  hit), a `TrackingTask` of a tuple executed one turn, a `:line` spec executed one turn, the Float32 build, the 256-bit
  reference's build, a knob recompile (the angle a knob, set then compiled) and a MAD-X translation (`translate_madx`,
  nst 1). Its only call site is `LatticeMagnet(spec, method)` (`src/elements/lattice_magnets.jl:3645-3649`, right after
  `_lattice_magnet`); the two other `LatticeMagnet` constructions are the warning's own rebuild (:3448) and
  `_lattice_magnet` (:3636). The verdict memo under concurrency: 48 magnets (22 warned) compiled on eight tasks agree with the serial verdicts, 48 entries. The remedy's
  cost: 384 fresh compiles (order 2 and 4, nst 1 to 8, 0.4 to 1.4 rad, k1 -3 to 1, K0 at h and 0.1 % off), 99 warned,
  none without a remedy up to 64, median 533 us (the slowest, 0.37 to 0.96 s, lead with the first order-2 and order-4 mismatched multipoles, the first
  compiles of their types in the process);
  200 distinct warned magnets compiled cold in 0.26 s (1.3 ms each, U7's 3 ms for a remedy of nst 10 the larger). Out
  of scope by reading: a curved magnet whose kick has no dipole has no `:exact` twin that differs from it (the twin is
  `b0 + K0`, zero); a straight frame with a dipole leaves the frame in both models when repeated alone (C3o's twin would
  lose the probe too).
- **UF's faces** (code re-walk): `_bend_strength` (b0 + kn[1]) is read by every face and hard-edge dipole fringe of
  `_entrance` and `_exit` (`_face_c`, `_fringe_dipole_exact`, `_fringe_dipole_sad`, `_fringe_dipole_sad_soft`,
  `_wedge_after_rot`, `_wedge_before_rot`), by `_face_pair_is_identity` and `_sad_soft_edge_unmeasured`; `RBendSpec`
  and the MAD-X translator compile the same `LatticeMagnet`. The one open sibling is UF's own surprise 2 (the multipole
  fringe without the bend fringe sums kn[1] without b0), already in the ledger.
- **The widening through T on the set** (`out/rv_widen.out`, (1)): all 270 spec instances of the Float32 set, every
  float of the reference's spec at any depth (nested specs, line entries and overrides, rules, struct fields) a Float32
  value.
- **The declared instances at N = 2000, both arms, both precisions** (`out/rv_reread_f64_n2000.out`, 56 instances, 5.65
  min; `out/rv_reread_f32_n2000.out`, 38 instances, 4.36 min): no violation, every distance and CPU-CUDA difference
  within its declared bound; every bound but RV-3's two equal to the rule's when a declaration's merged instances are
  counted (`out/rv_bounds.out`). The witnesses at N = 400 in Float64
  (`out/suite_rounding_float64.out`): quarter turn 89.1, many steps 6.06, skew 4.12, misaligned curved 14.4, patch
  2.64, pitched frame 13.9, solenoid 3.1, near round 1.03 (RV-3), translation 9.32, damping 1.42; every outside row
  outside, every row open. Float32 (`out/suite_rounding_float32.out`): quarter turn 84.2, many steps 10.3, skew 3.05,
  faced rolled frame 2.07, misaligned curved 18.2, patch 2.51, pitched frame 18.3, solenoid 2.4, translation 10.6,
  damping 1.19.
- **The line-member rule** (RV-7's probe): as section 1 item 5 states, in both precisions.
- **The reader's thread-count invariance** (`probes/rv_threads.jl` at one and four threads, `out/rv_threads_1.out`,
  `out/rv_threads_4.out`): on 13 instances per precision (the radiation element's class point and its two map rows,
  `rf modulated`, `crab modulated`, the particle tunes, the Gaussian strong beam's class point and the elliptic beam,
  the phase-space reset, the composed line, a lattice cell, case L at 8 cells, and the skew-content body read with its
  witness envX), the hash of every number the reader returns (per turn and coordinate: the element-boundary scale, P,
  C_A, the CPU arm's distance from exact, envX) is the same at one thread and at four, 26 of 26 (`diff` empty); the
  witness ratios equal (4.12221 / 3.04959). This covers the scale hook's per-op reduction, the draw seam's scope over
  the worker tasks and the 256-bit runs under `_with_exact_reference`; the suite's own 1-versus-4-worker check of the
  hook did not run on this tree (RV-1).
- **The reader's CUDA arm runs on the device** (`probes/rv_cuda_arm.jl`, `out/rv_cuda_arm_Float64.out`,
  `out/rv_cuda_arm_Float32.out`): G compares the arms without asserting what the CUDA arm's run recorded, so each of
  the 272 `arms = :both` rows per precision was run one turn on 16 particles as the reader runs it, inside an
  execution audit: 271 per precision record a device launch (`:cuda_fused_launch` or `:cuda_weak_strong_launch`) and
  no CPU plan; the one other is the phase-space reset, which the probe's single turn cannot run (the class protocol
  needs two), not a host fallback.
- **Every instance of the set routes and verifies** on this tree in Float64 (the judge testset's 1096 checks, each
  instance's `r.verified` among them) and in Float32 (1096 of 1096), CUDA active, 400 particles, every instance at its
  turns; the suite's only NAMED sentence in either precision is the phase-space reset's.

## U1b (reviewed on `main` `532849c` after it landed: `f431b28`, `67a8532`, the record commits, the coordinator's `f57d577`)

Read: the removal (`src/track/Track.jl`, `src/contracts/Contracts.jl`, the 20 element files), the removal tripwire
(`test/suite/core.jl`), the contract's G (`_rounding_g`, `_contract_rounding_verdict!`), the label filter
(`_rounding_instances(T; labels)`), the re-pointed tests (`elements_tracking.jl`'s pole-face pair, `cuda.jl`'s G on
runs, the moved route and widening testsets), `validation/tracking_backend_consistency.jl`'s G handling,
`validation/lattice_cells.jl`. Run: `probes/rv_u1b.jl` (`out/rv_u1b.out`), both rounding files on the rebased tree
(`out/main_suite_rounding_float64.out`, `out/main_suite_rounding_float32.out`, tree `c93ca78` = `532849c` plus this
directory): `rounding_float64.jl` ok, 19.0 min, 8 units, 1775 passes, no exactly-once violation (the set 15m54s, the
declarations 53 of 53, the moved widening 7 in 4.7 s, the moved route tripwire 550 in 5.1 s, the label filter 16 in
7.2 s, the reader's constants 31, its red witnesses 21 in 45.8 s, the coverage tripwire 1 in 1m13s);
`rounding_float32.jl` ok, 17.1 min, 5 units, 1725 passes, no exactly-once violation; `core.jl` ok beside each (4.9 min,
26 units, 406 passes). The near-round witness still reads 1.03 (RV-3).

### RV-15 (Minor): six drawing rows of the set are not the same instance from one build to the next; the label filter's "each exactly as the whole set builds it" does not hold for five of them

- Code: `src/contracts/rounding_reader.jl:873` (`fresh_id() = _unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)`,
  `rf modulated` and `crab modulated`); the radiation rows' `LumpedRadSpec` (stream auto-assigned at construction);
  `_rounding_instances(T; labels)` (U1b's `67a8532`: "each row exactly as the whole set builds it").
- Claim: two whole builds of the set in one process differ in the compiled lines' keys (`_line_key`, which holds a
  rule's or element's stream id) on six rows per precision: `rf modulated`, `crab modulated`, `radiation exciting`,
  `radiation exciting in maps`, `radiation damping in maps`, `radiation neither` (268 of 274 equal); built alone
  through `labels=` and in the whole set, five of them differ (the class point of the radiation element, the crab
  cavity's example and the particle tunes are equal). Where the row draws (the white-noise rules, the radiation
  excitation), the instance's random kicks are another realisation in each build, so a row's numbers depend on what
  the process built before it (U1b's own check of the set by value compared two fresh processes, where the counter
  starts equal). The reader's verdict on a build is self-consistent (its arms and reference share the build); the
  triage's quick set holds none of these rows.
- Reproduction: `probes/rv_u1b.jl`, `out/rv_u1b.out`, part (1).
- Direction: give each drawing row a fixed stream id (a constant per label, claimed or unheld by construction), so a
  row is one instance in every build and the label filter's claim holds; a test comparing two whole builds' keys in
  one process.

### RV-16 (Note): the backend script's per-instance arm accepts any NOT JUDGED reason

- Code: `validation/tracking_backend_consistency.jl:419-449` (the per-instance arm collects `not_judged` and prints it,
  passing), against :135-146 (`_line_arm_g`, which errors unless the reason is a declared member).
- Claim: an instance whose G comes back NOT JUDGED for another reason the contract names ("no particle is finite on both
  arms", a beam in another precision, above a declared op's turns) passes the script, named; U1b's run reads 0 NOT
  JUDGED on 272 + 272, so nothing passes that way today.
- Direction: the per-instance arm accepts the reasons the instance set can give (a declared member) and errors on the
  rest, as the line arm does.

### RV-17 (Note): G has two implementations

- Code: `src/contracts/rounding_reader.jl` (`_rounding_read`'s G, lines 455-477 on `283465a`, the element-boundary
  scale) and `_rounding_g` (the contract's, the input-and-last-turn scale), whose docstring calls itself "the one
  implementation of G on a caller's runs".
- Claim: both implement the same rule (the declared bound on the coordinates it bounds, a member bounding CPU against
  CUDA NOT JUDGED, lazy envT, a particle lost on one backend), each with its own text and its own member search; a
  change to one (a NOT JUDGED reason, the member rule) does not reach the other. Both read as specified here
  (`out/rv_u1b.out` (2), (3); the suite's red witness for the reader's).
- Direction: the reader calls `_rounding_g` at each judged turn with its scale passed in.

### Carried over to `main` after U1b

- RV-1: fixed (`f57d577`).
- RV-8: U1b's literal rows keep the ten marker rows per precision (`marker x_offset` ... `marker at x_offset 1 cm`,
  `src/contracts/rounding_reader.jl` near line 1090 on `main`), each the bare marker; the pitched-frame declaration's
  upper edge still has no magnet row.
- RV-14: the rows' turns are still derived (`_rounding_add!` unchanged); the survival-edge row is now itself derived
  (`survival_edge_k1()`, a bisection of `_lattice_survives` just beyond 0.25 at 3 turns).
- RV-2, RV-3, RV-4, RV-5, RV-6, RV-7, RV-9 to RV-13: the code they cite is unchanged by U1b.

### U1b: checked and found sound

- The contract's G on CPU against CUDA, 2000 particles (`out/rv_u1b.out` (2)): a quadrupole judged within G (Float64
  and a Float32 beam); the quarter-turn bend alone judged within G and its declared class at 3 turns, NOT JUDGED above
  its declared turns at 4 (named with the class and its row); a line holding it NOT JUDGED, naming the member; a line
  holding a near-round beam (an exact-only declaration) judged; the metrics `:rounding_judged`, `:rounding_note`,
  `:rounding_summary`, `:rounding_turns`, `:rounding_violations` or `:rounding_diagnostic`. On synthetic arms
  (`_rounding_g`, (3)): a drift's CUDA px moved 400 ulps red ("exceeds 32 x max(envT 1.0, 1) = 32.0"); the quarter-turn
  bend's CUDA x moved 1000 ulps within its declared 32768. The contract's envT members are tracked as its CPU arm is
  (`TrackingTask(contract.line; policy=...)`, the contract's seed and method).
- The removal: no live document outside `docs/history/`, `docs/todo.md` and the two design notes' adopted text names a
  removed symbol (grep); the two readers that used a default index the new keys without one
  (`tracking_backend_consistency.jl:137-138`, :419-421; `lattice_cells.jl:250-258`); the CUDA split's own beam check
  (`_cuda_split_point_beam_holds`) is the old point's (exactly 10000 particles, bitwise the point beam, a measured
  precision); the removal tripwire is non-vacuous (`nfiles > 300`, five synthetic hits, one synthetic pass) and covers
  comments.
- The re-pointed pole-face pair testset is stronger than the class bound it replaced (the pair forced back in matches
  to 1e-60 in 256 bits over a grid of at least 100 magnets, and X and the untouched check on the pair's drift).

## Not covered

- U1b's `only=` files other than the two rounding files, its validation scripts, `cuda_validation.jl`: taken from its
  report, not re-run.
- The validation scripts (`tracking_backend_consistency.jl`, `rounding_triage.jl`, `lattice_magnet_fingerprint.jl`):
  not run; U1c's triage and fingerprint read, not re-run.
- Every suite file but the two rounding files (on `283465a` and on the rebased tree) and `elements_tracking.jl` (on
  `283465a`, plus its unrun units extracted).
- U6's and U7's grids (their silent-loss and false-alarm counts taken as recorded); the rings.
- U2's 256-bit w(z) accuracy (taken from `validation/faddeeva_bigfloat.jl`'s record); U3's w(z) and U5's
  coefficients beyond what the declared instances read.
- Device IR, CUDA timing, and the GPU at all beyond the CUDA arms of the reader and the contract (shared with U1b's
  and other units' processes).
- A deadlock reproduction for RV-10; a category C witness for RV-7.
