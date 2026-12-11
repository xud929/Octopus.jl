# Author N brief: the design note of the rounding policy's simplification batch (2026-12-11)

You write ONE document: `docs/design/rounding_simplification.md`, the design note the rounding policy's
simplification batch needs before any code moves (`docs/design/rounding_policy.md`, section 7: "a batch with a design
note first"). Octopus is a Julia accelerator-physics package; the repository is the main checkout
`/cfs/ad/dxu/Library/Julia/Octopus` (you work there, no worktree). Read `AGENTS.md` first. You write only that note
(and scratch files under `/tmp/claude-octopus-sn/N/`); you never edit any other tracked file, never commit, never
push. The coordinator edits `docs/todo.md`, the ledger archive and `docs/HANDOFF.md` in the same checkout at the same
time: do not touch them. The note is markdown; the batch that implements it is a later session.

## What the owner has decided (binding; quote, do not reopen)

- **The policy, adopted 2026-12-08** (`rounding_policy.md`, status block and section 6): CPU against CUDA within
  `32 x max(envT, 1)` per precision and turn count, envT measured by the reader on the same beam (eight perturbed CPU
  runs); each backend within `C_A = 64 x max(envX, 1)` of the 256-bit result wherever a route exists; `X_C = 1024`
  (beyond it category C, judged by observables at three times the seed-to-seed spread). Section 7: the A-category
  per-element bounds go (most of the 64 declarations, the regime literals and the 21 edge constants that keep each
  bound tight), replaced by the generic CPU-CUDA rule and an exact-reference check per kind; per-element classes kept
  only for the B items until their formulas are rewritten and for the strong beam's algorithm class; the CPU stays
  bitwise for refactors and thread counts (a determinism claim); no CUDA bitwise claim across kernel shapes.
- **The answers of 2026-12-08** (quoted in the `todo.md` row "The rounding policy's simplification batch"): (3) the
  rule above; (5) case L's accumulation gets a rule per element pass derived by this note from two measured line
  lengths; (8) the elliptic strong beam keeps its two-Faddeeva algorithm class until the 256-bit route exists, then one
  algorithm or two is decided here with each algorithm's distance from exact in hand, with the BBSCL tabulated-Faddeeva
  row.
- **The answers of 2026-12-11** (`docs/HANDOFF.md`, section 8; the `todo.md` rows carry them):
  1. The order-4 drift-kick large-step warning's trigger becomes a **survival criterion with its grid** (not
     q = `abs(g) * abs(h - b0) * (L/nst)^3 > 0.25`), judged against the `:exact` twin: this note designs it (row "The
     large-step warning's trigger ...": the review's grids, the candidates, the caution that one element repeated many
     passes is its own optics).
  2. The pole faces and the dipole fringe read **b0 + kn[1]** (PTC's total `bn(1)`), confirmed against PTC's source
     before it lands; the `:exact` and `:drift_kick` twins then equal (row "The faces' dipole ..."): this note places
     it in the batch and says what confirms it (find whether a PTC source tree is on this host; if not, say what must
     be read and where).
  3. The batch takes in **all three** items of the row "The `:exact` curved body's class off the curvature ...": the
     `:exact` body's class violated off the curvature with a gradient (Major), the class point of strong long magnets
     (unstable there), and a **survival check in both planes for every lattice-magnet class**; plus that row's item (3),
     the drift-kick dipole-alone branch's margins.
  4. The fresh design formation's cost is accepted (not this note's subject).
- Standing rules: `AGENTS.md`'s invariants (derive, do not hand-copy, with a coverage tripwire; loud beats silent; a
  check only counts while it executes; contracts verify, policies decide; never claim before it exists); the owner's
  decision 6 of 2026-12-05 (no deprecate-and-keep: a replaced spelling is removed and refused by name);
  `docs/experiences.md`, "Standing decisions" (`AGENTS.md` gets no rounding text: the owner declined it on 2026-12-08;
  the policy is reached from the guides and `docs/README.md`).

## Read (in this order; more only where a section of the note needs it)

1. `docs/design/rounding_policy.md` whole.
2. `docs/todo.md` rows: "The rounding policy's simplification batch", "Moderate cancellations the rounding triage
   found", "Small observations of plan step 9b" (items 6 and 7), "The large-step warning's trigger ...", "The faces'
   dipole ...", "The `:exact` curved body's class off the curvature ...", "Small observations of plan step 9d",
   "Borrow from BBSCL ...".
