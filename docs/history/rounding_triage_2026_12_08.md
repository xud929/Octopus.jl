# The rounding triage (plan step 8b), 2026-12-08

The owner's request at plan step 8 (2026-12-08): "next session, let us consider the rounding issues of divergence at
only a few ulps ... not putting too much effort on such things, however, at some time, the disagreement means some
design issues". Carried out under the handoff the owner approved on 2026-12-08 (`../HANDOFF.md`, section 8), with
the work of the owner's answers 11 and 18 to plan step 8's questions beside it. The policy the session wrote is
[`../design/rounding_policy.md`](../design/rounding_policy.md) (proposed); its numbers are in
[`rounding_triage_2026_12_08_evidence/`](rounding_triage_2026_12_08_evidence/).

## 1. The interview and CI run 519

The handoff's state was verified as recorded with no difference (`main` level with `origin/main` at `c5b581a`, the
tree clean, the worktrees the main checkout and `paper-cpc`, no job). CI run 519 (id 48123186671) on `c5b581a`:
green, six shards and the accounting job, 49 min 58 s. The owner first asked whether the questions had already been
answered (by the owner or a record); the session restated them with what the code does today beside each
recommendation, and the owner approved every recommendation (`../HANDOFF.md`, section 8): plan step 8's eighteen
questions (answers 11 and 18 in this session; 5 to 7, 10, 13, 15 to 17 later rows; the rest no work), the triage's
categories and rule, its generic bound measured and proposed, the simplification a later batch, the `AGENTS.md`
wording drafted for the next interview, C's tolerance three seed spreads, the setup as written, the push after the
green gate.

## 2. The work

Two units in agent worktrees at `c5b581a`, each with a depot of its own (`result/triage_2026_12_08/bin/jl-<unit>`),
at effort high; the coordinator wrote the inventory, the T1 pass, the luminosity note and the policy note.

**The inventory and T1 on the recorded classes** (coordinator; `class_census.jl`, `class_census.tsv`): 187
cross-backend classes over the registry kinds at their examples and the 153 regime rows (168 measured, 19 beyond
their measured range; `thin_strong_beam` is a strong beam's stored kernel, not a line element, and has none), 31 `_cross_backend_rounding` methods, 64 `_rounding_class` declarations, 14 wrappers, 21
`_ROUNDING_EDGE_*` constants; Float64 bounds 0 (21 classes), 4 to 64 (76), 128 to 512 (27), 1024 to 8192 (38),
32768 and 65536 (6). Their gate cost on plan step 8's gate: the class testset 8 min 53 s of `elements_tracking.jl`
(25.7 min, the gate's longest worker); the CUDA arm's `tracking_backend_consistency.jl` 661 s, `lattice_cells.jl`
175 s, `gpu_line_segments_split.jl` 70 s. Precision scaling on the bounds (Float32 over Float64, each in its own
ulps) within a factor of 16 for all but 18 classes: 17 with a strong beam not round where the kernel evaluates it
(8192 or 4096 against 64 to 256, the two-Faddeeva algorithm class) and a bend at the quarter-turn edge (65536 against
1024).

**Unit TS** (`1a6495f`), the triage script `validation/rounding_triage.jl`: every registered kind at its class
point, the fifteen moved registry examples, the 153 regime rows and 22 backlog instances, Float64 and Float32, on
the gate's 2000 particles at the class's turns and 400 at 1, 10 and 100 turns: each backend's distance from a CPU
256-bit evaluation (checked three ways that it ran in 256 bits: every float leaf a BigFloat, a 2^-180 input change
seen below 2^-100, a 512-bit run on 16 particles), two envelopes (envX, the +-1-ulp inputs tracked exactly; envT,
tracked in the precision), each backend against itself, precision scaling, turn growth; the categories by a rule in
its header (C_A = 64, X_C = 1024, the T1 window 16). Full run 2036 s: A 390, B 58, F 2, no C, D or E. Its quick mode
(five instances, about 2.2 min) joins the gate's CUDA arm. The results are the policy note's section 5; the
design signals:

| | instance | from the 256-bit result, ulps of scale (Float64 / Float32) | note |
|---|---|---|---|
| B | a weak bend's z through `dphi / b0` | 1e-5 rad 282 / 149; 1e-7 45817 / 14595; 1e-9 2.69e6 / 8.06e5 | CPU and CUDA equally far (CPU-CUDA 1 to 3); the Float32 class violated at its point at 1e-5 (147 against 128) |
| B | the drift-kick body (`bend_model = :drift_kick`) | px 2997 / 3131 (`:exact` 2.3) | px rounded at eps(sin(hL/nst)); the class violated at its point: CPU-CUDA px 607 / 788 against 128 (no regime row ever ran the model) |
| B | a bend turning a quarter or half turn per pass | x 5619 to 13670 | inside its declared 65536 |
| B | pitched frames, 1 and 10 mrad | 150 to 8566 | inside 2048 / 32768 |
| B | 1 cm translations | 170 to 761 | `x + dx - dx` rounds x at eps(1 cm) |
| B | the solenoid near pi per step; damping inside dispersion maps | 77 to 131; 126 / 140 | moderate |
| B | plan step 7's lens compositions (R1-1, R1-7) | 434 to 813 | a cancellation of the line, kept NOT JUDGED |
| B | a faced bend tilted 0.3 rad (`_rot_xz`), Float32 | z 110 (Float64 17.3) | its Float32 class undeclared |
| B | case L, 81 elements, 3 turns | 78 / 154 against 66 / 106 | an accumulation over 243 passes; CPU and CUDA equally far: the CUDA residual is a reorder (A) |
| F | the elliptic strong beam | CPU-CUDA 228 to 1332, no 256-bit route | the known two-Faddeeva algorithm class |
| F | the counter RNG for BigFloat | a StackOverflowError | `octopus_uniform01(..., ::Type{T})` recurses for T other than Float32/Float64 |

Plan step 8's backlog answered: the plain radicands of `_patch_map` and `_rot_xz` A wherever measured (2.6 to 17,
the Float32 tilted bend aside); the solenoid-patch-drift split residual A (each split 4.5 to 4.9 from exact, the
one kernel and the CPU 4.6 to 5.8); the boosts at 0.06 to 0.3 rad A (2.4 to 4.3); faces at 0.7 rad A (1.7 to 11);
the exact fringe at FINT*HGAP 0.01 to 0.2 A (4.5 to 7.7); the frozen example points: no class would move at the
new examples, the two strong beams moving from the round to the elliptic regime and staying inside it. No 256-bit
route for the strong beams (`eigvals(::Symmetric{BigFloat})`, `erfcx(::Complex{BigFloat})`), the drawing rows, the
turn-table cavity and the runtime rf rows.

**Unit CP** (`a080d3a`), the owner's answer 11. On `c5b581a` a strength-route cavity stored only `gamma0`, so the
beam check's species half could not reach it: built on 275 GeV protons (gamma0 293.09) every declaring kind (thin
ring, thin accelerating, PTC ring, PTC crab) was accepted on an electron beam of the same gamma. Now `reference =
ReferenceParticle(...)` on the strength route stores the reference's `mc2` and `charge` beside `gamma0`, the flat
spelling (`mc2`, `charge` default 1, beside `strength` and `gamma0`) stores the same numbers (the class form and the
keyword rebuild hand the friendly constructor its own stored form, so it must accept it), one rule judges the stored
particle for both families (`_strength_route_particle_message`) at every door, and the beam check refuses another
species by name with remedies that run. A bare `gamma0` still names no particle (pinned, documented). The compiled
cavity is field-equal and one turn bit for bit with and without the particle, both precisions, all four kinds. Red on
`c5b581a` at the species assertion of every kind; green 192/192. The unit's own neighbour walk found and fixed a
defect of the change before it landed (a Float32 `mc2` on the strength route widened the energy tolerance,
`_declared_reference_eps`; red 8 failures, then green).

