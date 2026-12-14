# The turn-value design note (2026-12-13): plan step (10), the turn-modulation redesign proposed

Plan step (10) of the owner's plan of record ([decisions of 2026-12-04/05](owner_decisions_2026_12_05.md), decisions 7,
8, 9a, 11 (3), 12, 15, 18 and 20), moved here by the owner's answer 1 at the faces' offset session's interview and
approved at this session's ([handoff](../HANDOFF.md) of `3d68b15f`, section 8, committed `0c76ccd6`). A design session:
the note [`design/turn_values.md`](../design/turn_values.md) proposed, its questions for the owner in its section 11 and
the next handoff; nothing implemented. Evidence:
[`turn_modulation_redesign_note_2026_12_13_evidence/`](turn_modulation_redesign_note_2026_12_13_evidence/README.md).
Predecessor: [the faces' offset session](faces_offset_horner_2026_12_13.md).

## 1. The interview and CI run 532

Section 1 of the handoff of `3d68b15f` verified (`main` level with `origin/main` at `3d68b15f` after a fetch, the tree
clean, the main checkout and `paper-cpc` the only worktrees, no job of the session's running, the GPU idle, the last
session's scratch and depots present), with two differences: CI run 532 (id 49167567579, `3d68b15f`) was still running
at the interview (shards 2 to 6 green, shard 1 in its `mpi.jl`), and `/tmp` had 10 GB free. CI run 532 came back green
after the interview: 68 min 28 s, six shards (41 min 17 s to 68 min 7 s) and the accounting job; `rounding_float64.jl`
20.6 and `rounding_float32.jl` 16.8 min against run 531's 25.0 and 14.0; `mpi.jl` 63.2 against 46.2, the runner's (the
faces' offset session touched nothing MPI reads); recorded in the ledger archive's CI table (`0c76ccd6`). The faces'
offset session's `/tmp/claude-octopus-fh/` and depot `fh-CI` were removed then (`sb1-CO` kept).

The owner's answers, one interview: (1) step (10) with the handoff's setup (the coordinator writes the note, read-only
explorers survey the code while it is written, one reviewer at xhigh before the handoff); (2) the Horner loop's trade
kept at the rule's verdict, neither `uq` nor `q` adopted, the 40% accepted (the row closed into the archive); (3) a
misaligned line whose wrap is its only declared op read as a declared instance, in a later batch (RV4-9, the row kept
open); (4) the push once the fast lane is green on the final markdown-only tree; the old scratch removed after CI run
532; (5) the Perlmutter harness not run, carried.

## 2. The work

Base `0c76ccd6` (the approval, CI run 532, the owner's answers in the ledger). No worktree, no `src/` or `test/`
change.

### 2.1 Three read-only surveys

Three explorer agents read the tree at `3d68b15f` in parallel with the reading list, each with a narrow brief, and
reported with anchors ([`explorers/`](turn_modulation_redesign_note_2026_12_13_evidence/explorers/)): E1 the
turn-modulation runtime (`src/elements/turn_modulated.jl` and its callers: the wrapper, the rules, the keys, the per-turn
path, the recorder, the interplay with the ramp, knobs, MPI and strong-strong, the options, the seams); E2 the knob
system, the reference ramp and its two routes, the strong beams' derived scales and the RF cavity; E3 the turn loop and
its order of operations, the execution policies and the effectiveness-contract pattern a new policy option follows, the
strong-strong loop, the run artifact, the tests and baselines, MPI. The coordinator checked by reading the claims a
decision rests on (the offset arithmetic, the RNG keys, the >128-entry fallback, the fast loop's docstring, the
derived-scale formula, the compile entry's wraps, the beam-against-cavity check's closure).

Three findings changed the design or its plan:

- **The strong beams are mutable** host objects with device views built at each adapt and a workspace keyed by the
  element's identity (E2): a per-turn rebuild would allocate a workspace per turn, so the note's realiser for them
  writes the derived scalars in place (D4).
- **The knob evaluator takes a lock and builds an `Any[]` per call node** (E2): a per-turn value cannot go through it,
  so the note lowers each dynamic expression to a typed tape (D8).
- **The crab-noise baseline's digests are not recorded as such** (E3, confirmed): `validation/crab_cavity_noise_response.jl`
  computes its FNV digests at run time and compares within the run, the example's suite lane checks no digest, and the
  only committed bitwise digests of modulated runs are the API migration preservation instrument's white-noise crab
  and RF fixtures and the ramp preservation instrument's. The handoff's "the crab-noise baseline's digests are
  recorded" was wrong; the note makes recording them the redesign's stage 0, before any change.

Two defects of the current tree, found by E1 and confirmed: `update_line` on a line of more than 128 entries falls back
to `_update_line_host`, a `Vector{Any}` and a splatted `Tuple` per turn, wrapped or not (measured below; widened by the
review's RV5-10), and `_fast_tracking_path`'s docstring says the fast loop skips the host-side `update_line`, which it
calls. Both are a new `docs/todo.md` row, placed in the redesign's
stage 1.

One handoff item was already done: the beam-against-cavity reference check, listed among the items the redesign
carries, was closed on 2026-12-08 by plan step 8 (`92d10a8`, `62c5aa2`, `0cc2c44`; the owner's answer (9) at its
interview took it out of step (10)). The note keeps it (D13).

### 2.2 The cost probe

[`probe_costs.md`](turn_modulation_redesign_note_2026_12_13_evidence/probe_costs.md) (its source and output, kept as
markdown so the session's tree stays markdown-only), one thread, NUMA node 1, on `3d68b15f`: the per-turn costs the
note's decisions rest on (section 5 below). Its first version captured untyped globals in its closures and read 64 to
112 B per call and up to 8 times the time where the typed calls allocate nothing; the second, inside functions, is the
one the note quotes, and both outputs are kept. After the review, probe L measured `update_line` on long lines of
plain drifts with no wrapper, inside a function.

### 2.3 The note

[`design/turn_values.md`](../design/turn_values.md), proposed: one value language (a turn-source leaf in the knob
expression language, program knobs), sources as pure functions of the turn, the static/dynamic split at compile with a
nominal base element, one realiser per kind shared with its compile (the refreshed element bitwise a compile at the
turn's values), the reference a turn value read at the element's position (7a in stage 1, 7b in stage 4), one wrapper
free of the sources' types, Float64 evaluation with one conversion, the turn-value plan with lowered tapes and
`turn_value_buffer`, the record of realised values (superseding `turn_modulation_record.md` D3), explicit stream ids and
a cell-level sharing check, names in every label, spectral sources in a cache of their own with decision 20's DC bin,
the reference program a task option over a program knob (the beam numeric); every carried item placed (its section 5), the migration with the spellings that
reproduce today's Float64 arithmetic, the baseline recorded first, the cost table, the verification plan (T1 to T13),
the staging 0 to 7, and (after the review) eleven questions.

## 3. The review

Independent, at xhigh, on the draft in scratch, with the binding decisions and the code named and its conclusions not
given ([report](turn_modulation_redesign_note_2026_12_13_evidence/review/RV5_report.md), its
[probe](turn_modulation_redesign_note_2026_12_13_evidence/review/probe_rv5.md)): 20 leads, 1 Critical, 12 Major, 6
Minor, 1 Note. Every lead was checked against the code by the coordinator (RV5-1, -2, -5 (a), -7, -10 and -13 read at
their anchors; RV5-10 re-measured inside a function, probe L, because the reviewer's probe read a non-const global) and
folded into the note before the handoff:

- **RV5-1 (Critical): the ramp's program cannot live on the beam.** A `Beam` built on a knob-given reference resolves it
  at construction (`_numeric_reference`) and `_transition_reference!` refuses a knob-given one; today the ramp's
  knob-given reference is the cavities' design reference. The note's D13 now puts the program on the task (a
  `reference_program` option holding a knob-given reference over a program knob), the beam numeric as since API
  migration stage 4; question 6 asks it, the alternative (a beam keeping a knob-given reference) reversing stage 4.
- **RV5-2: arithmetic on sources.** Eager arithmetic on knob expressions is refused on purpose (U14-7, pinned); the
  draft's `phi0 + WhiteNoise(...)` would hit it. D1 now composes syntactically (`@knob_expr`/`@knob` accepting source
  calls by name and `$`-interpolation), operators on sources a rejected alternative; question 1.
- **RV5-3: the RF voltage route is not bitwise** (26,712 of 100,000 turns differ, the reviewer's probe; the coordinator
  had found it while the review ran). D7 (1) and section 6 state the exception; stage 0 records such a cavity.
- **RV5-4: the boundary map's place.** Today the ramp rescales after the turn's last segment, before the luminosity
  rows and the observers; the draft moved it to the next turn's start. D13 and 4.3 keep it where it is, from a
  one-turn-ahead reference (D8).
- **RV5-5: 7a by wrapping the strong beam.** A wrapped strong beam is refused under `:isolated` luminosity with an
  artifact, and an in-place write through `base === inner` loses the nominal. D5 now refreshes the strong beams through
  direct handles, no wrapper, with the nominal written back at each window's end, `_strong_beam_kick_scale` the
  per-turn arithmetic, the luminous segment a stage-1 matter, and the static case (a moved reference without a program)
  re-keyed on the current energy.
- **RV5-6: binds.** D4's realiser inputs are taken after the task's binds and rebuilt by the rebind walks; T1 compares
  against compile plus binds.
- **RV5-7: the per-turn epoch check.** Kept on lines with a reference program (the R6-1 pin), unchanged elsewhere (D3).
- **RV5-8: the 256-bit reference.** D7 evaluates in a working type, Float64 for tracking and BigFloat for the rounding
  reader's reference; the reader's rows and the draw preflight in stage 2's blast radius; T14.
- **RV5-9: derivatives.** A dual knob inside a dynamic expression refused by name at plan build; duals outside pass.
- **RV5-10: long lines.** Every line past 128 entries allocates in `update_line`, wrapped or not (65 to 151 kB per
  turn, probe L); D6 refreshes no line without a plan and owes a non-boxing long-line representation, measured before
  T10 claims it; the ledger row widened.
- **RV5-11: what the record keeps.** Question 9: the realised spec-level parameters (recommended) or the runtime
  fields.
- **RV5-12: sharing.** Intended sharing through a named knob; the cell check before deduplication; the other
  consumers' cells included.
- **RV5-13: the PTC cavities** ramp today on the recompile route: their realisers move into stage 1, so no cavity ramp
  regresses under question 5; the row placed.
- **RV5-14 to RV5-20** (Minor and Note): the spectral tables in a cache of their own and the seed read at plan build;
  the migration table completed (`realize`, `update_line`, `slot` to `lane`, `SpectralNoise` ids, a Float32 table's
  digest, the ramp's receipts, option schema and TOML codec, the program knobs' readers); the owner items the note
  answers by design gathered into question 10, the superseded `turn_modulation.md` D2 and D7 named, `:auto` proposed
  rather than "decided" as the default; the buffer's consumer count in T3, `lane` and `hold` metadata,
  `turn_value(...; seed, method)`; stage 0's gate the full gate, a neighbour audit at every stage's end, the
  `weak_derived` arm exempt from preservation and measured by T4; F-66 dropped (closed by fix batch 3), the anchors and
  wording fixed, "slot" no longer used for the wrapper's columns; the solvers' scales reached through handles; the
  wrapper's host growth (U1-4) folded into stage 1.

The reviewer confirmed the RNG layout, today's offset arithmetic and the crab cavity's Float64 bitwise equivalence (0
of 10,000 turns differ), `_prepare_nominal`'s rule, the wrapper's fields and device drop, the mutable strong beams,
7a's construction-energy read, the knob evaluator's lock, the MPI and strong-strong refusals, the recorder, the fast
loop's call, the probe's numbers against its output, the three plan-step-8 commits, and the placement of decisions 9a,
12, 18 and 20.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- The note's file name `design/turn_values.md` (the mechanism's name), the wrapper's name kept (`TurnModulated`), the
  hook internal (`_refresh`), the receipt and the product renamed `:turn_values`, `record_turn_values`,
  `turn_value_provenance`, the task option `reference_program`, the source keyword `lane`: names the note proposes, the
  owner's to overrule at the interview.
- The per-turn knob epoch check kept on lines with a reference program and unchanged elsewhere (the review's RV5-7): no
  pinned behaviour moves.
- `:auto`'s budget 64 MiB per process: a default stated in the option's metadata and the receipt; question 4 asks the
  default itself.
- The probe and every other piece of evidence committed as markdown, so the tree the session pushes is markdown-only
  and its gate the fast lane the owner approved; the probe's script stays in `result/` and its source is reproduced in
  the evidence.
- The two defects found by the survey recorded as a ledger row placed in the redesign's stage 1, not fixed in this
  design session (no `src/` change was in scope).

## 5. Measurements

The probe's output, one thread, `3d68b15f`, NUMA node 1 (the shared host's noise within about a factor 1.3 on these
sizes): the RF cavity's typed rebuild at a live reference 5.5 ns, 0 B, against its whole `compile_runtime` 11.2 us,
3,088 B; the one-harmonic crab cavity's `update` (two white slots) 105.6 ns, 0 B, against its compile 17.7 us, 5,056 B;
the strong beam's kick scale below the timer's resolution; `knob_value` of a five-node expression 305.6 ns, 368 B,
against the same expression as a typed seven-op tape 16.7 ns, 0 B (equal bitwise), 49.4 ns with one Philox normal, 59.0
ns per turn in a chunk of 1,024; `update_line` on 120 entries (60 wrapped crab cavities) 7.0 us, 0 B, on 130 entries
21.1 us, 63,680 B per turn. Probe L (plain drifts, no wrapper, NUMA node 0): 120 entries 13.0 us, 0 B; 128 26.6 us, 0
B; 129 167 us, 65,328 B; 130 18.1 us, 65,792 B; 300 32.8 us, 151,432 B. The reviewer's probe: the RF voltage route's
`T(rf_strength(V)) (1 + d)` against `rf_strength(V (1 + d))` differ on 26,712 of 100,000 turns; the crab cavity's
today's realisation against the proposed spellings on 0 of 10,000; a beam on a knob-given reference holds a numeric
one.

## 6. The gate

The fast lane, the gate of a markdown-only tree (`AGENTS.md`'s matrix; every file the session adds or changes is
markdown, the probes' scripts reproduced inside their evidence), run by the coordinator on the commit carrying this
record (the session's final tree) from a detached worktree under `/tmp/claude-octopus-tv/`, in a depot of its own
(`tv-FL`), CUDA as the host has it, 4 threads, NUMA node 1 (`result/turn_values_2026_12_13/bin/run_fast_lane.sh`); its
log `result/turn_values_2026_12_13/gates/fast_lane_<commit>.log`. A first run on `0c76ccd6` (the approval commit) warmed
the depot and checked the base. The push followed only a green lane (the owner's answer 4); the result is in the next
handoff's section 1, CI's run of the push owed to the next session.

## 7. Questions for the owner (the next handoff asks them)

The note's section 11, eleven questions: (1) the language and its composition (one leaf, program knobs, syntactic
composition through `@knob_expr`); (2) sources pure functions of the turn, the reserved `state` group withdrawn; (3) a
working type, Float64 for tracking and BigFloat for the reference, Float32 modulated values and the RF voltage route's
strength noise re-pinned; (4) the buffer's default `:auto`; (5) a program knob read by an undeclared parameter refused
at compile; (6) the reference program a task option, the beam numeric, `ReferenceRamp` refused; (7) explicit `rng_id`;
(8) old artifacts refused by name; (9) the record keeping spec-level realised parameters; (10) the owner items the note
answers by design ((a), (d) (1) to (3), (e)); (11) the staging. Carried: the Perlmutter harness.

## 8. Ledger

- `docs/todo.md` (in `0c76ccd6`): the Horner row closed into the archive by the owner's answer 2; the rows "A misaligned
  line's declared wrap silences X on all its coordinates" and "The lock's heartbeat under MPI ..." carry the answers.
- `docs/todo.md` (this commit): the plan of record (step (10)'s note proposed; next the owner's review and stage 0); "The
  turn-modulation redesign: one turn-dependent-value mechanism" (the note, its decisions, the beam-against-cavity check
  already closed); the carried rows ("API migration stage 5: a replaced default beam ...", "The reference ramp's
  follow-ups ...", "Turn modulation: the owner items ...", "Stateful turn-modulation rules ...", "Turn-modulation receipt
  and provenance ...", "`rng_id = 0` makes ...", "The prepared ramp route for the PTC finite-length cavities",
  "Quiet-machine benchmark of the per-turn rebuild ...") each placed by the note; one row opened: "`update_line`
  allocates on every line over 128 entries, and the fast loop's docstring says it skips it". No row closed: the note
  proposes, the owner decides.
- `docs/history/todo_ledger_archive.md` (in `0c76ccd6`): the Horner row under a dated note; CI run 532.
- `docs/experiences.md`: "A "recorded" baseline is a file someone can open" and the session's small lessons.
- `docs/design/turn_values.md`: the note, proposed.
- `docs/README.md`: the note, this record, the evidence directory indexed wholesale.
- `docs/HANDOFF.md`: approved (`0c76ccd6`), then the next handoff, awaiting approval; the superseded one copied to
  `result/handoff/2026-12-13_faces_offset_horner_step10.md`.

## 9. Not verified

- No code: every architectural claim of the note about the redesigned system is a proposal, its contract (T1 to T13) a
  plan; the probe's tape is a prototype of seven ops, not the lowering of the whole whitelist.
- The probe ran on one thread on a shared host; its figures are a demonstration of orders of magnitude, not a
  benchmark, and no GPU figure was taken.
- The surveys read the tree at `3d68b15f`; their anchors drift with later commits.
- 7b's physics (the reference after each accelerating cavity, a ring closing turn to turn) is scoped, not derived: its
  theory note is stage 4's.

## 10. Addendum (2026-12-13, later the same evening): the owner's direction and the note revised

After the handoff above was committed and pushed (`a9de231b`, the fast lane green on it: 30 suite files, 912 testset
units each exactly once, CUDA active, 26.8 min, 25 heavyweight sections skipped by the lane; CI run 533, id
49180506518, green), the owner read the design in discussion and set its direction; the note was revised on it the
same session (its section 0.1 records the direction, section 11 the questions that remain).

- **One unified interface**: a single-input object (the turn) built from a function, a table or a generator with state
  ("like `yield` in Python"), accepted by element spec fields, turned by the compile into a `TurnModulated` element
  whose values are initialised and handed to the GPU. The first draft had rejected functions (code, not data) and state
  (D2); the revision admits both: a function named, pure and not snapshot-able (the record of realised values keeps a
  run reproducible from its artifact), a generator in Julia's iteration protocol rather than a `Channel`.
- **Every field can be a turn value**, "strong-beam size is not special", propagating downstream like a knob through
  the constructors (a linear map from optics). The first draft declared turn-variable parameters kind by kind (the
  cavities, then the crab cavity) and left magnets and the strong beams' sizes out. The revision derives the accepting
  fields from `ParamMeta.type` (every numeric field and container of numbers; structure refused: integer counts,
  symbols, flags, the method, names, since changing them would recompile code), and makes the generic per-turn rebuild
  a replay of the element's own construction and compile with the turn's values, exact for every derivation; the
  per-kind typed realisers and the symbolic folds become fast paths, bitwise equal to the replay. Placement fields put
  the wrapper outside the frame wraps; fields feeding the survey wait for stage 4's measurement; checks run per turn
  ahead of tracking.
- **The GPU receives realised elements (option (a)) for now, and the performance is measured**: a stage-1 measurement
  of the host refresh against the turn's tracking time over a grid, with a proposed criterion (under 5% of a CUDA turn
  at 10^6 particles) and the remedies in order (a fast path, the replay overlapped with the kernel, a device table).
- **Generators run in order only for now**; a restart from a saved state is later (the `state` group kept reserved,
  the row "Stateful turn-modulation rules ..." open).
- **Correlated values** (raised by the owner): values with several outputs evaluated once per turn (`CorrelatedNoise`
  over a covariance, a multi-channel spectral source over a cross-spectral density, tables of several columns,
  generators with vector state, one output per element for ground motion) and `delay(v, k)`.

The staging grew from 0 to 7 to 0 to 8 (generators and the buffer one stage, placement and survey-feeding fields
another). The questions are eleven again, reshaped: composition, precision, the buffer's default, the performance
criterion, the structural boundary, what the record keeps, old artifacts, stream ids, the owner items answered by
design, functions' rules, the staging.

Six weaknesses of the handoff above, found when the owner asked whether it was well written, are corrected in the
revised handoff: stage 0 asked for the crab-noise example in Float32, which it has no option for (Float64 only; the
Float32 baseline comes from the API migration preservation instrument's `precision = both`); it asked to compare the
two preservation instruments with their records of 2026-12-03, which ten later commits to the sources they read make
differ for legitimate reasons (today's re-run is the baseline, a difference explained, not judged); the session was
heavy for 4 to 6 hours (stage 0 records today's behaviour, so its unit runs beside the note's amendments); the
interview's fourteen questions need four dialogs (the owner may read the note's section 11 first); "the strong-strong
fixture" was vague (the testset "Turn modulation: the strong-strong window and receipt"); and the gate's result was
written down nowhere committed (it is in this addendum).

## 11. Addendum (2026-12-14, the same session): host-only rebuilds, and what they cost

The owner asked whether the varying elements need rebuilding at all, or whether a redefined tracking method could
fuse them like normal elements; after the trade-offs (an in-kernel derivation repeats the same arithmetic per
particle, admits only device-compilable derivations, refuses nothing before the turn, and rounds on the device unlike
the host) the owner decided: **turn-modulated elements are rebuilt on the host once per turn, never in the GPU kernel**,
and asked for the rebuild's cost to be measured for extreme performance. The note's D4 now makes a typed realiser per
kind the runtime route (the replayed construction its oracle and test), D10 the host-only rule with the measurements,
section 0.1 item 6 the decision. Probes, in the evidence's `probe_costs.md`:

- **R, one element's rebuild by route** (one thread): a typed rebuild 1.2 ns for a thin RF or crab cavity, 5.5 ns for
  the RF cavity at a live reference, 0.26 us for a `Linear6D` (its symplectic check), 0.2 ns for a strong beam's
  in-place `kbb`; the constructor and compile replayed 27.9 to 31.4 us for the cavities, 194 us for a `Linear6D` from
  optics (its matrix derivation alone 173 us and 113 kB) and 53 to 134 us for a Gaussian strong beam at a new size.
  Its first run read 0.0 ns for the typed builds because the unused result was dropped; the second stores it.
- **T, real turns, modulated against plain** (a `Linear6D` and up to 64 crab-cavity and drift pairs): CUDA Float64 at
  10^6 within noise up to 50 modulated cavities, +0.6% at 64 on 129 entries; **CUDA Float32 at 10^6 +1.2% at 10 and
  +4.7% (+224 us) at 50 modulated cavities on 101 entries**, the rebuild itself 15.6 us of it; CPU at 10^4 within
  1.3% below 128 entries, and past them the host plan's per-entry cost 4.7 times higher and a modulated line 32% more.
- **A, where the Float32 overhead goes**: the launch's `CUDA.cudaconvert` of the 101-entry line, 104.4 us plain and
  205.8 us with 50 wrappers (the converted tuple 5,344 B, one segment, in both). The wrappers double a host conversion
  every launch pays already; the note's D10 keeps each segment's line device-ready, realisers writing the converted
  form of their element, so a launch converts nothing; a ledger row records the plain lines' conversion tax, which is
  independent of turn values.

The fast lane on `776a6b95` (the revision before this one) was green in 27.0 min (30 files, 912 units, CUDA active)
and it was pushed; its CI run 534 (id 49195737385) is the next session's to record. This addendum's commit carries its own
lane, named in its message.