3. `docs/history/designs_at_compile_2026_12_10.md` sections 2, 3, 5 and 7 (and its evidence's README for the
   reviewers' probes: `warnsplit.jl`, R1's `warngrid.jl`, R2's `warnexact`, `edgecc.jl`).
4. `validation/rounding_triage.jl`, lines 1 to 200 (the instrument the rule comes from).
5. The blast radius, which you inventory yourself from the code (file:line, every reader): `_tracked_rounding_class`,
   `_cross_backend_judgement`, `_cross_backend_rounding`, `_rounding_class`, `CrossBackendRounding`, the regime table
   `_cross_backend_regime_instances`, the `_ROUNDING_EDGE_*` constants, `_MEASURED_LINES`, the parser tripwires on
   regime literals, in `src/track/Track.jl`, `src/contracts/Contracts.jl` (`ElementTrackingBackendConsistencyContract`),
   `src/elements/*.jl`, `test/suite/elements_tracking.jl`, `test/suite/cuda.jl`, `validation/tracking_backend_consistency.jl`,
   `validation/lattice_cells.jl`, `validation/gpu_line_segments_split.jl`, `validation/lattice_magnet_fingerprint.jl`,
   `measure_execution`'s split class. Count what goes and what stays.
6. `docs/experiences.md`, the lessons from "A cancellation between two maps is cured by a design they share" to the end
   of "Small lessons of plan step 9d" (about 200 lines); `docs/guides/contracts_and_analyses.md`;
   `docs/design/testing_lanes.md` sections 3 and 6.

## What the note must contain

A status block (proposed; the decisions it rests on, quoted with their dates); then, each with its reasons and the
numbers it rests on:

1. **What a reader judges after the batch**, per instance and precision: the generic CPU-CUDA rule, the exact check,
   the "no route" marking, category C; where envT and envX are measured (the suite, the CUDA arm, the contract), at
   what particle count and turns; what a violation prints; the loud forms (an unmeasured or unrouted instance is
   named, never silently passed).
2. **The instance set**: which instances the gate judges (every registered kind's class point; which regime rows stay
   as instances once their bounds go; whether the edge constants survive as regime limits of the exact check or go);
   how the set is derived from one source with a tripwire.
3. **The 256-bit routes** per kind: which exist, which the batch adds (the strong beams; the drawing kinds; the other
   no-route rows) and how (from unit M's report: below).
4. **What stays a declared class** (the B items, named; the strong beam's algorithm class or its replacement under
   answer (8)), and the removal of the rest, counted, with the refusals or tripwires that keep a removed thing from
   coming back silently.
5. **Lines**: case L's rule per element pass (answer 5) from unit M's two-length data; the `whole_line` of the
   fingerprint (9b observation (7)); `_MEASURED_LINES`.
6. **The three pre-existing items** (answer 3) and the margins: what the generic rule already absorbs and what still
   needs a regime, an edge or a rewrite; the strong long magnets' class point (a stable point chosen how); the survival
   check in both planes for every lattice-magnet class (what it reads, against what, where it runs).
7. **The warning's survival criterion** (answer 1): the candidates (for instance the integrator's design-orbit
   departure per step from the stored full-kick design, `P_end` / `X_end`, against the exact map's), the grid it is
   judged on (the reviewers' grids, both directions: silent losses and false alarms, the `:exact` twin as control),
   what the batch measures before choosing; you may run short CPU probes (below) to test a candidate on the existing
   grids, and say which ran.
8. **The faces' b0 + kn[1]** (answer 2): what changes, where, what confirms PTC's convention, the twins' test.
9. **The blast radius**: every reader and pin, file:line, with what happens to each.
10. **Gate time** before and after (unit M's M5), and where the new cost runs (which worker; the CUDA arm).
11. **The batch's staging**: units, their order and dependencies, worktrees, what each unit's done means, the
    regression tests shown red first, the review, the gate (full, CUDA active), the estimate.
12. **Not measured / open questions for the owner** (each with the default you recommend), and the engineering
    defaults you took.

Write the note in the repository's style: plain sentences, numbered sections, every number with its source
(record, probe, row), no marketing words, no hand-copied lists the code can derive (point at the source instead).
Keep it as short as its content allows (the policy note is 233 lines; this note may be longer, but every paragraph
must be needed by the batch's implementers).

## Unit M (the measurements)

A measuring unit runs in parallel (its brief: `result/simplification_note_2026_12_11/brief_M.md`; read it to know
what is coming: M1 the strong beams' 256-bit route and answer (8)'s numbers, M2 the drawing kinds, M3 the other
no-route rows, M4 case L at two line lengths, M5 the gate cost). Write every section that does not need its numbers
first, with a clearly marked placeholder (`<<M1>>` etc.) where they go; the coordinator sends you its report by
message when it lands, and you then complete the note. Do not duplicate its measurements.

## Probes

You may run short CPU probes with the wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_note_2026_12_11/bin/jl-N`
(a depot of its own; `--project=/cfs/ad/dxu/Library/Julia/Octopus`), probe files under `/tmp/claude-octopus-sn/N/probes/`
(write them with the Write tool), outputs beside them, pinned `numactl --physcpubind=40-47 --membind=0` for any
timing. No GPU (unit M has it). Each probe's first lines say what it measures and how it is run. The coordinator commits
them as evidence.

## Report

When the note is complete (placeholders filled), your FINAL MESSAGE carries: the note's path and line count, a
section-by-section summary (five lines at most each), the engineering defaults you took, the questions for the owner
(each with your recommended default), the probes you ran (paths, results), and what you did not verify. If the
harness refuses your Write of the note, the final message carries the note's full text instead.