**The luminosity note** (`eb0a52b`, coordinator), the owner's answer 18: the held mesh's bias (mean luminosity
0.099 % higher at t = 19.5, the spread 3.9 % smaller, the proton footprint equal to 0.05 % of the beam-beam tune
shift, plan step 8's unit ST) stated in `PICPoissonSolver`'s docstring and `../current_runtime.md`.

**The policy note** (`0b71eac`, coordinator): [`../design/rounding_policy.md`](../design/rounding_policy.md), status
proposed.

## 3. The neighbour audit

No reviewer ran (the approved setup: no class and no kernel changed). Unit CP's walk covered every reader of the
stored keys and found its own defect (section 2); the coordinator re-walked every `mc2`/`charge` reader in `src/`
(`_prepared_rf_shape` and `_cavity_dependence` in `ReferenceRamp.jl`, `_ptc_chain_gamma`, `_ptc_reference_pair`,
`_rf_normalized`, the effectiveness contract's cavity moves): each is gated on the voltage route (`e0` or a voltage
key), so a strength-route particle reaches only the species check. Unit TS changed no `src/` file; its neighbours are
the CUDA arm's testset (which derives the script from its GATE-CUDA-ARM line, 212 pass extracted) and
`validation/README.md`.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The triage's quick mode joins the gate's CUDA arm (about 2.2 min of a worker that took 20.9 min; the other
  workers set the wall): a GPU-only script outside the arm rots.
- The two class violations found at their points (the drift-kick body, the Float32 weak bend at 1e-5 rad) are
  recorded as `../todo.md` rows, not patched in this session: the owner's rule sends B items to design fixes, and
  either fix (a composed formula, or a regime of its own with a measured row) moves a class.
- The counter RNG's BigFloat recursion (an F that is a crash) is a `../todo.md` row, not fixed here (outside the
  triage's scope; the fix is a refusal by name or a widened draw).
- The triage's evidence: the table, the full and re-classification logs, the quick log, the gzipped TSV of every
  coordinate and three probes committed; the 935 kB records file (Julia's Serialization, version-bound) left in the
  unit's scratch: regenerable by the full run.

## 5. Measurements

Every number of sections 2 and 3 is in the evidence directory: `class_census.tsv` (the classes), the triage's
`rounding_triage_full.log` and `rounding_triage_table.md` (one row per instance and precision),
`rounding_triage.tsv.gz` (every coordinate, the T4 series included), `rounding_triage_reclassify.log` (the committed
script re-classifying the run's records: the same table, plus the generic-bound tally), `rounding_triage_quick.log`,
`class_violation.jl`/`.log`, `dk_probe.jl`/`.log`, `rng_big.jl`/`.log`. The full run used the RTX 4500 Ada at
`--threads=8` without bounds checks (the quick mode ran under the gate's flags).

## 6. The gate

The first full gate, started on `673e6d6`, was stopped by the coordinator about three minutes in, before any worker
finished: the evidence directory that commit added had no `indexed-wholesale` marker in `../README.md`, which
`core.jl`'s index tripwire (it walks every file under `docs/`) would have failed. The marker and the policy note
landed in `0b71eac`; "Architecture integrity" (49/49) and the two source sweeps (Core.Box 5/5, detached docstrings
11/11) ran extracted on that tree first.

The full gate in its parallel form, CUDA active (the RTX 4500 Ada), on `0b71eac` (tree `223b18b`), 21:53:08 to
22:22:52 UTC: **green**, 28 workers `ok`, 814 testset units each exactly once (0 exactly-once violations),
176,259 passes, 0 failed, 0 errored, 1 broken (the standing mark in `lattice_machine.jl`), wall 29.1 min; no lane
skip. The CUDA arm ran every derived script with exit 0, `validation/rounding_triage.jl`'s quick mode among them
(149.2 s); the class testset took 9 min 15.5 s of `elements_tracking.jl` (27.7 min, the longest worker); unit CP's
testset 192/192. The log stays in the main checkout (`result/triage_2026_12_08/gates/full_gate_0b71eac.log`). The
markdown-only commit carrying this record, the ledger, the lessons and the next handoff ran the fast lane on its
own tree before the push (the handoff names the result).

## 7. Questions for the owner (the next handoff asks them)

1. The policy note (`../design/rounding_policy.md`): adopt it as written, or with changes? Its generic bound:
   CPU-CUDA within 32 x max(envT, 1) (holds at every A point but the strong beam's algorithm class and a patch beyond
   its measured angle at 100 turns), or the starting 4 x (94.2 % of the Float64 points, 98.6 % of the Float32), or
   16 x? Each backend within C_A = 64 x max(envX, 1) of the 256-bit result, X_C = 1024?
2. The `AGENTS.md` invariant (and, if wanted, the routing row) of the note's section 8, word for word.
3. The simplification batch (section 7 of the note): when, and with which bound.
4. The triage's quick mode in the gate's CUDA arm (taken, about 2.2 min): keep?
5. Case L at 3 turns sits just over C_A (78 / 154 against 66 / 106), an accumulation over 243 element passes:
   should the exact-reference rule scale with a line's element passes?
6. The drift-kick body: rewrite the body from small quantities (as the faces' `_composed_px`), or a regime of its
   own with a measured row and bound first?
7. The weak bend: rewrite `dphi / b0` in the weak-field regime (its Float32 class violated at 1e-5 rad).
8. The elliptic strong beam's two Faddeeva algorithms: keep the algorithm class, or one Faddeeva on both backends?
9. Unit CP: the flat spelling (`mc2`, `charge` beside `strength` and `gamma0`) is now legal with the meaning of
   `reference = ...`: keep it public, or legal but documented only as the stored form?
10. Unit CP: a bare-`gamma0` strength cavity tracked under `execute!(task, beam)` names no particle: warn once
    (naming the missing species check), or stay silent as documented?

## 8. Ledger

Closed into the archive: "Rounding triage: few-ulp divergences against design signals" (done: the table committed,
the backlog classified, the note and the wording drafted) and "Plan step 8's questions for the owner" (answered;
11 and 18 done here, the rest moved to their rows on 2026-12-08). Opened: "The rounding triage's questions for the
owner"; "The weak bend's z: `dphi / b0` far from exact on both backends"; "The drift-kick body: px far from exact,
its class violated at its point"; "Moderate cancellations the triage found"; "The counter RNG recurses for
BigFloat"; "The rounding policy's simplification batch". The plan of record's step 8b done.

## 9. Not verified

The full triage ran without bounds checks; only its quick mode ran under the gate's flags, and it ran inside
`Pkg.test`'s CUDA arm only at this session's gate. No 256-bit reference for the strong beams, the drawing rows, the
turn-table cavity and the runtime rf rows. envX at the class's turns only. The operations behind the moderate B items
(pitches, translations, the large-angle bend, the solenoid, damping in maps, case L) were not traced at 256 bits.
CP's change: no CUDA run (no device-reachable code changed); the embedded TOML in a run artifact now carries the
particle of such cavities, not measured. The gate time the simplification would save is not measured.
