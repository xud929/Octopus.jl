# Handoff

**Status: awaiting approval.** Written 2026-12-13 by the turn-value note's session
([record](history/turn_modulation_redesign_note_2026_12_13.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the fast lane on that commit (the session's final tree, markdown only) came back green; a
  red lane would have stopped the push and this section would say so. Check: `git status -sb` shows
  `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket).
- **The last commits:** `0c76ccd6` (the approval, CI run 532, the owner's answers in the ledger), then the commit
  carrying the note, its record and evidence, the ledger, the lessons and this file. Check:
  `git log --oneline 3d68b15f..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the fast lane's detached worktree under
  `/tmp/claude-octopus-tv/` removed after the lane. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** run 532 (id 49167567579, `3d68b15f`) green, in the archive's CI table. The run of this session's push is the
  next session's to read first and record in the archive's CI table (public API: `curl -s
  'https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3'`, the jobs with `.../actions/runs/<id>/jobs`,
  the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`; a red run's logs need a token:
  ask the owner for the download). Markdown only: no file's minutes should move beyond the runner's variance (run 532's
  `mpi.jl` read 63.2 against 46.2 with nothing MPI reads changed).
- **`/tmp`:** the session's scratch `/tmp/claude-octopus-tv/` (the note's drafts, the reviewer's probes), the depots
  `/tmp/octopus_depots/sb1-CO` and `tv-FL` left for re-reads.

## 2. Done in the last session

- **The approval** (`0c76ccd6`): step (10) with the handoff's setup; the Horner trade kept at the rule's verdict (row
  closed); RV4-9 to a later batch; CI run 532 green, recorded; the faces' offset session's scratch removed.
- **The note** [`design/turn_values.md`](design/turn_values.md), proposed: one value language (a turn-source leaf in the
  knob expressions, program knobs), sources pure functions of the turn, one realiser per kind shared with its compile,
  the reference a turn value at the element's position through a task-level reference program (7a stage 1, 7b stage 4),
  the strong beams refreshed in place, the record of realised values,
  `turn_value_buffer`, explicit stream ids, every carried item placed, the migration, the verification plan, stages 0 to
  7, eleven questions (its section 11).
- **Three surveys and the cost probes** in the record's evidence; **the review** (RV5, xhigh: 20 leads, 1 Critical, 12
  Major, 6 Minor, 1 Note; the Critical: the ramp's program cannot live on the numeric beam, so the note puts it on the
  task) before the handoff, every lead folded into the note (the record's section 3).
- **Found:** the crab-noise baseline's digests were not recorded as such (the note's stage 0 records them first); a
  defect of the current tree, every line over 128 entries allocating 65 to 151 kB per turn in `update_line` wrapped or
  not, and the fast loop's docstring saying it skips `update_line`: a new `docs/todo.md` row placed in the redesign's
  stage 1 (an earlier fix is the owner's call); the beam-against-cavity check, listed as carried, was closed by plan step
  8 (2026-12-08).
- **Gate:** the fast lane on the commit carrying this file (the record's section 6). **Owed:** CI's run of the push,
  read and recorded; the owner's answers below.

## 3. The next task

**The owner's review of the turn-value note, then the redesign's stage 0.** First, at the interview, the note's eleven
questions (section 6 below); the answers recorded in a dated section of the note ("The owner's answers") and the
decisions they change amended in place, each amendment dated. Then **stage 0** (the note's section 9): the preservation
baseline recorded on the tree before any change, committed with its harness: the crab-noise example's tracked
coordinates and series digests for its four rule kinds (white, pink, table, spectral), CPU and CUDA, Float64 and
Float32; an RF cavity on the voltage route with strength noise (the one case the note moves at the rounding level by
design); the API migration preservation instrument and the ramp preservation instrument re-run on the tree and their
digests compared with their stage records; the strong-strong turn-modulation fixture of the suite. No `src/` change.
Out of scope: stage 1 and later; the rounding batch's open rows and the kernel rewrites. Routing rows: "Perform
scientific validation or a numerical study" (the baseline harness), "Change public documentation or APIs" (the note's
amendments). Change class: validation (a harness under `validation/`): the full gate, CUDA active, before the push
carrying it. Done: the answers in the note, the baseline committed with its harness and its digests, the ledger rows
marked, the gate green, the push on the owner's word.

## 4. Recommended setup (the owner decides)

- **The interview and the note's amendments:** Claude Opus 5.5 at xhigh (design text whose decisions the answers move).
- **Stage 0:** one unit at high in an agent worktree with a depot of its own (a harness that runs the example's four
  rule kinds on both backends and precisions and writes a digest table; the GPU needed); the coordinator compares the
  preservation instruments with their stage records. One reviewer at high of the harness before the gate.
- **Machine:** this host (the RTX 4500 Ada); about 4 to 6 hours with the full gate.
- **Next after it:** stage 1 (the core and 7a), a multi-unit campaign of its own; its handoff written at stage 0's end.

## 5. Reading list, in order

1. `docs/design/turn_values.md`, whole (sections 3, 6, 9 and 11 first).
2. `docs/history/turn_modulation_redesign_note_2026_12_13.md` (the record: the surveys' findings, the review).
3. For stage 0: `examples/crab_cavity_noise.jl` (its header and `crab_noise` configuration), `test/examples/crab_cavity_noise.jl`,
   `validation/crab_cavity_noise_response.jl` (its digest items), `validation/api_migration_preservation.jl` and
   `validation/api_migration_ramp_preservation.jl` (headers; their records' evidence under
   `docs/history/api_migration_stage*_evidence/`).
4. `docs/experiences.md`: "A "recorded" baseline is a file someone can open" and the session's small lessons (a
   constructor that accepts a spelling may not keep it; an example runs against the language's refusals); "An
   evidence directory is a document: its index marker lands in the same commit"; "A check that reads a CUDA quantity
   needs a run without CUDA before the push".

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the one-interview rule. Questions for the owner
at approval, asked together in one interview:

**Questions 1 to 11, the note's section 11:** (1) the language and its composition: one new leaf in the knob expressions, program
knobs, "a pure function of the turn" as a whitelist expression of `TURN`, composed through `@knob_expr` and `@knob`
(the eager-arithmetic refusal of U14-7 kept); (2) sources pure functions of the turn, state not admitted, the reserved
`state` group withdrawn; (3) a working type, Float64 for tracking and BigFloat for the 256-bit reference, Float32
modulated values and the RF voltage route's strength noise re-pinned; (4) the buffer's default `:auto` at 64 MiB, its
benefit for the shipped sources the recorder's; (5) a program knob read by an undeclared parameter refused at compile
(the cavities, PTC included, declared in stage 1), or today's whole-line recompile kept as a fallback; (6) the
reference program a task option over a program knob, the beam numeric, `ReferenceRamp` refused; (7) explicit `rng_id`
on every noise source; (8) the new reader refusing an old `/turn_modulation` group by name; (9) the record keeping the
spec-level realised parameters and the sources; (10) the owner items the note answers by design ((a) the hook
internal, (d) (1) to (3), (e) the pink layout); (11) the staging, stage 0 first with its full gate, Xsuite as 7b's
external reference. The note gives each a recommendation and its consequence.

12. **The next session's scope:** the answers and stage 0, as section 3 proposes (recommended), or the answers alone?
13. **The push:** once the session's full gate is green, push without asking again?
14. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A "recorded" baseline is a file someone can open: stage 0 exists because the handoff of 2026-12-13 named a baseline
  that was computed only at run time.
- A check that reads a CUDA quantity needs a run without CUDA before the push: the baseline's CUDA digests are recorded
  beside CPU ones, and the suite-run part of the harness (if any) runs with CUDA hidden too.
- A design note's measurements and its review run in parallel with the writing: the answers may move a decision the
  stage-0 harness reads (question 3 moves the Float32 digests' meaning); record both precisions regardless.
- `only=` takes a file name without `.jl`; draft documents in scratch and commit between suite runs; save a subagent's
  report from its final message (`docs/history/faces_offset_horner_2026_12_13_evidence/coordinator/extract_report.py`).

## 8. Approval

*(For the owner's answer, recorded by the next session: approved, or approved with changes, and the answers to
section 6.)*
