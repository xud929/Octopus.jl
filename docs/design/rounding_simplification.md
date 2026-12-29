# The rounding policy's simplification batch: one rule for every instance, a 256-bit check per kind

> **Gaussian follow-up, 2026-12-29.** The [standard field repair](../history/audit_gaussian_standard_2026_12_29.md)
> retires the two Gaussian exceptions described below. Their guards and
> absolute ceilings remain in force alongside the ordinary checks.

> **Status: approved (2026-12-11: every default of section 12's fifteen questions, the owner's answers at the interview of the batch's first session, [`../HANDOFF.md`](../HANDOFF.md) section 8); proposed the same day by the simplification note's session ([record](../history/simplification_note_2026_12_11.md)).**
> **As landed:** by the batch's units, in four sessions: the first (2026-12-11; [record](../history/simplification_batch_s1_2026_12_11.md)) UF (the faces' b0 + kn[1], section 8), U0 (the census), U2 (the 256-bit routes, section 3), U6 (the warning's survival criterion, section 7); the second (2026-12-12; evidence `../history/simplification_batch_s2_2026_12_11_evidence/`) U1a (the reader of section 1, the declared classes of section 4.1, the instance set of section 2, the two suite files), U1b (the removal of section 4.3, the contract's G and its `:rounding_*` metrics, the backend scripts), U1c (the triage and the fingerprint harness on the reader, the documents of section 9), U3 (the strong beam's Float64 algorithm, section 4.2), U5 (the pre-existing items of section 6 and the owner's answers 1 and 4 of the second session), U7 (the warning at order 2); the third (2026-12-12; [record](../history/simplification_batch_s3_2026_12_12.md)) the first review pass's fixes and the owner's answers 1 and 4 of that session: F1 (section 1 item 3's verification nudges each input coordinate alone at two step sizes and tests the response's scaling, so a data path narrowed in code is red; the element-boundary scale over the particles the reference keeps; G through `_rounding_g` alone; losses attributed to an aperture only), F2 (section 4.1's and 4.2's bounds re-derived by the census's rule on the integrated tree: the near-round strong beam's exact bound 1024, not 8192; the declared bounds kept per cause and per coordinate; its guards moved to measured onsets, then returned by F7 to the base's edges where the second review pass found a B just beyond them, the Float32 many-steps edge at 20 steps), F3 (section 3's widening through T reaches `SpectralNoise` tables, synthesised in T and widened, and knob expressions, with a tripwire on the spec), F4 (section 2's rows' turns pinned, the drawing rows' stream ids fixed), F5 (section 7's C3o reads a probe lost beyond 0.1 m for both models, not 1 m), F6 (section 4.2's Float32 strong beam: a Float32-accurate w(z) in Float32 arithmetic on both backends, not the Float64 evaluation); the fourth (2026-12-13; [record](../history/simplification_batch_s4_2026_12_13.md)) the third session's follow-ups: W (section 4.2's Float64 w(z) sized for Float64, Johnson's fraction at nu + 1 and a Maclaurin series below |z| = 1; the near-round Float64 factor re-calibrated to 8 on it, the blend row at eta 2e-4; the wide strong beam's core a declared cause of its own), D (section 4.1's declarations: survival at the turns read, on the magnet as tracked; the translation's bound scaled by envX; the pitched frame's CPU-against-CUDA bound scaled by its quantum with a floor on lines; the kicked quarter turn a documented limit; the Float32 face cause removed), S (section 2's moved pins reported, not thrown; the solenoid's pi band for nst 1 too, its bound split on |ks|, a multipole solenoid at nst >= 2 a documented limit; the ForwardDiff rule's derivative), P (the pitched frame's momenta declared from a pitch sine of 2^-15, the faces' offset on z a cause of its own); after the batch, the faces' offset session (2026-12-13; [record](../history/faces_offset_horner_2026_12_13.md)): F (a misaligned frame's faces' offsets formed from small quantities, so the faces' offset cause is removed; section 4.1's misaligned curved element guarded on its frame's axes turning, extended to a misaligned beam line holding a bend, its bounds 32768 in both precisions, and a pitched curved frame's px a cause of its own at 65536), H (the Float64 w(z) as one Horner loop measured, not adopted: slower on the all-series wide beam). The sections below are the design as approved, not rewritten; where the landed code departs from a number here (k = 16 from the census, the declared list, its guards and its bounds, the loss rule), the code and the units' records hold it.
> A design note for a later batch; nothing here changes code. It rests on decisions it quotes and does not reopen:
> - **The policy, adopted 2026-12-08** ([`rounding_policy.md`](rounding_policy.md), status block and sections 6, 7):
>   "CPU against CUDA within 32 x max(envT, 1)", per precision and turn count, "envT measured by the reader on the
>   same beam (eight perturbed CPU runs)"; "each backend within C_A = 64 x max(envX, 1) of the 256-bit result" (the
>   status block), "wherever a 256-bit route exists" (section 6); X_C = 1024, beyond it category C, judged by its
>   observables at three times the seed-to-seed spread; the A-category per-element bounds go, "replaced by the
>   generic CPU-CUDA rule and an exact-reference check per kind; per-element classes kept only for the B items until
>   their formulas are rewritten and for the strong beam's algorithm class; the CPU stays bitwise for refactors and
>   thread counts (that is a determinism claim, not a rounding one); no CUDA bitwise claim across kernel shapes".
> - **The owner's answers of 2026-12-08** (`../todo.md`, row "The rounding policy's simplification batch"): (3) the
>   rule above; (5) "case L's accumulation (78 / 154 against 66 / 106 at 3 turns, 243 element passes) gets no scaling
>   rule now: this batch's note derives a rule per element pass from two measured line lengths"; (8) "the elliptic
>   strong beam keeps its two-Faddeeva algorithm class until the 256-bit route exists, then one algorithm or two is
>   decided here with each algorithm's distance from exact in hand, together with the BBSCL tabulated-Faddeeva row".
> - **The owner's answers of 2026-12-11** (`../HANDOFF.md`, section 8): (1) the large-step warning's trigger is "a
>   survival criterion with its grid (not q) ... judged against the `:exact` twin"; (2) the faces and the dipole fringe
>   read "b0 + kn[1] (PTC's total `bn(1)`), confirmed against PTC's source before it lands, the `:exact` and
>   `:drift_kick` twins then equal"; (3) "all three in: the `:exact` body's class off the curvature with a gradient
>   (Major), the class point of strong long magnets, and a survival check in both planes for every lattice-magnet
>   class"; (4) the formation's residual cost accepted.
> - **Standing rules:** `AGENTS.md`'s invariants; the owner's decision 6 of 2026-12-05 (a replaced spelling is
>   removed and refused by name); `AGENTS.md` gets no rounding text (declined 2026-12-08, `../experiences.md`,
>   "Standing decisions").
>
> Section 12 holds the questions for the owner, each with a recommended default, and the engineering defaults taken.

Evidence: the session's probes, each output beside its probe, in
[`../history/simplification_note_2026_12_11_evidence/`](../history/simplification_note_2026_12_11_evidence/), cited
below as `N/<file>`, `M/<file>` and `R/<file>`, short for `.../probes/N/<file>` and so on. `N/` holds this note's
(`census_634d7d3.jl`, `warn_candidates.jl`, `warn_cost_pinned.jl`, `preexisting.jl`, `margins.jl`, `line_scale.jl`, and
the readers of recorded data `twins_join.py`, `triage_b_ratios.py`, `caseL_causal_scale.jl`, `m5_declared_cost.py`;
CPU). `M/` holds the session's measuring unit's (the 256-bit routes, case L's accumulation, the gate cost; CPU and CUDA
on an RTX 4500 Ada): its routes are probe-only methods installed by name (`M/m_common.jl`), nothing under `src/`
changed. `R/` holds the independent reviewer's (the lens rows in both metrics, the strong beams across eta, case L
sliced and at order 4, the CUDA compile of long lines, the Faddeeva and PSD routes' second checks). The units' and the
review's reports are in the evidence's `reports/`. All on tree `634d7d3`, Julia 1.12.4. "The triage" is
`validation/rounding_triage.jl` and its run of 2026-12-08 ([record](../history/rounding_triage_2026_12_08.md), tree
`26f55db`); "the gate of `634d7d3`" is the full gate the last session ran on that tree before its push (excerpt
`N/gate_634d7d3.excerpt.out`).

## 1. What a reader judges after the batch

One reader, for every instance (a spec, a line, a compiled op), precision T (Float64 or Float32), turn count t, beam
and RNG state, from one run of each arm on the same inputs. Nothing about the beam, the turns or the RNG state is a
precondition any more: the envelope is measured on the reader's own run, so the measurement-point machinery of plan
steps 6 and 7 (judged only at or below a class's turns, at a measured particle count, at the point's seed) goes,
except the turns of the declared classes (section 4.1).

1. **Determinism (unchanged).** The CPU arm twice, bitwise in every coordinate; the suite's thread-count checks.
2. **G, the generic rule.** For each coordinate c: `cc_c <= 32 x max(envT_c, 1)`, where `cc_c` is the CPU against CUDA
   difference over the particles finite on both (`_cross_backend_agreement`, given the scale below) and `envT_c` the
   largest such distance of eight perturbed CPU runs from the unperturbed one (each input coordinate of each particle
   moved to its next or previous float in T, a fixed seed per member). No kind declares a coordinate bitwise (item 4
   derives the untouched ones). A particle lost on one backend only is a violation, as today. **Lazy:** envT is run
   only where some `cc_c > 32`, since the rule holds for any envT below that.
3. **X, the exact check, wherever a 256-bit route exists (section 3).** Each arm's distance `d_c` from a CPU run of the
   same instance in 256-bit BigFloat: `d_c <= C_A(P) x max(envX_c, 1)`, envX the eight members tracked in 256 bits
   against that run, `C_A(P) = max(64, 16 sqrt(P))` for P element passes (the instance's element specs times t: 64 up to
   16 passes, so for a single element up to 16 turns; k = 16 is what the lines measured support, section 5). **Lazy:**
   envX is run only where `d_c > C_A(P)`. A coordinate with `envX_c > X_C = 1024` is category C: not judged in ulps,
   named. A coordinate failing X with `envX_c <= X_C` is a design signal (B): red, unless the instance lies in a
   declared class (section 4), whose own two bounds replace G's and X's on the coordinates it bounds, at or below its
   declared turns (above them the instance is NOT JUDGED, named). **The reference** is the T instance with every
   parameter (the spec's literals, a rule's parameters, a table's entries) rounded to T and then widened exactly, on the
   input widened exactly; the rounding of the parameters to T (a Float64 literal against its Float32 value) is a
   separate effect the triage reports and no reader judges (section 3). It counts only when verified to have run in 256
   bits: the triage's three checks (every float leaf of the compiled line a BigFloat; a 2^-180 relative nudge of the
   inputs moving the output by less than 2^-100; a 512-bit run agreeing on 16 particles;
   `validation/rounding_triage.jl:52-58`, `verify_reference!` at :630) move into `src/` with the reader, and a failed
   verification is red by name (a narrowed data path), never a skipped check.
4. **Untouched coordinates, derived from the exact map.** A coordinate the 256-bit reference returns bitwise equal to
   its widened input, for every particle alive at a judged turn, is one the physics leaves alone; each arm must return
   it bitwise equal to its input there, red by name otherwise. This keeps the structural claim today's classes make
   where they declare a coordinate bitwise (a drift's momenta, a thin kick's positions, a pure dipole's py and pz)
   without a per-kind table: a new kind declares nothing, and a kind that starts moving a coordinate is judged there by
   G and X. It catches what G passes (a CUDA kernel moving such a coordinate by less than 32 ulps) and what X reads only
   beyond C_A (a round trip such as `x + dx - dx` on it). It runs where X runs (named NOT RUN with X elsewhere), and
   on a declared instance too, on every coordinate its declaration does not bound (the reference runs there anyway,
   and today's lattice-magnet declarations keep pz untouched, the quarter turn and the drift-kick regimes included,
   `lattice_magnets.jl:2760-2911`; review lead R-10); the contract, judging G only, does not run it.
5. **Named, never passed:** an instance with no route (X and item 4 not run, its declared reason printed); a C
   coordinate; a beam with no survivor; a turn count the class protocol refuses (today `phase_space_reset` at 1 turn,
   whose reset `_cross_backend_track!` measures by mutate and restore); a line holding a member of a declared class:
   X not judged, the member and its `todo.md` row named, and G judged unless the member's declaration bounds CPU
   against CUDA in that precision, in which case G is NOT JUDGED and named the same way. A member's CPU-CUDA difference
   reaches the line's end through the rest of the line, which no member's bound states, and a line-level bound is what
   the batch removes (section 5). The rule holds in the suite and in the contract alike, whose metrics name the member.
   Until unit U3 lands it names, in Float64, the two `cuda.jl` strong-beam lines (G 36 and 75 times envT,
   `M/m1_table.md`), the backend script's composed line (it holds the 110 x 12 um elliptic beam,
   `_cross_backend_composed_line`, `Contracts.jl:2556ff`) and any user's line holding an elliptic strong beam; and, in
   whichever precisions their declaration bounds CPU against CUDA (the census's; the triage read 1181 times envT at 1
   turn and 5225 at 10), any line holding a quarter- or half-turn bend, U3 or not (review lead R2P-2). So that the CUDA
   arm keeps a composed-line G check meanwhile, the backend script runs beside the composed line, in Float64, its twin
   without the strong beam (the beam judged on its own row by its declaration), until U3 lands.

**The metric.** Every distance is in ulps, in T, of the coordinate's scale `S_c(t)`: the largest |c| of the 256-bit
reference over the beam's particles at the input and at every element boundary up to turn t (for a single element, its
turn ends). Today's metric, the scale at turn t alone, reads two things that are not rounding. One is a dip, where a
mismatched beam's extent in c is small at the point of observation: case L's per-pass fit scatters by a factor 9 to 26
in it and by 1.9 to 4.5 in a turn-end steady scale (`M/m4_fit_literal.out`, `M/m4_post_literal.out`,
`M/m4_post_f32params.out`), and R1-1's 840 ulps are 3.3 in the latter (section 2). The other is a line ending far below
what it passes through, every element rounding at the larger scale inside: R1-7's py, 400 times below its value between
the two lenses; case L with order-4 or sliced magnets, whose dispersion takes x to 3.2e-3 inside the line against about
1e-4 at the turn's end, red under a turn-end scale (16 cells, nst 8, order 4: x 594 ulps; review lead R-4,
`R/r_caseL_unchosen.out`) and 69 ulps at worst in the element-boundary scale (`N/line_scale.out`). The scale is causal,
and the reference records it as a maximum per element exit inside its own run, a hook run for the 256-bit arm only (a
second pass tracking each element as a task of its own is not the line's run and drifts in z where the line holds an
RF cavity, `N/line_scale_first_attempt.out`, so `N/line_scale.jl` takes it only for the scale). The hook belongs in the
CPU route's elementwise plan, op by op over the batch (`src/track/phase6d_track.jl:277-297`; a spec is one runtime
op, `R/r2_ops_of_specs.out`, so an element exit is a spec's), which the reference must take and the reader asserts
from the plan the run records (`:cpu_tracking_plan`, strategy `:elementwise`); the scalar plan (`_HostLineMap`,
:355-372) fuses the ops per particle and has no element exit. Its per-op reduction runs on the route's worker threads,
a concurrency surface (the matrix's row: the `Core.Box` tripwire, thread-count invariance at four threads; review lead
R2P-8). The
suite's reader tracks turn by turn with a snapshot at each turn (the triage's T4 protocol), so its 1-turn judgement is
the same runs' first snapshot, not a second run. G uses the same scale where a reference runs; the contract, with no
256-bit run, takes the larger of its input's and its last turn's (the triage's io scale): G's verdict barely depends on
the scale, cc and envT being counted in the same unit. X needs the precision passed explicitly, since
`_cross_backend_agreement` promotes to the wider type (a BigFloat reference would count BigFloat ulps): the triage's
`distance` (`rounding_triage.jl:324`, difference formed in BigFloat, divided by `eps(T(scale))`) is the form to move,
the scale passed in. The members are the triage's `perturbed` (`rounding_triage.jl:246`), one function in `src/` for
every reader. The constants 32, 64, 16, 1024 and 8 members live in one place (`src/track/Track.jl`, citing the policy);
the triage reads them from Octopus, where it copies 64 and 1024 today (`rounding_triage.jl:201-203`).

**Where each runs:**

| reader | instances | particles, turns | G | X |
|---|---|---|---|---|
| the suite's rounding testsets (CUDA active; section 10 moves them to two workers of their own, one per precision) | the instance set (section 2), both precisions | 400 (section 10); 1 and the instance's turns, as snapshots of one run; every turn up to them for a declared class | yes, but not on the `:cpu` rows | both arms (the CPU arm alone on the `:cpu` rows), and item 4 |
| the CUDA arm's `validation/tracking_backend_consistency.jl` | every instance but the `:cpu` rows, both precisions, and its composed line (in Float64 until U3, beside it, its twin without the strong beam) | the gate's 2000 (`OCTOPUS_CONTRACT_N=gate`), the instance's turns | yes, through the contract | no (the suite's) |
| `ElementTrackingBackendConsistencyContract` | the caller's line, CPU against CUDA | the caller's beam, turns, seed | yes, envT measured by the contract | no: a user's line needs no 256-bit build; the metrics say so |
| `validation/lattice_cells.jl` | the six cells | the contract's | through the contract | no |
| `validation/rounding_triage.jl` (study; quick mode in the CUDA arm) | full mode: the instance set, the `:cpu` rows on both arms (case L's CUDA compile part of the study's cost); quick mode: its named set (`QUICK_SET`, `rounding_triage.jl:463`), which holds no `:cpu` row | its own | yes | yes, with T1 to T4, and the parameters' rounding (section 3) |

