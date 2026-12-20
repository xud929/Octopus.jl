# Handoff

**Status: approved with changes, 2026-12-20.** Written 2026-12-13 by the turn-value note's session
([record](history/turn_modulation_redesign_note_2026_12_13.md)), revised the same evening after the owner's direction
(the record's sections 10 and 11).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview after the fast lane on that commit (markdown only) came back green; a red lane would have stopped
  the push and this section would say so. Check: `git status -sb` shows `## main...origin/main` with nothing ahead or
  behind (fetch first; the tool shell needs an ssh-agent socket).
- **The last commits:** `0c76ccd6` (the approval, CI run 532, the owner's answers in the ledger), `a9de231b` (the note,
  its record and evidence, the ledger, the lessons, the first version of this file; fast lane green: 30 suite files, 912
  testset units each exactly once, CUDA active, 26.8 min), then the commit carrying this file (the note revised on the
  owner's direction, the record's addendum, CI run 533, the ledger; fast lane green, 27.0 min, pushed as `776a6b95`, CI
  run 534 id 49195737385), then the commit carrying this file (the host-only rebuild decided by the owner, its cost
  measured by probes R and T, the note's D4 and D10 revised). Check: `git log --oneline 3d68b15f..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the fast lane's detached worktree under
  `/tmp/claude-octopus-tv/` removed after each lane. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** run 533 (id 49180506518, `a9de231b`) green in 56 min 46 s, recorded in the archive's CI table. Runs 534 (id
  49195737385, `776a6b95`) and the run of this file's push are the next session's to read first and record (public API: `curl -s
  'https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3'`, the jobs with `.../actions/runs/<id>/jobs`,
  the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`; a red run's logs need a token:
  ask the owner for the download). Markdown only: runs 532 and 533 on the same code differed by 20 to 40% per file in
  both directions (`mpi.jl` 63.2 and 43.3 min), so no per-file minute inside that spread says anything about a change.
- **`/tmp`:** the session's scratch `/tmp/claude-octopus-tv/` (the note's drafts, the reviewer's probe), the depots
  `/tmp/octopus_depots/sb1-CO` and `tv-FL` left for re-reads.

## 2. Done in the last session

- **The approval** (`0c76ccd6`): step (10) with the handoff's setup; the Horner trade kept at the rule's verdict (row
  closed); RV4-9 to a later batch; CI run 532 green, recorded; the faces' offset session's scratch removed.
- **The note** [`design/turn_values.md`](design/turn_values.md), proposed, reviewed (RV5, xhigh: 20 leads, 1 Critical,
  12 Major, 6 Minor, 1 Note, every one folded in) and pushed (`a9de231b`), then **revised on the owner's direction** in
  discussion the same evening (its section 0.1): one turn value built from a table, a pure function or a generator run
  in order, with several correlated outputs allowed; every numeric field of every element spec accepting one, structure
  refused; propagation through the element's own construction replayed with the turn's values, fast paths optional and
  bitwise equal; validation per turn ahead of tracking; the reference program a task option (7a stage 1, 7b stage 5);
  the GPU fed realised elements, the host cost measured against a criterion in stage 1; the record of realised fields;
  `turn_value_buffer`; explicit stream ids; stages 0 to 8; eleven questions (its section 11). **Then the owner
  decided that elements are rebuilt on the host once per turn, never in the GPU kernel**, and asked for the rebuild's
  cost: probe R (per element: a typed rebuild 1.2 ns for a cavity, 0.26 us for a `Linear6D`, 0.2 ns for a strong beam's
  in-place `kbb`; the constructor and compile replayed 28 us to 194 us) and probe T (real turns on CUDA at 10^6 and CPU
  at 10^4, modulated against plain); the note's D4 now makes a typed realiser per kind the runtime route (the replay
  its oracle) and D10 the host-only rule with the measured costs. The extreme case, CUDA Float32 at 10^6 with 50
  modulated cavities, is 4.7% slower per turn, the rebuild 15.6 us of the 224: the rest is the launch converting the
  line into kernel arguments on the host (probe A: 104 us plain, 206 us with wrappers), so the note keeps each segment's
  line device-ready (D10) and a new `docs/todo.md` row records the plain lines' conversion tax.
- **Found:** the crab-noise baseline's digests were never committed (stage 0 records them first); every line over 128
  entries allocates 65 to 151 kB per turn in `update_line`, wrapped or not, and the fast loop's docstring says it skips
  it (a new `docs/todo.md` row, placed in the redesign's stage 1; an earlier fix is the owner's call); the
  beam-against-cavity check, listed as carried, was closed by plan step 8 (2026-12-08).
- **Gates:** the fast lane on `a9de231b` (green, above) and on the commit carrying this file (the record's sections 6
  and 10). **Owed:** CI's run of this push, read and recorded; the owner's answers below.

## 3. The next task

**The owner's review of the revised note, then the redesign's stage 0, the two side by side.** At the interview, the
note's eleven questions (section 6); the answers recorded in a dated section of the note ("The owner's answers") and
the decisions they move amended in place, each amendment dated. **Stage 0** (the note's sections 6 and 9) records
today's behaviour, so it does not wait for the answers and runs beside the amendments: the preservation baseline
recorded on the tree before any change, committed with its harness, as today's digests of

- the crab-noise example's tracked coordinates and series for its four rule kinds (white, pink, table, spectral), on CPU
  and CUDA, **Float64 only** (`examples/crab_cavity_noise.jl` has no precision option);
- `validation/api_migration_preservation.jl` with `precision = both`, **the Float32 baseline**;
- an RF cavity on the voltage route with strength noise (the one case the note moves at the rounding level by design,
  so the distance is measured later, not assumed);
- `validation/api_migration_ramp_preservation.jl`;
- the suite's testset "Turn modulation: the strong-strong window and receipt" (`test/suite/turn_modulation.jl`).

The two preservation instruments are **re-run on today's tree, not compared with their records of 2026-12-03**: ten
commits since plan step 8 changed the crab, RF, radiation, linear-map and RNG sources they read, so a difference from
those records is expected; stage 0's record explains it and records today's digests as the baseline. No `src/` change.
Out of scope: stage 1 and later; the rounding batch's open rows and the kernel rewrites. Routing rows: "Perform
scientific validation or a numerical study" (the baseline harness), "Change public documentation or APIs" (the note's
amendments). Change class: validation (a harness under `validation/`): the full gate, CUDA active, before the push
carrying it. Done: the answers in the note, the baseline committed with its harness and digests, the ledger rows
marked, the gate green, the push on the owner's word; then stage 1's handoff.

## 4. Recommended setup (the owner decides)

- **The interview and the note's amendments:** Claude Opus 5.5 at xhigh, the coordinator.
- **Stage 0:** one unit at high in an agent worktree with a depot of its own, started right after the interview and
  running beside the amendments (the harness runs the example's four rule kinds on both backends, the two instruments,
  the RF case and the strong-strong testset, and writes a digest table; the GPU needed); one reviewer at high of the
  harness before the gate.
- **Machine:** this host (the RTX 4500 Ada); about 5 to 7 hours with the full gate. If the answers move much of the
  note, the session may stop after the amendments and stage 0's harness, the gate and the push carried to a next
  session (question 12).
- **Next after it:** stage 1 (the core, a typed realiser per kind, 7a, the measurement; host-side only), a multi-unit
  campaign of its own, possibly split 1a/1b by its size; its handoff written at this session's end.

## 5. Reading list, in order

1. `docs/design/turn_values.md`: section 0 (with 0.1, the owner's direction) and section 11 first, then sections 3, 6
   and 9; the rest as the answers need.
2. `docs/history/turn_modulation_redesign_note_2026_12_13.md` (the surveys' findings, the review, the addendum).
3. For stage 0: `examples/crab_cavity_noise.jl` (its header and `crab_noise` configuration), `test/examples/crab_cavity_noise.jl`,
   `validation/crab_cavity_noise_response.jl` (its digest items), the headers of `validation/api_migration_preservation.jl`
   and `validation/api_migration_ramp_preservation.jl`, the testset "Turn modulation: the strong-strong window and
   receipt".
4. `docs/experiences.md`: "A "recorded" baseline is a file someone can open" and the session's small lessons; "An
   evidence directory is a document: its index marker lands in the same commit"; "A check that reads a CUDA quantity
   needs a run without CUDA before the push".

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the owner's direction of 2026-12-13 (the
note's section 0.1: one turn value from a function, a table or a generator; every field; the GPU fed realised elements
with the cost measured; generators in order only); the one-interview rule. Questions for the owner at approval, asked
together in one interview. One question dialog holds at most four questions, so the interview is four dialogs; the
owner may read the note's section 11 first (about 50 lines), and may answer "every recommendation" to questions 1 to 11
at once.

**Questions 1 to 11, the note's section 11:** (1) composition: syntactic through `@knob_expr` and `@knob`, U14-7's
refusal of eager arithmetic kept, or operators on turn values; (2) precision: a working type, Float64 for tracking and
BigFloat for the 256-bit reference, Float32 modulated values and the RF voltage route's strength noise re-pinned; (3)
the buffer's default `:auto` at 64 MiB, or `0`; (4) the performance criterion (the host refresh under 1% of a CUDA turn
at 10^6 particles for elements with a realiser, else the dominant realiser made cheaper, then the next turn's
realisation overlapped with the kernel) and a kind without a typed realiser (refused by name, or the replay with a
warning); (5) the structural boundary:
integer counts, symbols, flags, the method and names refused as turn values; (6) the record keeping the spec-level
realised fields and the turn values; (7) the new reader refusing an old `/turn_modulation` group by name; (8) explicit
`rng_id` on every noise source and random generator; (9) the owner items the note answers by design ((a) the hook
internal, (d) (1) to (3), (e) the pink layout); (10) a function turn value named, with a nominal, pure (checked across
MPI ranks) and not snapshot-able; (11) the staging 0 to 8, stage 0 first, the measurement in stage 1, Xsuite as 7b's
external reference. The note gives each a recommendation and its consequence.

12. **The next session's scope:** the answers and stage 0 side by side, as section 3 proposes (recommended), or the
    answers alone?
13. **The push:** once the session's full gate is green, push without asking again?
14. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A "recorded" baseline is a file someone can open: stage 0 exists because the handoff of 2026-12-13 named a baseline
  that was computed only at run time; and an old record is not today's baseline when sources moved since (section 3).
- A check that reads a CUDA quantity needs a run without CUDA before the push: the baseline's CUDA digests are recorded
  beside CPU ones, and the suite-run part of the harness (if any) runs with CUDA hidden too.
- A design's example code runs against the language's refusals: the answers to questions 1 and 5 decide spellings the
  note's examples use; re-read them against the code after amending.
- `only=` takes a file name without `.jl`; draft documents in scratch and commit between suite runs; save a subagent's
  report from its final message (`docs/history/faces_offset_horner_2026_12_13_evidence/coordinator/extract_report.py`);
  in the tool shell (zsh) a list in a variable is not split into words: pipe pids through `xargs` to kill a tree.

## 8. Approval

Approved in the attended session on 2026-12-20 after verification of ce34c831
and successful CPU CI runs 534 and 535. The owner answered the design questions
individually.

1. C. Use deferred arithmetic across knob references and turn values. Keep
   the macros, numeric namespace reads and explicit evaluation.
2. Float64 working values for both tracking precisions, BigFloat for the
   256-bit reference. Measure the Float32 and RF voltage changes.
3. B. Default to zero lookahead. Offer explicit K and automatic buffering.
4. Target host refresh below 1% of a production CUDA turn and measure total
   overhead separately. Refuse missing typed realisers at compile by name.
5. A. Modulate physical parameters. Numerical and structural controls stay fixed.
6. A. Record physical inputs and source outputs, with time series off by
   default, provenance always and bitwise reconstruction checks.
7. A. Version the new group. Refuse legacy modulation reads with a pointer
   to the last compatible commit. Keep unrelated compatible products readable.
8. Require explicit positive stream ids for stochastic sources. Share one
   source intentionally and warn about accidental overlap.
9. Make updates internal, mix knobs and sources, express cross-plane sharing
   explicitly, accept both table precisions and record their original precision.
   Preserve pink keys and replace the slot cap with overlap checks.
10. Accept named pure Julia functions with nominal values and MPI consistency
    checks. Refuse snapshots containing them and direct users to tables.
11. Stages 0–8 approved including the 1a/1b split and Xsuite in stage 5.
12. A. Amend the design and complete stage 0 in parallel. No src/ changes.
13. Isolated worktrees and independent review as appropriate, commit the
    evidence and push main automatically after the applicable final-tree
    gate passes. Resolve in-scope failures first. Carry other decisions.
    The owner authorized this workflow for subsequent approved handoffs and
    explicitly requested “start the handoff” as authorization of the documented
    next plan, without repeating the interview.
14. The owner has not run the Perlmutter heartbeat harness yet. Carry it.