**What a violation prints** (the forms, with every number):
- G: `<label> [Float64, 3 turns, 2000 particles]: CPU against CUDA px 412 ulps of its scale exceeds 32 x max(envT
  3.1, 1) = 99.2 (envT: 8 CPU runs, inputs moved one ulp)`.
- X: `<label> [...]: CUDA px 812 ulps of its scale from the 256-bit result exceeds C_A(3) x max(envX 1.04, 1) = 66.6:
  a design signal (category B): rewrite the formula from small quantities, or declare its class with its todo.md row`.
- Untouched: `<label> [...]: CUDA moved pz, which the exact map leaves untouched (3 particles, at most 1 ulp of its
  scale)`.
- C: `<label> [...]: px's exact map is sensitive (envX 2048 > X_C = 1024): category C, judged by its observables, NOT
  JUDGED in ulps`.
- Declared: `<label> [...]: x 9120 ulps from exact, within its declared class's 65536 ("<todo.md row title>")`.
- No route: `<label> [...]: exact check NOT RUN: no 256-bit route (<the declared reason>)`.

## 2. The instance set

The set the gate judges, built from two sources, each with a tripwire:

- **Every registered kind's class point**, `_example_measurement_point(kind)` over `ELEMENT_META_BY_KIND` (35 kinds),
  a stored kernel inside its owner as one slice, as the class testset does today
  (`test/suite/elements_tracking.jl:4676-4680`), and for the 15 kinds whose point is frozen (`_FROZEN_EXAMPLE_POINTS`)
  the registry's own example as well, as the triage measures it (its "new example" rows; the two strong beams' are
  instances of the Float64 algorithm class, section 4.2). Tripwire (kept): the kinds are read off the registry.
- **The instance table**, today's regime table `_cross_backend_regime_instances(T)`
  (`src/contracts/Contracts.jl:2081-2542`) renamed `_rounding_instances(T)`, each row `(label, element, turns)`. It
  holds 194 rows per precision today (`N/census_634d7d3.out`): 81 tagged with one of 28 edges, 11 with a `line_bound`,
  2 `:not_measured`. The triage's 22 backlog rows (`rounding_triage.jl:424-457`) join it under the rule below. After
  the batch:
  - **the row rule** (review lead R-16): a row stays where it reaches a kernel branch, option or range no other row
    reaches ("a bound measured where a feature is inactive bounds nothing about the feature", `../experiences.md`), and
    where a parameter range reads within a factor 2 of its bound. G misses B's that live in a parameter range on a
    branch other rows already reach (plan step 8's FX-KR, the soft quadrupole fringe's cancellation, 16290 to 50770 ulps
    from exact, `../history/gpu_segments_2026_12_08.md`, lines 137-139; the strong beam near round, which G passes at
    9.0 times envT at most, section 4.2; R2-14's, which G passes at 6.0, read A in the new metric on the six re-read,
    section 6.1), and the contract judges G only, so the set's rows are the whole of X's reach. The census reads every
    row against its bound: each declared class keeps a row inside its guard and one outside, each edge whose outside row
    reads within a factor 2 of its bound keeps its inside row too, and the other edges' pairs collapse to the outside
    row (the edge tags go): between 141 rows (every pair collapsed, 194 - 81 + 28) and 194 before the additions;
  - the `line_bound` field goes: its 11 rows (the misaligned line, the six lattice cells, `cuda.jl`'s three
    strong-beam lines, the backend script's composed line) are judged directly (section 5);
  - the two `:not_measured` lens rows (review leads R1-1, R1-7 of plan step 7), which the policy's item 7 reads as
    cancellations of the LINE, not of a formula, and leaves NOT JUDGED, become ordinary rows and the metric's witnesses:
    today's metric puts both arms 370 to 840 ulps from exact (`R/r_metric_witnesses.out`), the new one 1.0 to 3.6 on the
    CPU arm in both precisions (`N/line_scale.out`; the CUDA arm in the new scale not run). R1-1's were the dip of x's
    scale, 3.2e-7 at turn 1 against the input's 1e-4, which the turn-end steady scale already removes; R1-7's are py
    ending some 400 times below the value it passes through between the two lenses, which only the element-boundary
    scale of section 1 sees. So item 7 closes: a line's composition is judged in the scale it passes through, and no
    category of line cancellation is needed (review lead R-1). X's red witnesses are the declared classes' inside
    instances instead (each declaration's tripwire, section 4.1) and a synthetic pair;
  - an `arms` field, `:both` by default and `:cpu` for a row X judges on the CPU arm alone (case L, whose CUDA
    compile is minutes, section 10); the CUDA arm's script skips `:cpu` rows;
  - added, by the row rule: R2-14's `:exact` twins at the ranges the census reads within a factor 2 of the bound
    (section 6.1), the strong long magnets at one pass (section 6.2), the faces' twins with b0 and kn[1] (section 8),
    the strong beam across eta (near round at eta 0.005, 0.02, 0.05, 0.1 and 0.2, an elliptic beam at 0.8 and a flat
    one: no row lies between eta 0.01 and 0.98 today, review lead R-2; section 4.2), case L at 8 and 32 cells (`:cpu`,
    section 5), the new Float32 drift-kick finding (section 6.4), and the fingerprint's `sbend_misaligned` member where
    no row reaches its point (section 4.1).
- **The turns of an instance** are the table's (3 unless stated); the survival tripwire (section 6.3) holds every
  instance's beam alive on the CPU over its turns, so a dying instance is a red row of the table, not a rounding
  result.
- **Coverage tripwires, derived both ways:** every concrete Octopus `AbstractTrackOp` (`_concrete_octopus_subtypes`,
  today's "every runtime type declares, no default", `elements_tracking.jl:4484-4517`) appears in the compiled line
  of at least one instance; every declared class is reached by an instance inside it and one outside it (today's
  parser tripwires on regime literals and edges, `elements_tracking.jl:5165-5309` and :5557, kept for the
  declarations only); every declared no-route type is reached and its BigFloat build does fail (section 3).
- **The edge constants:** an edge survives only as the guard of a declared class the census (section 11, unit U0)
  finds B inside it; every other `_ROUNDING_EDGE_*` goes with its rows' tags. Candidates to survive, from the B rows:
  `_ROUNDING_EDGE_QUARTER_TURN`, `_HALF_TURN`, `_PITCH`, `_PITCH_MAX`, `_TRANSLATION`, `_TRANSLATION_MAX`,
  `_SOLENOID_STEP`, and the drift-kick edges if the census finds the drift-kick regimes B.

## 3. The 256-bit routes

A route is `_cross_backend_in_precision(spec, BigFloat)` (`Contracts.jl:2937`) built and tracked on the CPU through
the class protocol (`_cross_backend_track!`, :2020). On `634d7d3`, 230 of the triage's 266 instances have one in each
precision; unit M's strong-beam and draw seams bring it to 259 (`M/m23_inventory.out`, 16 particles, ending with the 7
rows per precision those seams leave), and its later prototypes to 266 (`M/m2_rfmod.out`, `M/m3_runtime_rows.out`,
`M/m3_particle_tunes.out`, 2000 particles). Not every one is verified: the triage's three checks pass on the 26 strong
beams (`M/m1_n2000.out`), the 4 runtime RF rows (`M/m3_runtime_rows.out`) and the 2 radiation rows (`M/m2_n2000.out`);
the references of `rf modulated`, `crab modulated`, `linear6d particle tunes` and the composed line fail the first
check (a rule parameter or a source left Float64, below), so their nudge and 512-bit checks never ran, and their
numbers in the table come from unverified references until the widening through T lands (review lead R-7). Unit U2
moves the seams into `src/`:

| family | why no route today | the seam (unit M's prototypes: `M/m_common.jl`, `M/m2_measure.jl`, `M/m3_runtime_rows.jl`, `M/m3_particle_tunes.jl`) | measured with it |
|---|---|---|---|
| the strong beams (26 instances; the 27th is the composed line below) | three refusals: `eigvals(::Symmetric{BigFloat})` in the covariance's PSD check (`strong_beam.jl:2345`, its only strong-beam reader: the kernel diagonalizes its 2x2 position block in closed form, :1725-1738, generic in T); `erfcx(::Complex{BigFloat})` behind `faddeeva_w` (`src/math/SpecialMath.jl:14`); `_near_round_conditioning_factor` refusing every type but Float32 and Float64 by name (`strong_beam.jl:1859-1862`) | the PSD check as a Cholesky of `cov + tol I` (generic; "positive definite after adding tol" is today's question, the smallest eigenvalue against `-tol`); a `faddeeva_w(::Complex{BigFloat})` method (`w_big`: a Taylor series at adaptive working precision below abs(z) = sqrt((p + 30) ln 2), 14.08 at 256 bits, the asymptotic series above; within 2^-256.1 of a 1024-bit series on 2508 points and 2^-274.4 across its switch, `M/m1_faddeeva_check.out`); BigFloat given Float64's factor 64, so the switch's outer edge is 1.3e-19 (2.3e-19: eps(BigFloat) is 2^-255; unit U2's correction, 2026-12-11) and the reference takes the exact Faddeeva difference on every instance | each arm against it: section 4.2; the triage's checks pass on all 26 (the nudge moving the output 1e-52 to 1e-55, the 512-bit run within 5e-76 of scale) |
| the drawing kinds (the radiation element's excitation in both maps, the white-noise rules: 4 instances, `rf modulated` needing the turn-table seam too) | the counter RNG refuses BigFloat by name (`_refuse_counter_draw_type`, `src/math/counter_rng.jl:489`), and the draw preflight a BigFloat line holding a drawing element (`_refuse_undrawable_counter_draws`, `src/track/phase6d_track.jl:445`) | one seam for every kind: while a reference runs, a shadow type S (the arm's T) is set, and the BigFloat methods of `octopus_normal`, `octopus_normal_pair` and `octopus_uniform01` return the draw computed in S, widened exactly; the preflight lets a BigFloat line through while S is set; outside that scope both refusals stand | 1.4 to 4.5 ulps from exact on both backends, all A (`M/m2_n2000.out`, `M/m2_rfmod.out`; verified on the radiation rows, the white-noise rows' references failing the leaf check); envX's members draw the same numbers (a draw is keyed on turn, particle and component, not on coordinates) |
| the turn-table cavity (`rf modulated`) | `TurnTable(::Vector{BigFloat})` throws at its digest (`reinterpret(UInt8, ...)`, `turn_modulated.jl:302`), and the compile's re-digest refuses a table built around it (:906-907) | the digest taken over the entries' Float64 values, exact for a table widened from Float64 or Float32, at construction and at the re-digest | 4.54 / 4.15 pz (Float64 / Float32), envX 1.02 (`M/m2_rfmod.out`; reference unverified, the leaf check) |
| the runtime RF rows (bare and surveyed, thin and thick: 4) | the regime table builds them in T from the Float64 literals and has no BigFloat build | the row's own builder called with BigFloat (`compile_runtime` of the widened spec, `_attach_survey`) | 0 to 4.94 ulps, all A (`M/m3_runtime_rows.out`) |
| `linear6d particle tunes` | `ParticleLinear6D` refuses every type but Float32 and Float64 by name (`src/elements/particle_tunes.jl:376`) | BigFloat allowed in that one check | 5.71 / 4.89 ulps, CPU against CUDA 0 (`M/m3_particle_tunes.out`; reference unverified, the leaf check) |
| the backend-consistency script's composed line | every refusal above | every seam together | CPU 53.6 / 50.2, CUDA 152 / 55.1 ulps, 0.29 to 0.75 of C_A max(envX, 1) (envX 5.46), A; reference unverified, the leaf check |

- **Floors of the strong beam's reference** (`../experiences.md`, "as exact as the series inside the kernel"): the round
  Gaussian's 7-term Hessian series below u = 0.01 (`strong_beam.jl:1811`) is Float64-grade in BigFloat (2.5e-19
  relative, below 0.002 ulps of a Float64 coordinate), and `SQRTPI`, `SQRT2` (`src/constants/Constants.jl:29`, :32) are
  Float64 literals: shared by the Float64 arms and the reference, while a Float32 arm rounds them to T (`T(SQRT2)`,
  `T(SQRTPI)`, `strong_beam.jl:2115`, :2118) and the reference widens the Float64 values, at most about half an ulp of
  the kick, a code constant the widening through T does not reach. The 512-bit check cannot see a series both runs
  share, so the route's docstring names these; the near-round and near-axis series are unreached in 256 bits (eta
  above 1.3e-19; 2.3e-19 by unit U2's correction).
- **The widening through T** (unit M's finding). A Float32 instance keeps the spec's Float64 literals
  (`_with_numeric_type`), and its widening today keeps them too: the reference runs the literal problem and the arm the
  Float32 one (`DriftSpec(L = 0.35)`: 1.7e-8 apart; an RF cavity's compiled strength, k, beta0 and gamma0 1e-8 to 7e-8
  relative; `M/m3_runtime_rows.out`), so the arm's distance holds its parameters' rounding: an ulp or two on one
  element, half of case L's distance at 8 cells and 20 turns (199 ulps from the literal reference, 107 from the Float32
  one; `M/m3_f32_params.out`). The batch makes the widening of a T instance round every stored parameter through T
  first (`BigFloat(T(p))`, as unit M's Float32 reference did), rule parameters, sources and table entries included,
  so X measures the arithmetic of T alone. The rounding of the parameters is the physics of choosing Float32: the
  triage reports it as a column (the two references' distance) and the policy's as-landed note documents it. The
  change is to `_cross_backend_in_precision` itself, so the 256-bit pins that widen a Float32 instance
  (`elements_tracking.jl:6331`, :6519, :7425) read the same reference as X; their Float32 numbers are re-read.
- **The leaf check stays strict** (every float leaf a BigFloat). Today it rejects exact references whose parameter stays
  Float64 and is converted at use: a `WhiteNoise` sigma (`rf modulated`, `crab modulated`; `T(rule.sigma) * n`,
  `turn_modulated.jl:1093`) and a particle-tune source (`linear6d particle tunes`, the composed line; `M/m2_n2000.out`,
  `M/m3_particle_tunes.out`); the widening through T converts them, which the Float32 reference needs anyway, and a
  parameterized type left out of the widening is then red by name at the leaf check, the tripwire.
- **The turn-table refusal's advice** ("a Float64 turn table on a BigFloat cavity is refused rather than promoted;
  convert the table to BigFloat", `src/elements/rf_cavity.jl:1422`, `src/elements/crab_cavity.jl:715`) cannot be
  followed today: the conversion throws at the table's digest (`M/repro_turntable_bigfloat.jl`, three lines). The
  turn-table seam makes it true, and its test follows the advice (red first on the base).
- **The strong beam's 256-bit cost:** one w(z) call costs 0.14 to 4.0 ms at 256 bits, the series near abs(z) = 14 the
  slow part (`M/m1_faddeeva_check.out`), and a run makes 12000 to 36000 calls: 2 to 23 s at 2000 particles, the gate's
  costliest rows (section 10). A faster form near abs(z) = 14 (a continued fraction; not tried) is part of U2.

**Declared, not inferred.** A kind with no route answers `_no_exact_route(op) -> reason::String` (a method beside its
struct); the default is "routed", so a kind whose BigFloat build fails without a declared reason is red by name, never
skipped. With the seams above and the widening through T no instance of the set needs one (all 266 routed and verified);
the hook is for a kind added later, and its tripwire runs both ways: every declared reason is reached by an instance
whose BigFloat build does fail (a stale declaration is red).

## 4. What stays a declared class

### 4.1 The declared classes, and their two bounds

The policy keeps a class for the B items until their formulas are rewritten and for the strong beam's algorithm class.
The list is the census's on the batch's base (unit U0); this table is the evidence it starts from, in ulps of scale
(Float64 / Float32 where both): the triage (`26f55db`, its TSV) as amended by plan steps 9b and 9d, unit M and this
note's probes. The last column is the largest, over the coordinates, of CPU against CUDA over max(envT, 1) at 1 / 3 /
10 / 100 turns where a record has them (`N/triage_b_ratios.out` for the triage's rows):

| item | each arm from exact (3 turns) | envX | CPU-CUDA / max(envT, 1) at 1 / 3 / 10 / 100 turns |
|---|---|---|---|
| a bend turning a quarter or half turn per pass (F-162) | 4865 to 13670 x | 1.24 to 1.52 | **1181** / 3.7 / **5225** / 10.8 |
| pitched frames, 1 and 10 mrad (markers, pitched sextupoles) | 146 to 8566 | 1.0 to 1.19 | 2.4 / 3.5 / 10.5 / **148** |
| 1 cm translations (`x + dx - dx`, `rounding_policy.md` item 5; the marker at 1 cm read 64, A at the edge of C_A), and the elliptic strong beam at x_offset 1 cm (175 / 173 x on both arms with either Faddeeva algorithm, `M/m1_table.md`) | 173 to 761 | 1.0 to 1.11 | 2.4 / 2.0 / 6.0 / **34.2** (the strong beam: 3 turns only, CPU-CUDA 3) |
| the solenoid at pi per step | 75 to 131 px | 1.11 | 5.0 / 8.5 / 7.4 / 5.0 |
| damping inside dispersion maps | 108 to 140 py | 1.81 | at most 1.0 |
| a faced bend tilted 0.3 rad (`_rot_xz`), Float32 | 110 z | 1.0 | at most 4.0 |
| the lens compositions R1-1, R1-7 (today's metric; A in the new one, 1.0 to 3.6 ulps: not declared, the metric's witnesses, section 2) | 434 to 816 | 0.85 to 1.1 | 2 / 2 / 10 / **66.7** |
| the `:exact` body with a gradient (R2-14, section 6.1; `N/twins_join.out`; today's metric: A in the new one on the six re-read, 0.07 to 0.81 of the bound, `R/r2_singles_steady.out`, so not declared unless the census finds a B) | 66 to 8660 | at most 1.58 | - / 6.0 / - / - |
| the Float32 drift-kick dipole alone off h (section 6.4; `N/margins.out`) | 141 / 231 x | 1.06 | not run (no GPU) |
| the strong beams near round, Float64: the Faddeeva difference `A (w(z1) - B w(z2))` (`strong_beam.jl:2119`) from the switch's outer edge (eta 4.4e-4) to about eta 0.1, and the near-round series and its blend below the edge (M's 11 instances, R's 6 at eta 0.005 to 0.1; section 4.2) | CPU 74.8 to 1029 (0.92 to 11.7 of the bound), CUDA 170 to 823 | 1.24 to 1.37 | - / 9.0 / - / - |
| the strong beams on the device, Float64: the algorithm class (every eta measured, M's 7 elliptic instances and R's 11 across eta; section 4.2) | CUDA 1.95 to 17.2 of the bound wherever w(z) is evaluated (round at IP beta aside, 0.22); CPU within it from eta 0.2 up | 1.02 to 3.9 | - / **75** / - / - (G fails from eta about 0.8) |
| the fingerprint's `sbend_misaligned` member (one pass, 4096 particles, CPU, today's metric; `M/m4_whole_line.out`) | px 259 / z 97 | 1.38 / 1.01 | not run |
| the drift-kick regimes, orders 2 and 4 | the census decides (unit O4's 3-turn worst 770 / 1161 against a floor of 132 / 135) | | |

Every row but the lens compositions and R2-14's stays B in the new metric. The reviewer re-read them in a turn-end
steady scale, which for a single element is the element-boundary scale: the quarter turn, the half-turn edge, the
pitched markers, the sextupole and octupole at 1 cm offsets, the solenoid at pi per step and the damping in dispersion
maps (1.06 to 1.52 of the bound; `R/r_metric_witnesses.out`); the 10 mrad pitched sextupole (11 to 23 times the bound),
the pitched sextupole inside the 1e-4 offset edge (1.1 to 2.4), the elliptic beam at x_offset 1 cm (2.7 to 2.9), the
tilted face in Float32 (1.04 to 2.07), the Float32 drift-kick dipole off h (1.7 to 4.8) and the near-round strong
beams (`R/r2_singles_steady.out`, `R/r2_nearround_steady.out`). The marker at 1 cm reads exactly 64, the bound. R2-14's
six re-read read A (section 6.1).

G fails on two kinds of item. A cancellation can round differently on the two backends where the envelope cannot see it:
the quarter-turn bend reads x 1181 ulps of scale CPU against CUDA after one turn with envT 1 (its perturbed inputs do
not move the cancellation, the device's own roundings do), the half-turn edge x 41800 against envT 8 after ten, while at
3 turns every cancellation row is within G (at most 9.0, the strong beam near round). And two algorithms can differ by
more than the envelope: from eta about 0.8, the device's Weideman form against the host's `erfcx`, 36 to 75 times envT
at 3 turns. So, as the policy states, a declared item keeps a class: **a CPU-CUDA bound and a bound on each arm's
distance from the 256-bit result**, both per precision, judged at every turn count up to its declared turns and NOT
JUDGED above them (the measurement-point rule of plan step 6, kept for these alone):

```julia
struct DeclaredClass                               # one per B regime or algorithm class, beside the kind's kernel
    regime::String                                 # a literal the parser reads; its guard reads the kernel's own quantity
    coordinates::Tuple{Vararg{Symbol}}             # the coordinates it bounds; G, X and the untouched check judge the rest
    cpu_cuda_bound::NTuple{2,Union{Int,Nothing}}   # (Float64, Float32): the census's worst at every count up to `turns`,
                                                   #   x 4, to 2^k; nothing: G judges that precision
    exact_bound::NTuple{2,Union{Int,Nothing}}      # (Float64, Float32): each arm's distance from the 256-bit result,
                                                   #   the same rule; nothing: X judges that precision
    turns::Int
    todo_rows::Tuple{Vararg{String}}               # the open docs/todo.md rows that carry the rewrite (two where causes overlap)
    why::String                                    # the cancellation or the algorithm, in the message
end
_declared_class(op) -> Union{Nothing,DeclaredClass}   # no method: nothing
```

A declaration is removed when its rewrite lands (the instance must then pass G and X); its tripwires are the regime's
instance on each side of its guard, the census's measurement at every turn count up to `turns`, each of its
`todo_rows` being an open row of `docs/todo.md` (a declaration cannot outlive its row silently), and its witness (one
inside instance per declaration and precision, the census's) still beyond C_A(P) x max(envX, 1) on a coordinate it
bounds, as X itself would read it (a declaration no longer needed is red, and the reader is seen to fire: X's red
witnesses, section 2). The witness's envX is run for this: the declared regimes' envX reach 1.24 to 1.81, so C_A(P)
alone would keep alive a declaration X no longer needs (review lead R2P-4). That is the only envelope a declared
instance runs (its bounds are judged directly), which is most of the saving in section 10. An op has at most one
declaration; where two causes overlap (the near-round B on the device before unit U3) it carries the larger bounds
and both rows.

### 4.2 The strong beam's algorithm class (answer 8)

Unit M measured each algorithm's distance from exact on the 27 strong-beam instances (the two kinds' class points and
registry examples, 22 regime rows, the composed line), both precisions, 2000 particles, 3 turns (`M/m1_measure.jl`,
`M/m1_n2000.out`, every row in `M/m1_table.md`): the host's `erfcx` (the CPU arm), the device's N = 32 Weideman form
(the CUDA arm; run on the host it reproduces the CUDA arm's Float64 distance to a few percent, so the distance is the
algorithm's), and BBSCL's tabulated form, emulated on the host (`bbscl_w`). The reviewer added eleven beams across eta,
which no regime row covers between eta 0.01 and 0.98 (`R/r_strong_unchosen.out`, `R/r_strong_eta_scan.out`, with M's
seams and harness, every reference verified). By mechanism, in multiples of C_A max(envX, 1), and G's worst ratio:

| family (instances) | Float64: host `erfcx` | Float64: the device's Weideman | Float32: both arms as run | G, Float64 |
|---|---|---|---|---|
| eta 0.2 and up (the 110 x 12 um beam, its twins, the registry examples, the `cuda.jl` lines; R's eta 0.2, 0.3, 0.5, a 60 x 20 um and a flat 200 x 3 um beam: 12) | 0.06 to 0.52 | 2.5 to 17.2 | at most 0.61 | 9.3 to 12.7 up to eta 0.5; 36 to 75 times envT from about 0.8 |
| the Faddeeva difference near round: eta from the switch's outer edge, 4.4e-4, to 0.1 (M's 7 at 5e-4 to just beyond 0.01, R's 6 at 0.005 to 0.1) | 0.92 to 9.05 | 6.84 to 9.44 | at most 0.905 (the device at eta 0.05) | at most 9.0 |
| below the outer edge: the near-round series' blend at eta 3e-4 and the round-at-IP beams alpha, x-py, 3 slices (4) | 2.48 to 11.7 | 1.95 to 9.21 | at most 0.07 | at most 1.8 |
| round at the IP, beta (1) | 0.27 | 0.22 | 0.05 | 0.65 |

- **Near round in Float64, both algorithms are a B, and the cause is not the switch.** Float64's switch acts below eta
  4.4e-4 only (the outer edge `(8/3 x 64 eps)^(1/4)`, `strong_beam.jl:1864-1867`); from there up the kernel takes the
  plain Faddeeva difference (`_elliptic_gaussian_kick_principal`, :2101-2124, the difference at :2119), whose two terms
  approach each other as the beam approaches round: the host's `erfcx`, the accurate algorithm, is beyond the bound
  from the edge to eta 0.05 (9.05 at 5e-4, 2.26 at 0.005, 1.45 at 0.02, 1.08 at 0.05) and at it near 0.07 to 0.1 (0.92,
  0.997); below the edge the series and its blend carry the rest (up to 11.7 on the round-at-IP beams). The class
  edge `_ROUNDING_EDGE_NEAR_ROUND_ETA = 0.01` (:727) is not the kernel's. G holds there (CPU against CUDA at most 9.0
  times envT). New: the triage had no reference to see it, and M's instances stopped at 0.01.
- **Eta 0.2 and up in Float64, the device's algorithm.** The host's `erfcx` (within 63 eps of the 256-bit w(z) over
  2508 points, `M/m1_faddeeva_check.out`) fits; the device's form (1393 eps there) is 2.5 to 17.2 times the bound, and
  from eta about 0.8 CPU against CUDA is 36 to 75 times envT (G fails). Weideman on both backends brings CPU against
  CUDA to 2 to 10 ulps on M's elliptic instances (40.3 on the two-beam line) and leaves the distance from exact
  (`M/m1_one_algorithm.out`).
- **Float32: both arms fit as run, on a thin margin near eta 0.05.** The host's `erfcx` is at most 0.17 of the bound
  and the device's form at most 0.905 (eta 0.05; 0.734 at 0.07); the same Weideman form run on the host reads 1.13 and
  1.07 there, so the device's margin is its arithmetic's, not the algorithm's (`R/r_strong_eta_scan.out`). CPU against
  CUDA is within G everywhere measured. The Float32 strong-beam bounds go; the rows across eta judge Float32 by G and
  X, and unit U3's new function is read there again.
- **BBSCL's table is a Float32-grade algorithm**: as good as `erfcx` in Float32 (2.9 eps on the grid), 1e7 to 1e8 eps
  in Float64 (its 0.1-step Taylor table truncates near 1e-9 to 1e-8 relative), 6.5e5 to 5.4e8 ulps from exact on M's
  Float64 instances (2.5e4 to 3.1e5 times the bound on R's). Its device cost was not measured.

**Proposed** (questions 8 and 13):
- **The device gets a w(z) accurate to Float64**, one generic function on both backends (a port of the host's
  algorithm, or the Weideman form at a larger N; the device's outer continued fraction, `_faddeeva_w_cf_reim`,
  `src/math/SpecialMath.jl:111`, may serve either), chosen by its distance from the 256-bit w on unit M's grid and ring
  (at most the host's 63 eps) and on every instance from eta 0.2 up (each arm within C_A max(envX, 1)), its device
  cost measured (unit U3). One function, so that CPU against CUDA is the arithmetic's alone and the accuracy is one
  statement; two accurate algorithms would likely pass G as well (the host arm is within 33 ulps of exact on M's
  elliptic instances, against 32 x envT = 128 to 566), so this is a preference, the question's default. The host's
  results then move by the new function's distance from `erfcx`, and the fingerprint's strong beams are re-recorded.
  Until it lands, the device's algorithm class stays declared in Float64 at every eta (its CPU-CUDA bound from the
  census where G fails, from eta about 0.8; its exact bound on the CUDA arm).
- **The near-round B is declared apart, in Float64**, its guard the kernel's own eta (the smallest over the op's
  slices) at 0.2, where the host arm reads 0.52 of the bound: an exact bound on both arms, CPU against CUDA left to G.
  It outlives U3: no Faddeeva algorithm removes it. Its row carries the cure, a formulation of the kick without the
  difference's cancellation that reaches eta about 0.1 (for example a near-round expansion carried that far, or the
  difference formed from small quantities), not a rebalanced switch, which acts below 4.4e-4; no candidate is measured.
- **The instance set holds rows across eta** (section 2): near round at 0.005, 0.02, 0.05 and 0.1, the guard's outside
  row at 0.2, an elliptic beam at 0.8 and a flat one, reviewer R's beams (`R/r_strong_unchosen.jl`,
  `R/r_strong_eta_scan.jl`), in both precisions.
- **BBSCL's tabulated form is not adopted**, and its row closes with these numbers. The x_offset row is the
  translation's B (section 4.1), with either algorithm.

### 4.3 What goes, counted (`N/census_634d7d3.out`)

| item | today | after |
|---|---|---|
| `_cross_backend_rounding` methods | 28 in `src/elements/`, plus the root refusal and the line rule (`Track.jl:616`, :716) | none; the declared classes' `_declared_class` methods |
| class constructor calls | 60 `_rounding_class`, 5 `_rounding_written_over`, 5 `_rounding_through` | none |
| distinct classes reached by the kinds and rows | 96, 15 of them bitwise (their Float64 bounds tallied in the census output) | the declared classes; the bitwise ones' structural claim by the untouched check (section 1, item 4) |
| regime literals | 69 (15 "up to", 13 "outside every measured regime") | the declared classes' |
| `_ROUNDING_EDGE_*` | 28 in `src/elements/`, and the template's `_ROUNDING_EDGE_MY_ELEMENT` (`src/knowledge/Knowledge.jl:1253`) | the declared classes' guards |
| bound constants | `_FACE_BOUND(_FLOAT32)`, `_DK_ORDER4_BOUND(_FLOAT32)`, `_DK_ORDER2_BOUND(_FLOAT32)`, `_TRANSLATION_FAR_BOUND`, `_NEAR_ROUND_STRONG_BEAM_BOUND(_FLOAT32)`, `_ELLIPTIC_STRONG_BEAM_BOUND(_FLOAT32)` and the `_DK_ORDER*_WHY` texts | the declarations' bounds: the device's Float64 algorithm class until unit U3 lands, the Float64 near-round B below eta 0.2 (section 4.2); the Float32 strong-beam bounds go |
| UNMEASURED instances | 28 per precision | none: every instance is judged or named |
| the point machinery | `CrossBackendRounding` (12 fields), `_check_rounding_class`, `_check_rounding_bound`, `_rounding_class`, the coordinate-class helpers, `_cross_backend_judgement`, `_cross_backend_violations`, `_cross_backend_bound`, `_within_cross_backend_point_beam` (for classes), `_cross_backend_measured_particles`, `_cross_backend_measured_turns`, `_cross_backend_may_be_unmeasured`, the line rule's `_MEASURED_LINES`, `_measured_lines`, `_LINE_RECORDER`, `_LINE_FRAME`, `_in_line_frame` | the reader of section 1 |

**Stays:** `_cross_backend_agreement`, `_cross_backend_track!`, `_cross_backend_in_precision`,
`_contract_default_initial_rep`, `_example_measurement_point` and `_FROZEN_EXAMPLE_POINTS`, the instance table, the
CUDA split class with what it reads (`_CUDA_SPLIT_*`, `_cuda_split_*`, `_line_key`, `_cross_backend_point_rng`;
question 2), the named particle counts of the scripts (`_cross_backend_particles`), the triage. The split class's
point check (`_cuda_split_at_point`, `Track.jl:1190-1200`) reads `_within_cross_backend_point_beam`, which requires
`n in _cross_backend_measured_particles()` (`Track.jl:1023-1031`), a list that goes with the classes: the check
becomes the split's own (`n == _CUDA_SPLIT_PARTICLES`, 10000, and the beam the bitwise prefix of
`_contract_default_initial_rep`), so the split keeps its 10000-particle point (`cuda.jl:1656`, :1670) while the class
testset's 10000-particle loop goes (section 10; review lead R-6).

**What keeps a removed thing from coming back:** a parser tripwire in `test/suite/core.jl` naming every removed symbol
(`CrossBackendRounding`, `_rounding_class`, `_tracked_rounding_class`, `_cross_backend_judgement`,
`_cross_backend_measured_particles`, `line_bound`, the removed edges and bounds, and the old metric keys by their prefix
`:rounding_class_`, which the name `_rounding_class` does not match: all eight, `judged`, `violations`, `note`,
`summary`, `diagnostic`, `turns`, `regime` and `measured`, the last three written at `Contracts.jl:1952-1954` and read
at `elements_tracking.jl:4810`; review lead R2P-6) and failing on any occurrence under `src/`, `test/`, `validation/`,
`profiling/`, `examples/`, `ext/`; the `DeclaredClass` tripwires (section 4.1); the no-route tripwire (section 3). The
contract's metrics `:rounding_class_*` are renamed `:rounding_*` without an alias (decision 6; question 10); the caller
tripwire of `elements_tracking.jl:5616` follows the new key, and the two readers that take the old keys through a
default (`validation/tracking_backend_consistency.jl:501`, `get(result.metrics, :rounding_class_violations, String[])`,
which would silently empty the violations, and `validation/lattice_cells.jl:259`, `get(gpu.metrics,
:rounding_class_judged, false)`) index the new keys instead, so a missed rename throws.

## 5. Lines

- **What case L shows (answer 5).** Unit M ran case L (the BBSCL ring of `_cuda_split_point_lines`: a thin RF cavity
  and `ncell` cells of ten elements, the cell and the cavity identical at every length, the 8-cell build bitwise the
  contracts' case L) at 4, 8, 16 and 32 cells (41 to 321 elements) and 1, 3, 10 and 20 turns, 2000 particles, both
  precisions, Float32 against both references; every particle survives everywhere (`M/m4_case_l.jl`,
  `M/m4_n2000.out`, `M/m4_f32params.out`; the fits in `M/m4_fit_literal.out`, `M/m4_fit_f32params.out`,
  `M/m4_post_literal.out`, `M/m4_post_f32params.out`). Passes P = elements x turns. In today's metric neither a linear
  nor a square-root law fits (scatter x9 to x26: the coordinate's scale dips at some turn counts); in a steady scale
  the square root does: each arm's distance from exact is 2.6 to 5.0 sqrt(P) ulps in Float64 (fit 3.2 sqrt(P)) and
  2.2 to 8.8 sqrt(P) in Float32 against the Float32-parameter reference (fit 4.0), a random walk of roundings. Two
  lengths alone, the owner's form, give exponents 0.36 to 0.84 at 3 turns, too few points to tell the laws apart,
  which is why four were run. envX stays 1.6 to 4.7 (the ring's exact map is well conditioned), so a flat C_A
  max(envX, 1) fails at 8 (Float64) and 10 (Float32) of the 16 points in today's metric. CPU against CUDA tracks envT
  everywhere (at most 1.6 times), inside G with a margin of 20. The owner's "78 / 154 against 66 / 106 at 3 turns, 243
  element passes" (tree `26f55db`) reads 88.1 / 105 against 110 / 110 on `634d7d3` (today's metric; plan steps 9b
  and 9d rewrote the bends' bodies).
- **The rule:** `C_A(P) = max(64, 16 sqrt(P))` in the element-boundary scale of section 1, multiplying `max(envX, 1)` as
  C_A does (a rounding made at one pass is a perturbation the rest of the line carries, so the line's conditioning
  scales the walk), P the element specs a line holds (a sliced element once) times the turns. A turn-end scale is not
  enough: there case L needs k = 5.5 to 6.9 as unit M built it (nst 1, order 2; `N/caseL_causal_scale.out`) but 22.5 /
  26.6 (Float64 / Float32) with its magnets sliced nst 8 at order 4, and about 16 at order 4 unsliced, red at 16 cells
  under 16 sqrt(P) (review lead R-4, `R/r_caseL_unchosen.out`), the jumps falling where x at the line's end is small
  against its values inside. In the element-boundary scale, with envX taken as 1 (a strict floor: envX only shrinks in a
  larger scale), the need on every line measured at 1 to 3 turns is at most 6.0 in Float64 and 9.85 in Float32, so k =
  16 leaves a margin of 2.7 and 1.6. Measured here: case L at 8 and 16 cells with nst 1 and order 2, nst 1 and order 4,
  nst 8 and order 4; the six lattice cells (nst 4, order 4: at most 6.4, where 64 holds anyway); the lens rows (at most
  2.3; `N/line_scale.out`). By the reviewer: case L at 32 cells with nst 8 and with nst 1 at order 4, and the DBA+sext
  cell repeated 16 times (Float32 at most 8.85, 9.49 and 9.85, Float64 at most 5.4; `R/r2_element_scale_LA.out`,
  `R/r2_element_scale_BC.out`). The Float32 need rises with the turns (the DBA+sext cell x 16: 5.6, 5.3, 9.85 at 1, 2, 3
  turns; case L at 32 cells, order 4: 7.0, 7.2, 9.5), so the 10- and 20-turn points of the census's grid decide k
  (review lead R2P-5). Counting kicks instead of specs (a magnet's nst times 3 at order 4) spreads the need no less (0.7
  to 5.8 against 0.8 to 8.7 on this note's lines), so P stays the count a reader can derive. 64 holds up to 16 passes: a
  single element keeps C_A = 64 at the gate's 3 turns (160 at 100 turns), and the lattice cells (4 to 14 element specs,
  12 to 42 passes at 3 turns) get 64 to 104. Longer lines and more turns were measured only at order 2 and in a turn-end
  scale (unit M: 32 cells, 20 turns), and order 4 only up to 32 cells and 3 turns, so k lands from the census's grid
  (unit U0: orders 2 and 4, nst 1 to 8, 8 to 32 cells, 1 to 20 turns, both precisions, in this scale), 16 being the
  value the data so far supports.
- **Case L in the table at two lengths**, 8 and 32 cells at 3 turns (81 and 321 elements, P = 243 and 963), judged
  by X on the CPU arm alone (`arms = :cpu`; their CUDA compile is minutes, section 10). 32 cells at 3 turns is the
  dip's witness: x 740 ulps of the turn's scale against C_A max(envX, 1) = 299 in Float64 today (red under a flat 64),
  83 ulps of the turn-end steady scale against 496 under the rule (the element-boundary scale reads no more). Case L
  at 16 cells with order-4 magnets, red under a turn-end scale (review lead R-4), is the element-boundary scale's
  witness in U1's red-first tests; the census decides whether it also earns a row (section 2's rule).
- **The fingerprint's `whole_line`** (20 members, one pass, 4096 particles) is 70.0 ulps of z's scale from its 256-bit
  result in Float64 (CUDA 59.6) and 134.2 / 137.6 in Float32 on `634d7d3` (`M/m4_whole_line.jl`,
  `M/m4_whole_line.out`), not the 345 to 454 of plan step 9b's small observation (7): unit DK's own probe, copied
  verbatim, reads the same 70.0 (`M/m4_dk_line_z_owner_copy.out`), so a change after unit DK's measurement moved it;
  plan step 9d's designs at compile are the candidate, the cause not bisected. z's envX is 3.65, so C_A max(envX, 1) =
  234 covers it with no per-pass term (0.30 / 0.59 of the bound; 261 under C_A(20) = 72): the large z is envX's
  amplification of the members' intermediate scales onto a small z, not accumulation. Each member alone is within
  23 ulps (Float64) and 10 (Float32) of exact except `sbend_misaligned` (section 4.1).
- **The line rule goes.** G and X judge a line directly from its own runs, so no bound composes over members and no
  table of measured lines is needed: `_MEASURED_LINES`, `_measured_lines`, `_LINE_RECORDER`, `_LINE_FRAME` and
  `_in_line_frame` (`Track.jl:716-862`; callers `misalignment.jl:304-305`, `ref_tilt.jl:71-72`) go; `_line_key`
  (`Track.jl:803-815`) stays for the split class (`Track.jl:1153`) with its tripwire (`elements_tracking.jl:5666`).
- A misaligned line with a declaration on the frame alone is judged as
  one declared instance. Apply each bound to its named coordinates and
  retain the full spec count for X elsewhere. A design roll forwards
  the frame declaration. Check the enclosed members separately.
  Above the frame's turn limit, report X as unavailable. A multi-spec
  girder keeps the line's G comparison with the pitched frame's floor.
- **A line holding a declared member:** X not judged, named; G judged unless the member's declaration bounds CPU
  against CUDA in that precision, then NOT JUDGED and named the same way (section 1, item 5; review lead R-3).
- **The fingerprint harness** (`validation/lattice_magnet_fingerprint.jl`) keeps its CPU arrays bitwise between two
  trees (the determinism claim); its CUDA arrays stop being a bitwise claim across trees (a refactor may change a
  kernel's shape): each tree's CUDA run is judged by G against that tree's CPU run (question 6).

## 6. The three pre-existing items and the margins

### 6.1 The `:exact` body with a gradient (review lead R2-14, Major): likely a metric artifact, pending the census

`N/preexisting.jl` (PART=twins, output `N/preexisting_twins.out`, joined by `N/twins_join.py`): R2's `SET=twins`
instances (`:exact` bends of b0 = f h, f 0.5 to 1.5, k1 -1, 1, 3, angle 0.3 and 1.0, orders 2 and 4; straight frames
with b0 0.3 and quadrupoles with b0 0.05 and a gradient), 2000 particles, 3 turns, both precisions, CPU: each arm's
distance from exact, envT and envX, joined by label with R2's CPU against CUDA readings at the same point
(`edgecc_twins.out`, plan step 9d's evidence; `N/twins_join.out`). Of 124 instance-precisions on living beams:
- **G absorbs every violation R2 found** (29 of the curved body's 128, at 3 turns): R2's CPU against CUDA on its worst
  coordinate within 32 x max(envT, 1) of that coordinate on all 124, the largest ratio 6.0 (6976 x against envT 3780 at
  order 4, angle 1.0, k1 3, f 0.5). One and two turns were not measured here (the census measures them: section 4.1
  shows a B item can pass G at 3 turns and fail it at 1). So G alone passes every R2-14 instance.
- **X names B on 35** (today's metric; each beyond 64 max(envX_c, 1) of its own coordinate c, the rule being per
  coordinate: four of them, 65.9 to 70.9 ulps, would sit within 64 times the largest envX over the six coordinates, 1.42
  to 1.43, review lead R-15; the census re-reads them in the new metric): the CPU arm 66 to 8660 ulps of scale from
  exact with envX at most 1.58, CPU against CUDA of the same size (R2's readings; the CUDA arm's own distance not run):
  worst px 6019 / 8660 (order 4, angle 0.3, k1 1, f 0.95), x 8371 / 7369 (order 4, angle 1.0, k1 3, f 0.5); on the
  curvature too at order 4 (angle 0.3, k1 1, f 1: px 95 / 114); straight frames with b0 and k1 1 at 66 to 164;
  quadrupoles with b0 0.05 at order 4, 68 / 109. A cancellation, not sensitivity: envX is 0.001 to 1.6 where envT
  reaches 4100 (the kernel amplifying its own rounding of a perturbed input, the signature of `../experiences.md`, "An
  envelope taken in the kernel's own precision measures the kernel too").
- **In the adopted metric they read A on all six re-read** (review lead R2P-1, `R/r2_singles_steady.out`: the four
  weakest of the 35 and the two worst, both precisions, CPU arm, 2000 particles). The two worst fall from px 6019 /
  8660 to px 11.8 / x 24.3 and from x 8371 / 7369 to px 34.2 / 51.5, at 0.18 to 0.81 of the bound; the four weakest
  to 0.07 to 0.41; at 1 and 2 turns all six pass in both metrics. For a single element the element-boundary scale is
  the turn-end steady scale, and at 3 turns these coordinates' scale at the turn end is up to 512 times below its value
  at an earlier turn end (6019 against 11.8): the dip section 1 defines away (the cause the reviewer's inference, not
  measured: the design orbit's departure, `(h - b0) L` per pass, of order 1e-2 in px, near its return at the third
  turn end). The envT of 4100 above is read in the same dipping scale, and R2's CPU against CUDA readings (6976 x and
  so on) were today's metric too; G passes them in either. **So the Major the owner took into the batch with answer
  3 is likely an artifact of today's per-turn scale**: the census (U0) re-reads all 35 at 1 to 3 turns in both
  metrics, and if they pass, the todo row "The `:exact` curved body's class off the curvature ..." closes on its
  numbers, with no rewrite, no declaration and no red-first test (question 9).
- **Mechanism, should the census still find a B (a lead, not verified):** the `:exact` body's stored design (plan step
  9d unit SD) is the bend map's step alone; off the curvature the design orbit leaves the axis (by `(h - b0) L` per
  pass in px) and the gradient's kicks act at the departed stations, the departure carrying their design terms, the
  mechanism unit O4 cured in the drift-kick body by a design taking the full kick
  (`designs_at_compile_2026_12_10.md`, section 2.2). Unit U5 would then locate it sub-map by sub-map against the
  256-bit body (as unit DK did) and rewrite it if the cure is the full-kick design; otherwise the instances become a
  `DeclaredClass` with the R2-14 row.

### 6.2 The class point of strong long magnets (review lead R2-13)

`N/preexisting.jl` (PART=survival, output `N/preexisting_survival.out`), R2's dead list (L = 2.5, k1 1.6 to 3.4,
drift-kick bodies at both orders, the `:exact` twin, a straight quadrupole of k1 2.5), 2000 particles of the point's
beam, Float64: after one pass every particle lives, the largest |px| or |py| at most 0.008; after two every particle
lives, the largest 0.04 to 0.83; after three 12 to 1553 of 2000 live, lost in the defocusing plane (|py| 0.79 to 1.0 for
k1 > 0, |px| 0.74 for the k1 -1.64 body), the repeated element's own optics (the `:exact` twin and the straight
quadrupole lose the same 1891 of 2000). FX1's survival quantity (`_dk_design_departure`, the on-axis particle,
horizontal) reads 8e-5 to 0.32 on them: it cannot see the loss. **The stable point:** one pass. These magnets enter the
instance table at `turns = 1` (the drift-kick body at both orders, the `:exact` twin and the straight quadrupole, L 2.5,
k1 2.5); the rule that chose it is the survival check of 6.3 (the largest turn count up to 3 at which it holds), which
the table's tripwire re-reads.

### 6.3 The survival check in both planes, for every lattice-magnet class

- **What it reads:** five probe particles, the on-axis one and four at the point beam's amplitudes (x = +-1e-4,
  y = +-8e-5; `_contract_default_initial_rep`, `Contracts.jl:3457`), through the element itself (`track_particle`, its
  own type and kernel) for the instance's turns: the largest |px|, |py|, |h x|, |h y| over the passes, Inf when one is
  lost. On the dead list above it reads Inf at 3 passes and 0.001 to 0.007 at one; on two class points (a quadrupole
  L 0.4 k1 0.8, a combined-function bend L 1.1) 7e-5 to 9e-5.
- **Against what:** a threshold the census measures (unit U0) on FX1's grids in both directions, the `:exact` twin as
  control, as section 7 does for C3o. 0.4, FX1's survival edge (three quarters of the first dead value on its grids),
  is the starting point only: it was set for another quantity, the on-axis particle's horizontal departure
  (`_dk_design_departure`, `lattice_magnets.jl:2826-2850`), and at two passes the dead list's beam already reaches 0.04
  to 0.83 (section 6.2), so the turn count the rule picks depends on where the threshold falls (review lead R-9).
- **Where:** host-side, one function (`_lattice_survives(op, turns)`, replacing `_dk_design_departure`'s two readers,
  `lattice_magnets.jl:2868` and `Contracts.jl:2095`) read by every lattice-magnet `DeclaredClass` guard (a declared
  bound never reads over a dying beam) and by the instance table's tripwire, which also holds the CPU arm's own beam
  alive (free: the reader tracks it anyway). Cost: five particles for at most three passes, microseconds.

### 6.4 The margins (the row's item (3)) and a new finding

`N/margins.jl` (output `N/margins.out`), 2000 particles, 3 turns, CPU. The drift-kick dipole-alone branch held the
curved body's 128 without its four-fold margin (CPU against CUDA 46 at angle 0.01, nst 8, order 2; 60 at nst 6, order 4,
Float32; the `:exact` sector bend 41 in Float32 at angle 1.0; FX1's report gives each worst reading without its
coordinate). On the two Float32 dipoles the probe puts 32 x max(envT, 1) at 128 / 192 on x, 128 / 160 on px, 608 / 576
on y and 64 on z (a pure dipole leaves py and pz untouched), and at 1024 on the sector bend's px: G holds on every
coordinate but possibly z, where a reading of 60 would sit within 64 without margin (the census reads it); each arm is
within C_A of exact (x 32 / 58 in Float32). **New:** the same dipole with its kick dipole 0.1 % off h (K0 = 0.999 h,
order 2, nst 8; K0 = 1.001 h, order 4, nst 6; angle 0.01), inside today's measured mismatch edge, is 141 / 231 ulps of
x's scale (163 / 230 of px's) from exact in Float32 with envX 1.06, against 20 / 22 in Float64: a B, which a comparison
between backends cannot see; the census confirms it on the device and the batch rewrites or declares it (question 9).

## 7. The large-step warning's survival criterion (answer 1)

**What the warning claims** after the batch: repeated alone, this magnet's drift-kick integration loses a particle at
the beam's amplitude where its `:exact` twin keeps it, so in a lattice the beam can be lost where `bend_model = :exact`
keeps it. The twin is the same magnet with its kick's dipole moved into the exact map (`b0 + K0`, no kick dipole), as
the reviewers built it. The scope stays the warning's (`_warn_dk_large_step`, `lattice_magnets.jl:3056`, called at
:3282: order 4, a curved magnet whose kick carries a dipole; question 5 asks about order 2; widened to order 2
with the same criterion by the owner's answer 2 of the second session, 2026-12-11, unit U7).

**Candidates measured** (`N/warn_candidates.jl`, outputs `N/warn_candidates.out` and `N/warn_candidates_kernelloss.out`,
CPU, on the reviewers' grids rebuilt from their probes: G1 = R1's 280 SBends of angle 0.1 to 1.2, k1 -3 to 3, nst 1 to
6; G2 = R2's 216 split and mismatched dipoles; G3 = R2's 12 `:exact` bends with a kn[1] field error). Ground truth per
magnet, both models: a probe particle at (1e-4, 0, 1e-4, 0) for 100 passes and the point's 400 particles at 3 and 100
passes. SW (should warn): the drift-kick model loses the probe or a beam particle within 100 passes while the twin keeps
both; MNW (must not warn): the drift-kick model keeps both; ACC: both lose the probe, the drift-kick model at less than
half the twin's pass; IND: the rest, both lost, the repeated element's own optics. Over the 508 magnets, with R1's loss
(non-finite or |x|, |y| > 1 m) / the kernel's own loss (non-finite only):

| candidate | SW silent | MNW warned | ACC warned | IND warned |
|---|---|---|---|---|
| C0, q = \|g\| \|h - b0\| (L/nst)^3 > 0.25 (as landed) | 6 of 26 / 14 of 38 | 3 of 156 / 3 of 161 | 52 of 58 / 52 of 59 | 17 / 13 |
| C2, the on-axis particle's departure from the twin's after 1 pass > 0.1 | 7 / 18 | 0 / 0 | 44 / 44 | 6 / 5 |
| C2 after 3 passes > 0.1 | 0 / 1 | 7 / 8 | 57 / 58 | 21 / 20 |
| C4, the one-pass 4x4 Jacobian off the twin's by 10 %, or unstable where the twin is not | 0 / 9 | 15 / 15 | 55 / 55 | 25 / 22 |
| **C3o, the off-axis probe lost within 30 passes while the twin keeps it at least twice as long** | **0 / 0** | **0 / 0** | **58 / 59** | **3 / 3** |

C3 with the on-axis probe as well warns 82 / 79 IND magnets: the on-axis particle is the twin's fixed point (its
design is the frame's axis), carried off it by the integrator's design error and lost to the repeated element's
instability, so it says nothing about the integrator; C3o reads the off-axis probe only. The three IND magnets C3o
warns lose the probe at pass 1 under the drift-kick model and at pass 2 under the twin (mismatched dipoles, K0 0.3 h
and 0.45 h at 1.0 to 1.2 rad in one step).

**Proposed:** C3o, n = 30 passes, margin 2. The named remedy becomes the smallest nst at which C3o is silent (searched
upward, bounded at 64; on R1-1's case of 1.2 rad in one step it names 3, where q named 2 and the beam died at pass 4);
evaluated once per distinct magnet and process, memoized on the design memo's key (`_DESIGN_MEMO`). Its cost per fresh
magnet (`N/warn_cost_pinned.jl`, pinned, one thread, `N/warn_cost_pinned.out`): C3o 0.7 us where the probe dies at once
and 67 to 70 us where it survives the 30 passes, the twin's compile 65 to 144 us fresh (13 to 21 us at a memo hit),
beside the magnet's own fresh compile of 65 to 386 us; when it warns, the remedy's search adds a compile and a C3o per
nst tried. `_ROUNDING_EDGE_DK_DESIGN_TERM` stops being read by the warning.

**What the batch measures before choosing** (unit U6), both directions, the twin as control: C3o's n (10 missed one SW
magnet, 30 none), margin (1.5 warned 18 / 16 IND, 2 warned 3 / 3) and probe amplitude (R1's `warnamp.jl` found the
losses amplitude-independent from 1e-6 to 1e-3) on grids the criterion was not tuned on: FX1's two grids of 7722
instances per order (the class point's beam over 3 turns), the regime rows, the translated ESR's 747 drift-kick bodies
(nst 8: must stay silent), and two lattices, each against its `:exact` ring over 1000 turns, which test the claim itself
rather than its single-element proxy: the DBA ring with its bends as order-4 drift-kick bodies at nst 1 and 2, and a
ring whose bends carry a gradient (the ESR translation's combined-function arcs). The second is needed because the proxy
is blind on half the gradient magnets: a positive-k1 combined-function magnet repeated alone is unstable in y, so on G1
every one is IND or ACC (C3o, which needs the twin to keep the probe, cannot warn there), and G1's must-not-warn set is
its 35 dipoles and 30 negative-k1 magnets (`N/warn_candidates.out`; review lead R-11). C3o agrees with this note's
ground truth partly by construction (both track a probe over passes), which is why the independent grids decide.

## 8. The faces' dipole: b0 + kn[1] (answer 2)

- **What changes:** `_bend_strength(b0, kn) = b0 != 0 ? b0 : kn[1]` (`src/elements/lattice_magnets.jl:1763-1764`)
  becomes `b0 + kn[1]` (`kn[1]` where N >= 1, else zero), read by the entrance and exit faces and the hard-edge dipole
  fringes (`_entrance` :1787-1836, `_exit` :1838ff: `_face_c`, `_fringe_dipole_exact`, `_fringe_dipole_sad`, the SAD
  soft edge, `_wedge_after_rot`, `_wedge_before_rot`), by `_face_pair_is_identity` (:1785: the pair is the identity
  when the faces see no dipole and N <= 1) and by `_sad_soft_edge_unmeasured` (:2665, which goes with the edges). The
  `:drift_kick` compile folds b0 into kn[1] (:3145-3146), so both models give the faces the same number; the multipole
  fringe already leaves kn[1] to the dipole fringe when the bend fringe runs (`_multipole_fringe`'s `drop1`, :1221ff).
  The `LatticeMagnet` docstring's "the faces must see the same field either way" (:1758-1761) becomes true; the comment
  at :3240-3256 and the theory note (`../theory/lattice_hamiltonian_and_conventions.md`:629-632) lose their exception.
- **PTC's convention, confirmed in its source on this host** (two copies: MAD-X 5.03.06's `libs/ptc/src/`, and Bmad's
  `forest/code/` at `b41ae6e`): an SBEND's dipole field is the frame's curvature plus the given dipole,
  `POTTILT%K(1)=POTTILT%B0+POTTILT%K(1)` (`Sn_mad_like.f90:1626`; forest :1716), so `BN(1)` is the total; the exact
  sector bend's faces (`fringe_TEAPOTr`, `Sh_def_kind.f90:11266ff`) call `FACE(EL%P,EL%BN,...)`,
  `FRINGE_dipole(EL%P,EL%BN,...)` and `WEDGE(...,EL2=EL)`, which read `BN(1)` (`FACER` :3734-3750; unit UF's correction, 2026-12-11: the generic `FACE` resolves to `NEWFACER`, :3650, an exact-form face-curvature map that reads `BN(1)` too; `FRINGE_dipoleR`
  :3800, `B=EL%CHARGE*BN(1)`; `wedger` :13020, `B1=EL2%P%DIR*EL2%P%CHARGE*EL2%BN(1)`), whichever body the step takes
  (`SSECH1R` :10480: `Sprot`, the drift-kick body, under `EL%DRIFTKICK`, `SSEC`, the exact sector map, otherwise); the
  straight-frame kinds' `EDGER` (:4207-4298) read `BN(1)` too; and `MULTIPOLE_FRINGER` keeps only `AN(1)` at J = 1 under
  `BEND_FRINGE` (:3471), as Octopus's `drop1` does. The batch's unit cites these lines in the theory note.
- **The twins' test, red first** (review lead R1-3's reproductions, plan step 9d's evidence
  `probes/R1/probes/warnmiss.jl` and `dualb0.jl`): (a) h 0.1, b0 0.08, kn[1] 0.02, faces 0.05, nst 64, order 4, a
  particle at x = 1e-3: `:exact` and `:drift_kick` px -2.0e-6 against 1.8e-13 on the base, equal to the integration's
  1.8e-13 after (as without faces); (b) a dual b0 of value 0 with h 0.1, kn (0.1, 0.2), nst 4 and faces 0.05: its value
  4.81e-6 (x) from the Float64 element's on the base (the dual takes the bend, whose faces read b0 alone, the Float64
  element the drift-kick body, whose faces read kn[1]), within the 6.5e-19 R1-3 measured without faces after.
- **What moves:** every `:exact` magnet with b0 and kn[1] both nonzero and faces or the dipole fringe: the fingerprint
  re-recorded on those cases only (the compare names them); MAD-X translations do not move (they compile `:drift_kick`,
  already folded).

## 9. The blast radius

Every reader of the machinery that goes, with its fate. "G" is the generic rule's reader, "X" the exact check's.

| where | what reads it | fate |
|---|---|---|
| `src/track/Track.jl:201-1089` | `CrossBackendRounding`, its rule and helpers, the line rule, `_measured_lines`, `_cross_backend_judgement`, `_cross_backend_summary` (:1271) | replaced by the reader of section 1 and `DeclaredClass`; `_cross_backend_agreement` (:881), `_CROSS_BACKEND_POINT_PRECISIONS` (:929) and the named counts (:423-488) stay |
| `Track.jl:1091-1258` | the CUDA split class | unchanged (question 2) |
| `src/contracts/Contracts.jl:75-108`, :1875-1967 | the contract's docstring and `_contract_rounding_class_verdict!` | G on the contract's own runs; metrics renamed |
| `Contracts.jl:1969-2005` | `_tracked_rounding_class`, `_cross_backend_measured_turns` | gone (the reader judges the runs it has) |
| `Contracts.jl:2042-2542`, :2951-2970 | the regime table, `_cross_backend_may_be_unmeasured` | the instance table (section 2); the predicate gone |
| `Contracts.jl:2095` | `dk_departure_k1` (the survival edge's rows) | `_lattice_survives` |
| `src/elements/*.jl` (20 files) | 28 methods, 70 constructor calls, 28 edges, the bound constants | gone except the declared classes' `_declared_class` methods and their guards |
| `lattice_magnets.jl:2655-2915` | the lattice magnets' classes, the drift-kick edges and departure | the declarations the census keeps; `_lattice_survives` |
| `lattice_magnets.jl:3021-3088` | `_warn_dk_large_step` | C3o (section 7) |
| `lattice_magnets.jl:1758-1785`, :2665 | `_bend_strength` and its readers | b0 + kn[1] (section 8) |
| `src/knowledge/Knowledge.jl:1240-1262`, :1302 | the `@element_spec` template's class and the checklist item | the template declares `_no_exact_route` only where a kind has none; the checklist states the rule |
| `src/tasks/ExecutionMeasurement.jl:455-496` | the split judgement | unchanged |
| `Contracts.jl:2937`: `_cross_backend_in_precision` (readers: 9 in `Contracts.jl`, 23 in `elements_tracking.jl`, 1 in `cuda.jl`, 2 in `tracking_backend_consistency.jl`, 7 in the triage) | a T instance's BigFloat widening | every parameter rounded through T first (section 3); the Float64 and Float32 conversions unchanged |
| `src/elements/strong_beam.jl:2345` (`_validated_covariance`, read at :1211, :1264, :2269, :2275, :2320-2321, :2332) | the covariance's PSD check by `eigvals` | a Cholesky of `cov + tol I`; first, the tests probing it: the refusals `elements_tracking.jl:1083`, :1405-1459, :1567-1591, and `analysis_twiss.jl:8686` (F-121, ForwardDiff duals through the check: the reviewer's check finds the Cholesky's verdicts equal to today's, BigFloat and the duals carried, ForwardDiff 1.5.0, `R/r_cholesky_psd.out`) |
| `strong_beam.jl:1859-1862`; `elements_tracking.jl:1005-1015` | the near-round factor's refusal of BigFloat, and its test | BigFloat gets Float64's 64; the test keeps Float16's refusal |
| `src/math/SpecialMath.jl:14`, :60-150 | `faddeeva_w` (host `erfcx`); the device's Weideman form and continued fraction | a BigFloat method (U2); one Float64-accurate function on both backends (U3, CUDA-reachable: device IR) |
| `src/math/counter_rng.jl:489`, `src/track/phase6d_track.jl:445`; `test/suite/beam_core.jl:45-296` | the counter RNG's and the preflight's refusals of BigFloat, and the derived draws property read through them | the shadow-type seam; both refusals stand outside its scope, so the property is unchanged; the seam's first test is whether the CPU route's worker tasks see the scope (a task created before it does not) |
| `src/elements/turn_modulated.jl:302`, :906-907; `rf_cavity.jl:1422`, `crab_cavity.jl:715` | the table digest over the entries' bytes; the refusal's advice | the digest over the entries' Float64 values; the advice made true and followed by a test (none reads it today) |
| `src/elements/particle_tunes.jl:376` | `ParticleLinear6D`'s refusal of BigFloat | BigFloat allowed (no test probes the refusal today) |
| `test/suite/elements_tracking.jl:2047` | the strong-beam audit testset's `class_of = _cross_backend_rounding(...)` | re-pointed to the declarations (`_declared_class`) or to G and X on its instances |
| `elements_tracking.jl:4357-4362` | "A Float32 magnet with every fringe computes in Float32 on both backends": `_cross_backend_bound(_cross_backend_rounding(op), Float32)` | G on its runs (the bound is the generic rule's) |
| `test/suite/elements_tracking.jl:4375-4897` | the class testset (10 min 39 s on 634d7d3's gate) | (a) the marker's precision rule :4436-4475 kept as its own testset; (b) :4484-4517 → the route and coverage tripwires; (c) the declared table :4524-4621 gone; (d) the measurement :4655-4851 → G and X over the instance set; (d') :4860-4882 → the checker's red witnesses for G and X; (e) :4887-4896 re-pointed |
| `elements_tracking.jl:4898-5665` | the measurement-point testset (19.8 s) | :5062 (the metric) kept; :5165, :5224, :5268, :5557 kept for the declared classes; :5616 re-pointed to the new key; :4929, :4971, :5079, :5321, :5408, :5478, :5505 gone |
| `elements_tracking.jl:5144-5157` | the elliptic kick's algorithm class on the host | the device's Float64 algorithm class until U3's function lands, then gone; the near-round B declared apart (section 4.2) |
| `elements_tracking.jl:5666`, :11073-11085 | `_line_key`'s tuple test; the measured-line table built outside every frame | the first kept (split class); the second gone |
| `elements_tracking.jl:6216`, :6298, :6486, :7354 | 256-bit pins of plan steps 8, 9b, 9d | kept: the exact check in miniature, run on every lane; those widening a Float32 instance (:6331, :6519, :7425) read the reference through T, their Float32 numbers re-read |
| `elements_tracking.jl:6482` | `cls(spec)` in the order-4 drift-kick testset beside :6486 | the declaration the census keeps, else G and X |
| `elements_tracking.jl:6547-6706` | the drift-kick regimes, survival edge | per the census; survival re-pointed |
| `elements_tracking.jl:6758-6822` | the warning's testset | rewritten for C3o, red first (section 11) |
| `elements_tracking.jl:7189` | a stored-design bend on the device within its class | G |
| `elements_tracking.jl:7277` | "A pole-face pair is left out only where it is the identity in exact arithmetic": `_cross_backend_rounding(d).ulp_bound == 8` | the identity asserted by X and the untouched check on the pair's instance |
| `elements_tracking.jl:10082-10139` | "Lattice cells track and stay symplectic": `metrics[:rounding_class_judged]`, `:rounding_class_note` | the new keys |
| `elements_tracking.jl:10407` | the straight drift's radicand bitwise on both backends | kept: the designed spelling's claim (question 7) |
| `test/suite/cuda.jl:353-456`, :458-696 | the surveyed cavity's and the wrapped strong beams' class readers | G on their runs (envT measured there); the CPU structural assertions (untouched coordinates) kept |
| `cuda.jl:1522-2050`; `contracts_metadata.jl:2197-2306`; `task_selection.jl:1234-1272`, :1480 | the split class, its point check reading `_within_cross_backend_point_beam` (`Track.jl:1023-1031`, `cuda.jl:1656`, :1670) | unchanged, but for its own point check (section 4.3) |
| `test/suite/emittance_interface.jl:701-716` | the radiation element's class bound as a tolerance | G with its envT; X through the draw seam (section 3) |
| `test/suite/turn_modulation.jl:644` | the wrapper forwards `_cross_backend_rounding` | entry removed with the method |
| `validation/tracking_backend_consistency.jl:55-120`, :140-175, :397-587 | header, the line arm's class, the per-kind arm; `_line_arm_class` and its callers at :282, :304, :323, :377 reading `metrics[:rounding_class_judged]`; :501's `get(..., :rounding_class_violations, String[])` | G through the contract; the line arm judged directly; CPU/CPU bitwise kept; the new keys indexed, no default; case L not in its per-kind loop (section 10) |
| `validation/lattice_cells.jl:24-60`, :92-103, :206-212, :242-270 | the cells' classes and the working-point guard of their line bounds; :259's `get(gpu.metrics, :rounding_class_judged, false)` | G through the contract; the guard gone; the new key indexed |
| `validation/gpu_line_segments_split.jl` | the split class | unchanged |
| `validation/rounding_triage.jl:73`, :201-203, :479 | the class columns, its own constants | the reader's verdict; Octopus's constants |
| `validation/lattice_magnet_fingerprint.jl` | no class; CUDA bitwise across trees | CUDA by G per tree (question 6); `whole_line` inside X (section 5) |
| `validation/README.md:537-566`, :671-710, :2132 | the triage's and the backend script's sections | rewritten |
| docs | `current_runtime.md:291-322` (read by :4887), `guides/elements.md:122-162`, `guides/development_workflow.md:82`, `public_api.md:1175`, `design/rounding_policy.md` (an "as landed" note), the theory note :629-632, :1044, :1049, :1596, `design/gpu_line_segments.md:425` (names `_cross_backend_judgement`) | rewritten in the batch's commits |

## 10. Gate time, and where the new cost runs

**Before** (the gate of `634d7d3`, parallel form, CUDA active, 8 workers): wall 31.9 min, bounded by
`elements_tracking.jl` (31.4 min), of which the class testset is 10 min 39 s (1616 passes) and the measurement-point
testset 19.8 s; then `mpi.jl` 27.0 min and `cuda_validation.jl` 26.7 min (the CUDA arm's 27 scripts in 1586 s, its
longest `tracking_backend_consistency.jl` 853.3 s, the triage's quick mode 170.2 s).

**The rule's cost** (unit M, `M/m5_gate_cost.jl`, `M/m5_counts.jl`; totals `M/m5_lazy.out`, `M/m5_totals.out`, the
costliest rows `M/m5_top10.out`): the kinds' 35 class points and the regime table's 194 rows, both precisions, the
class's turns, warm runs at 4 threads pinned to one node with other probes on other cores. Eager (both envelopes
everywhere): 12.4 min at N = 400, 60 min at N = 2000. Lazy as unit M priced it (envT where CPU-CUDA exceeds 32, envX
where the distance exceeds 64): 6.1 and 29 min, of which Float64 4.9 min and Float32 1.2 min at N = 400. The strong
beams are 50 of the 458 instance-precisions and 302 of the 365 lazy seconds at N = 400, because the Float64 ones
trigger both envelopes and their 256-bit runs make 12000 to 36000 calls of an untuned w(z). Three things in this
design lower the lazy figure:
- **a declared class runs no envelope but its witness's** (section 4.1; one per declaration and precision, about ten,
  seconds each at N = 400 but a strong-beam witness's, 18 to 42 s, not in the figures here): with the 18 strong-beam
  rows beyond 64 declared, 2.1 min at N = 400 (almost all of the saving in Float64, whose part falls to about 0.9 min)
  and 9.6 min at N = 2000; with every one of the 84 rows beyond 64 declared, 1.4 and 6.7 min, a floor
  (`N/m5_declared_cost.out`, unit M's timings re-read; it reproduces unit M's lazy totals);
- **the 1-turn judgement is a snapshot** of the same runs (section 1), not the second run unit M timed (115 s lazy at
  N = 400);
- **a faster 256-bit w(z)** (U2) shrinks the strong beams' runs themselves.

The new cost besides: the 256-bit compile, once per instance and process, about 3.3 min in Float64 and 0.3 min more
for Float32 in the same process (`M/m5_summary.out`); and the CPU and CUDA arms' compiles (99 s and 190 s in Float64, a
little less in Float32), which the class testset pays today and which move with it.

**The rows this note adds, and their CUDA compile** (review lead R-5). A fused CUDA kernel's first call is its
compile, and on a long line it is minutes: case L at 8 cells 62.6 / 49.5 s and at 32 cells 270.4 / 373.9 s (Float64 /
Float32, the GPU lock held outside the timer, `R/r_caseL_cuda_cost.out`), 12.6 min for the two lengths and precisions
in every reader that runs them on CUDA. Two decisions keep that out of the gate:
- **Case L is judged by X on the CPU arm only** (an instance-table row field `arms = :cpu`; its CPU compile 4 to 16 s
  per precision and length, the same output): the per-pass rule and the dip are X's questions, and G on case L is the
  triage's full mode, a study (unit M: CPU against CUDA at most 1.6 times envT on all 16 of its points), where case L's
  CUDA compile is part of the study's cost. The CUDA arm's script skips `:cpu` rows, and the triage's quick mode in
  `cuda_validation.jl` runs its named set (`QUICK_SET`, `rounding_triage.jl:463`), which holds none, so its 170 s do
  not grow. No gate reader then compares CPU against CUDA on case L, as today: the split class runs case L at 8 cells
  CUDA against CUDA (`cuda.jl`), and no other gate reader runs it (review lead R2P-3).
- **The other added rows are few**, by section 2's row rule (a row per declared regime and per parameter range within
  a factor 2 of its bound, not every probe instance): about 60 per precision (R2-14's ranges, the faces' twins, the
  long magnets, the strong beams across eta, the 15 registry examples, the backlog's single elements and two short
  lines). Their compile is not measured; at M5's averages (CUDA 0.64 s a regime row and 1.9 s a kind, CPU 0.31 s,
  256-bit 0.7 s, Float64) it is at most about 2 to 3 min per precision, less where a row shares a kernel already
  compiled.

**N = 400, and two workers, one per precision.** The suite's rounding measurement moves out of `elements_tracking.jl`
into two suite files, `test/suite/rounding_float64.jl` and `test/suite/rounding_float32.jl`, each a worker of its own,
so its cost runs beside the critical path instead of inside it; the layout tripwire, `test/suite_minutes.tsv` and CI's
shard assignment follow (a test-infrastructure change, full gate). Estimated from the figures above (pinned, nearly idle
runs; the gate runs eight workers at once): the Float64 worker 13 to 18 min (0.9 to 4.9 min of lazy runs, 3.3 of 256-bit
compile, 4.8 of the arms' compile, 2 to 3 for the added rows, about 0.6 for case L on the CPU, about 1.5 to start), the
Float32 worker 13 to 15 min. One worker for both would come to 22 to 28 min, at the gate's other workers' 27 to 28 and
with no margin for load: hence two. At N = 2000 the lazy runs grow about fivefold (unit M), beyond the wall unless every
declaration and the faster w(z) land. Unit U1 reads both workers' minutes on its first gate, and
`test/suite_minutes.tsv` records them. G at 2000 particles stays judged by the CUDA arm's script on every row but the
`:cpu` ones.

**Where the rest moves.** With `elements_tracking.jl` at about 21 min without its 10.6, the CUDA arm's
`tracking_backend_consistency.jl` gaining G's envT (under 8 s at N = 2000 even if every instance ran its eight, unit M's
envT column), the added rows' CUDA and CPU compiles (at most about 1.3 min per precision at the same averages, in its
own process) and losing the every-count loop, so about 15 to 17 min against its 1800 s guard, and `cuda_validation.jl`
at about 27 to 29 min, the gate's wall becomes the largest of that, `mpi.jl`'s 27.0 and the rounding workers': about 27
to 29 min against 31.9 today, an estimate the first gate replaces. The 10000-particle point with its every-count,
every-turn loop (`elements_tracking.jl:4697-4710`) goes; the split class's 10000-particle point stays (section 4.3).

## 11. The batch's staging

| unit | does | depends on | done when | red first |
|---|---|---|---|---|
| UF | the faces' b0 + kn[1] (section 8) | none | the twins' test green; the fingerprint re-recorded on the moved cases only; the PTC lines cited in the theory note | R1-3's (a) and (b) on the base |
| U0 | the census, measure-only: the triage (full, both precisions, CUDA) on UF's tree with the new instance rows and unit M's seams installed as probes (`M/m_common.jl`), G, X and the untouched check on every instance in today's metric and the new; the survival threshold on FX1's grids, both directions (section 6.3); the per-pass rule's need on its grid (section 5) | UF | the declared list with its bounds at every turn count up to its turns and the coordinates each bounds, the rows the row rule keeps, the no-route list, the instance table's turns, the verdicts the metric moves, the untouched check's reds, the survival threshold, k, the costs; a report | none (measures) |
| U2 | the 256-bit routes in `src/` (section 3: the strong beam's three seams with a faster w(z), the draw seam, the turn-table digest and its refusal's advice, the runtime rows' builder, `ParticleLinear6D`'s BigFloat, the widening through T), `_no_exact_route` | U0 | X runs and verifies on every instance (266 today); the no-route tripwire both ways; the PSD check's probing tests green | an elliptic beam's X refused by a `MethodError`; `M/repro_turntable_bigfloat.jl`'s advice; the leaf check on `rf modulated`, `crab modulated` and the composed line |
| U1 | the reader (section 1: G, X with `C_A(P)` and k from U0, the untouched check, the element-boundary scale, the line rule for declared members), `_lattice_survives` with U0's threshold, the instance table with its `arms` field and the rows U0 keeps, the contract, the removal (section 4.3), the `DeclaredClass`es of U0's list, the tripwires, the two suite files, the docs | U0; integrated after U2, whose routes its green needs | both rounding workers green, their minutes recorded; the parser tripwire finds no removed symbol or old metric key | a synthetic pair beyond 32 x envT; a CUDA arm moving an untouched coordinate by one ulp; R1-1 red in today's metric and A in the new; case L at 16 cells, order 4, red under the turn-end scale; a removed symbol reintroduced |
| U3 | the strong beam's Float64 device algorithm (section 4.2): the candidates measured against the 256-bit w, one function on both backends, the device's algorithm class removed | U2 | every strong-beam instance from eta 0.2 up within G and X with no class; the two `cuda.jl` lines and the backend script's composed line judged by G again in Float64 (section 1, item 5) and the composed line's twin without the beam retired; the near-round rows inside their declaration; the function's device cost recorded | the two-beam line's CUDA arm at 17.2 times the bound |
| U5 | the pre-existing items: the strong long magnets at one pass; the Float32 off-h dipole (a B in both metrics, 1.7 to 4.8 times the bound); R2-14's cause only if U0 finds its instances B in the new metric | U1 | the long magnets' rows alive at their turns; the off-h dipole passes X or reads its declaration; R2-14, only if U0 found a B: its instances pass X or read their declared class (otherwise its row closes on U0's numbers and U5 does nothing for it) | the strong long magnets at 3 turns in the table; the Float32 off-h dipole under X; R2-14's worst instance under X only if U0 finds a B |
| U6 | the warning's survival criterion (section 7) | UF (parallel to U0) | C3o measured on the independent grids and both rings and implemented; the remedy's nst | R1-1's three silent losses and its two warned survivors |

Order: UF first (it moves digests the census would otherwise measure twice), then U0, then U2 with U6 beside it,
then U1 (integrated on U2's tree: without the routes 36 instance-precisions have no route and no declared reason, red
by section 3's rule, review lead R-8) and U3, then U5. `_lattice_survives` and `C_A(P)` are U1's, so the
lattice-magnet declarations' guards and the line rows reach U1 with what they read; there is no separate lines unit.
Each unit in an agent worktree and a depot of its own, integrated by cherry-pick; units touching CUDA-reachable code
(UF, U3, U5) run their device-IR checks and the backend-consistency script on their branch, and U2's draw seam (a
concurrency surface) its thread-count check at four threads. Review: one reviewer, two passes (after U2-U1-U6, after
U3-U5), with the neighbour audit of the routes and the warning. Gate: full, CUDA active, on the batch's final tree
before the push (`AGENTS.md`, the matrix's rows for contracts, CUDA-reachable code, concurrency surfaces, symbol
removal and test infrastructure). Estimate: three sessions, the first UF, U0, U2, U6, the second U1, U3, U5 and the
review, the third the fixes and the gate, with a handoff between each.

## 12. Not measured, questions for the owner, and the defaults taken

**Not measured by this note:** anything on the GPU (the CPU-CUDA readings quoted are the records', unit M's and the
reviewer's); the declared list on today's tree as a whole (unit U0); R2-14's other 29 B's in the new metric (the
reviewer re-read six, at 1 to 3 turns) and the margins at 1 and 2 turns (3 only); C3o off the reviewers' grids; the
drift-kick regimes under X; the patch beyond 0.1 rad at 100 turns, the one A point outside G besides the strong beams in
the triage (385 x / 76.5 x envT), which the census re-measures (the gate judges 1 and 3 turns; a contract at 100 turns
would report it); the untouched check (not prototyped: how many instances it reds today is U0's); the new metric's
effect on the single elements' verdicts (U0); the element-boundary scale on the CUDA arm, with envX, beyond 16 cells or
3 turns, and on any line but case L, the six cells and the lens rows (`N/line_scale.out`: the CPU arm, envX taken as 1);
the per-element hook in `src/` form; the added rows' compile and the two workers' minutes (estimates, section 10); the
cost of anything but the warning's criterion (pinned) and the re-reading of unit M's timings.

**Not measured by unit M** (its report's list): envX at N = 2000 and at 1 turn, estimated as eight times the 256-bit
run (the ratio checked at N = 400, median 1.00); its timings ran on cores 0-3 with other probes on other cores and
without the turn-table, runtime-row and particle-tune seams (14 of 458 rows have no 256-bit time); a reference
consuming the device's own draws; the BBSCL table's device cost; a faster 256-bit w(z); any seam's `src/` form; the
whole triage on `634d7d3` with the seams (the inventory ran 16 particles; only the rows of its four studies ran 2000);
the strong beams at turn counts other than 3; the cause of `whole_line`'s move (not bisected); a second lattice family
for the per-pass fit. **Nor by the reviewer** (its list): the CUDA arm on the sliced case L; C3o on the independent
grids, the rings and order 2; the draw seam under a scoped value with the CPU route's worker tasks (unit M used a
global `Ref`); the turn-table digest over Float64 values and the widening through T in `src/` form; R2-14's mechanism;
the Float32 off-h dipole on the device; the gate's minutes on a real eight-worker gate.

**Questions for the owner** (each with the recommended default):
1. **A declared class keeps a bound on each arm's distance from the 256-bit result beside its CPU-CUDA bound**, both
   judged at every turn count up to its turns, on the coordinates it bounds (section 4.1): the policy keeps these
   classes; the exact bound is new, since X would otherwise read every declared instance red. Default: yes.
2. **The CUDA split class** (`measure_execution`'s, CUDA against CUDA across kernel shapes) is not touched by this
   batch but for its own point check (section 4.3); moving it to the generic rule (a split within 32 x max(envT, 1),
   envT on the same beam) is a later row. Default: keep it; open the row.
3. **The contract judges G only**, never X or the untouched check (no 256-bit build of a caller's line). Default: yes.
4. **The exact check on CI** (no GPU): the rounding files' CPU halves (the CPU arm's X and untouched check) run there
   and their CUDA halves skip loudly. On this host at N = 400 that is about 1.4 min of 256-bit runs (envX not
   counted; the lazy reader's runs with the strong beams declared come to 2.1 min, both arms), 3.5 min of their
   compile and up to 3.3 min of the CPU arm's; CI's runner is slower (`mpi.jl` 61.3 min there in run 524 against 27.0
   on the local gate, section 8 of the handoff `dbb3c88` carried and the ledger archive's CI table; 45.5 min in run 525
   on the same `src/`, so 61.3 was partly the runner), so the shard's minutes are read from the first CI run (review lead
   R-17). Default: yes.
5. **The warning's scope at integrator order 2:** default order 4 only, as decided at plan step 9d; unit U6 measures
   order 2 on the same grids and opens a row if it finds silent losses. (Answered 2026-12-11 at the second session's
   interview, `../HANDOFF.md` section 8, answer 2: U6 found 103 silent losses at order 2; the warning widened to order 2
   with the same criterion, measured there first, unit U7.)
6. **The fingerprint's CUDA arrays** stop being a bitwise claim across trees and are judged by G per tree; the CPU
   arrays stay bitwise. Default: yes.
7. **CPU-CUDA bitwise pins outside the classes** (the straight drift's radicand, `elements_tracking.jl:10407`; the
   emittance interface's beam): kept where the bitwise result is a designed spelling (`_mul_rn`, one `fma`) or a
   counter-RNG identity; the others re-pointed to G. Default: as stated.
8. **The strong beam's algorithm (answer 8)**, section 4.2: one w(z) accurate to Float64 on both backends, chosen and
   costed in the batch (unit U3), the device's Float64 algorithm class declared at every eta until it lands; the
   Float32 bounds gone (both arms fit as run; the device's margin is 1.1 at eta 0.05); BBSCL's tabulated form not
   adopted (Float32-grade), its row closed. Default: as stated.
9. **The Float32 drift-kick dipole off h** (section 6.4), a B in both metrics (1.7 to 4.8 times the bound): rewrite
   in the batch where the cause is the design (unit U5), else a `DeclaredClass` with its row. **R2-14** (section 6.1),
   the Major you took into the batch with answer 3, is likely an artifact of today's per-turn scale: on the six
   instances re-read it reads A in the adopted metric (0.07 to 0.81 of the bound). The census re-reads all 35; U5 works
   on it only if it finds a B there, and otherwise its todo row closes on the census's numbers. Default: as stated, a
   declaration rather than a delay where a B remains.
10. **The contract's metrics** `:rounding_class_*` renamed `:rounding_*` with no alias (decision 6), the old keys in
    the removal tripwire and their two defaulted readers indexing the new ones. Default: yes.
11. **The Float32 reference** (section 3): the T instance's parameters rounded to T, then widened, so X measures the
    arithmetic alone; the parameters' rounding (half of case L's Float32 distance at 20 turns) reported by the triage
    and documented, not judged. Default: yes.
12. **The metric and the per-pass rule** (sections 1, 5): ulps of the element-boundary scale (the largest |c| of the
    256-bit reference at the input and every element exit up to t), which reads R1-1's dip and R1-7's and case L's
    end scales as what they are, and `C_A(P) = max(64, k sqrt(P))` times max(envX, 1), P in element specs, k = 16
    (the lines measured need at most 6.0 in Float64 and 9.85 in Float32, a margin of 1.6, the need rising with the
    turns); the census's 10- and 20-turn points decide k before it lands. The policy's item 7 (line cancellations NOT
    JUDGED) closes: the lens rows are judged and pass. Default: yes.
13. **The strong beam near round in Float64** (section 4.2): a declared B from the near-round switch's edge to eta
    about 0.1 (guard at 0.2), the Faddeeva difference's cancellation, both arms, G holding, with its own row for a
    cure reaching eta 0.1; rows across eta in the instance set. Default: yes, declared.
14. **The untouched check** (section 1, item 4): kept, derived from the exact map, in the suite's reader only, and on
    a declared instance's coordinates its declaration does not bound. Default: yes.
15. **A line holding a member whose declaration bounds CPU against CUDA** (section 1, item 5): G NOT JUDGED and named
    with the member and its row, in the suite and the contract alike, rather than a bound composed over members. Until
    unit U3 lands that is, in Float64, the two `cuda.jl` strong-beam lines, the backend script's composed line and any
    user's line holding an elliptic strong beam; and any line holding a quarter- or half-turn bend, in the precisions
    its declaration bounds, U3 or not. The CUDA arm keeps a composed-line G check meanwhile through a Float64 twin of
    the composed line without its strong beam. Default: yes.

**Engineering defaults taken:** the lazy envelopes (an envelope is run only where the difference exceeds the factor);
a declared instance runs no envelope; X's metric moved from the triage's `distance`, the scale passed in; the
element-boundary scale recorded inside the reference's run; the 1-turn judgement a snapshot of the instance's run;
the reference verified in 256 bits before X counts, its leaf check strict; the widening through T done in
`_cross_backend_in_precision` itself; the PSD check as a Cholesky, its probing tests run first (the reviewer's second
check: the same verdicts, BigFloat and ForwardDiff duals carried, `R/r_cholesky_psd.out`); the draw seam as a scoped
shadow type; the row rule by branch and by parameter range within a factor 2; the `arms` field and case L on the CPU
alone; the stale-declaration tripwire on the inside instances; the frozen-point kinds' registry examples and the
triage's backlog in the instance set; the survival check's five probes, its threshold the census's; the rounding
testsets in two suite files, one per precision, at N = 400; one `_no_exact_route` hook with a routed default and no
method today; C3o's n = 30 and margin 2 as the starting point U6 re-measures; the names `_rounding_instances`,
`DeclaredClass`, `_declared_class`, `_no_exact_route`, `_lattice_survives` (proposals; the batch may rename them
consistently).
