# Handoff

**Status: approved** (2026-12-05, with one change: decision 11 (2)'s retirement keeps the kind
as the Gaussian element's stored kernel; section 8). Written 2026-12-05 by the session that carried out plan step 1,
the parallel gate's stage 1 ([record](history/parallel_gate_stage1_2026_12_05.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the receipt commit carrying this file, pushed
  on the owner's word of 2026-12-05 (given before P4 ended, on condition it ran as expected).
  Check: `git status -sb` shows `## main...origin/main` with nothing ahead or behind.
- **The last commits:** the receipt commit carrying this file, `e560932`, `ac447de`, `69b1c1f`,
  `f55c385`. Check: `git log --oneline -6`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`), untouched.
  Check: `git worktree list`.
- **Running jobs:** none. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` (the brackets
  keep the pattern from matching the shell that runs it) and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.

## 2. Done in the last session

- **Plan step 1, the parallel gate's stage 1** ([record](history/parallel_gate_stage1_2026_12_05.md)):
  `parallel=N` (opt-in) in `test/runtests.jl` with `test/parallel_driver.jl`, every suite file a
  worker process, each testset unit accounted exactly once; `mpi.jl`, `examples_validation.jl`
  and `cuda_validation.jl` peeled out of `legacy.jl`; the MPI seam's launches and the example
  scripts side by side; `test/compare_gate_logs.jl`, the equivalence instrument. Commits
  `69b1c1f` (the work), `ac447de` (an independent review's eleven findings), `e560932` (the
  comparator's merged-log fix and the gates' record), the receipt commit carrying this file.
- **Gates.** On `ac447de`, CUDA active: the sequential full gate 92.7 min and three parallel full
  gates 52.1 to 55.5 min, all green, each parallel log EQUIVALENT to the sequential one (693 rows,
  167,763 passes, 3 broken marks; record section 4). The pushed tree's gate is P4, `parallel=4`
  on `e560932`: exit 0, the 21 workers `ok`, 0 exactly-once violations, the accounting 67 of 67, 52.4
  min; against the sequential log the one expected difference, the driver self-test's added check
  (41 against 42 passes). This file's commit differs from that tree by markdown only.
- **Found, outside the step:** a Julia 1.12 world-age access in a `legacy.jl` testset, warned in
  every gate log; a fix in the hygiene row of `todo.md` (plan step 4).
- **Owner rule, 2026-12-05:** one interview per session, then no stopping to ask; written into
  the [guide](guides/session_handoff.md) (step 5) and `experiences.md` ("Process habits that
  earned their place") in the commit carrying this file.
- **Owed:** the CI run of the push (the sequential form, CPU only), recorded at the next ledger
  touch.

## 3. The next task: plan step 2, the API cleanup

The `todo.md` row "API cleanup: every replaced spelling removed, the thin cavities' single
reference input, two registry and report fixes" and the four rows it carries ("The prepared ramp
route's residual 16 bytes per turn", "An all-Float32 accelerating cavity at gamma 2.66 is refused
at construction by a one-eps residual", "`configuration_report` of a task's default beams",
"`register_element_meta!` rebinds an existing friendly type's class form silently"); owner
decisions 6, 4, 5, 9b, 10, 11 (1, 2, 4) and the `actions=`/`observers=` part of 17.

- **In scope.** Removed and refused by name with the replacement (the stage-7 pattern): the seven
  `_DEPRECATIONS` entries (`src/knowledge/Knowledge.jl`), the four `Base.depwarn` spellings
  (backend-tag `track!`, a positional policy to `track!`, `GPUExecutionPolicy`, the
  two-component Beam `alpha`), the `TrackingTask` keywords `actions` and `observers`; the
  internal sites migrated (the `sigma` census's 35 kept sites); the frozen API-migration
  instruments updated or retired; the compatibility testsets and table entries deleted; the
  registry snapshot (`GPUExecutionPolicy` leaves it). The thin cavities' strength route takes
  `gamma0` or the energy (`e0` with `mc2`, or `reference`), `beta0` derived at compile, the
  `beta0`-plus-`gamma0` spelling refused by name, its about 150 call sites moved (hand-typed
  pairs move by rounding: declared in the record), the voltage routes' self-check removed, a
  knob energy below the rest mass refused by name (`reference_beta`), the ramp guard reading
  `gamma0`, the prepared route's 16 bytes per turn located with an allocation profile.
  `register_element_meta!` refuses a second kind's claim on a friendly type before any
  mutation (the U12-8 control on a scratch type of its own); `configuration_report(task)`
  through one helper shared with `execute!`; the `:thin_strong_beam` kind retired with
  `ThinStrongBeamSpec`; the strong-strong example's stream ids made distinct (old and new
  fingerprints recorded).
- **Out of scope.** Decision 11 (3) and everything of the turn-modulation redesign (plan step
  10); the run-artifact items of decision 17 other than the aliases (plan step 9).
- **Routing rows.** "Change public documentation or APIs"; "Add or modify an element" (the
  cavities, the retired kind); the matrix's "symbol removal or rename" (a repo-wide `src/`
  grep, and the methods dispatching on each retired rule: experiences.md, "A grep for spellings
  misses a helper that embodies the retired rule"), "contracts, tolerances, acceptance or
  rejection" (every refusal changes acceptance: find every probing test first), "element spec,
  metadata, help output" (`validate_element_metadata()`, the snapshot); "Finish and commit any
  change".
- **Gate owed:** full, CUDA active. The parallel form is the full gate when its accounting is
  green (`AGENTS.md`): `Pkg.test(test_args=["parallel=4"], julia_args=["--threads=4"])`.
- **Done:** every removal red then green with the grep and the method listing; the record; the
  gate on the final tree; pushed only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5.
- **Effort:** xhigh for the coordinator; units in worktrees at high for the mechanical removals,
  xhigh for the cavity reference route; an independent neighbour review at xhigh at the end.
- **Fan-out:** four units, one integrator, one gate. (U1) the seven `_DEPRECATIONS` entries and
  the `sigma` sites; (U2) the four `depwarn` spellings, the two task keywords and
  `configuration_report(task)`; (U3) the thin cavities' `gamma0` route, the knob-energy refusal,
  the ramp guard and the 16 bytes; (U4) `register_element_meta!`, the `:thin_strong_beam`
  retirement and the example's stream ids. The units touch shared files (`Knowledge.jl`,
  `legacy.jl`): the integrator merges them through the parser and runs the merged tree, not the
  branches one after another (experiences.md, "Two fixes that are each green alone can leave a
  seam between them").
- **Machine:** this host, the GPU free during gates; one suite at a time. Before the gate, a
  `keep_going=true` parallel run names every red testset of every file in one pass.
- **Duration:** about 3 to 4 days (the decision record's estimate, a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the five rows above.
2. `docs/history/owner_decisions_2026_12_05.md`: decisions 4, 5, 6, 9, 10, 11, 17; sections 5.2
   and 5.3.
3. `docs/history/api_migration_stage7_2026_12_03.md`: the removal pattern and its re-walk.
4. `docs/experiences.md`: "A deprecation keeps the code, warns once, and keeps one test" (its
   2026-12-05 note), "A warning hook sees callers of the public spelling, not probes of the
   mechanism beneath it", "A grep for spellings misses a helper that embodies the retired
   rule", "A census is a snapshot of one tree; the edits it drives must land on that tree", "A
   mover's report is derived from the edits it made, not from the decisions it took", "A new
   route to an old state inherits the old route's missing guards" (its remedy paragraph).
5. `src/knowledge/Knowledge.jl` (`_DEPRECATIONS`, `_SILENCE_DEPRECATIONS`); `src/elements/rf_cavity.jl`
   (the thin cavities' constructors); `src/track/longitudinal.jl` (`_check_reference_pair`,
   `reference_beta`).
6. `docs/design/testing_lanes.md`, section 6 (the parallel gate and `keep_going`).

## 6. Binding decisions and open questions

Binding: decisions 6 (every replaced spelling removed now and refused by name; the standing rule
in `experiences.md`), 4 as amended by 6 (the pair refused, its call sites moved), 5, 9b, 10,
11 (1, 2, 4), 17 (the aliases), 22 (the order). Questions for the owner at approval:

Every approval the session can foresee, asked together in one interview; the session then runs
to its end without stopping to ask ([guide](guides/session_handoff.md), "How the next session
starts", step 5):

1. The four units as proposed, each in a worktree the session creates and retires, or another
   split?
2. The cavities' moved call sites change stored values by rounding: is there any fixture whose
   numbers must not move (a fingerprint the owner relies on), beyond declaring each move?
3. The frozen API-migration instruments: their copies under `docs/history/` evidence directories
   stay as recorded (a record is never rewritten), and only the live copies are updated or
   retired. Agreed, or does any history file need to change?
4. The push: once this batch's full gate is green (the parallel form, CUDA active), push without
   asking again?
5. Foreseen as not needed: an `AGENTS.md` text change, a history rewrite, discarding work. One
   that arises waits for the next session's interview, recorded in the handoff.

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- The removal lessons in the reading list: a warning-based census sees public callers only; a
  grep for spellings misses a helper that embodies the retired rule; a census table is valid
  for one tree; a removal re-reads every remedy that names the removed route.
- "A refusal's blast radius includes the validation scripts that construct what it refuses"
  ("Mechanics that bit more than once"): grep `validation/`, `profiling/`, `examples/`.
- "A file run alone is an order the suite never had": the parallel gate runs each file without
  `core.jl` in front of it; a red testset that leans on another file's state is fixed to ask for
  what it needs.
- "The suite pins documentation text": grep the suite for the sentences a docs edit touches.

## 8. Approval

**Approved, 2026-12-05,** in one interview at the start of the session that carries out plan
step 2, after its check of section 1: the state as recorded (`main` level with `origin/main` at
`45cd7cf`, clean, the two worktrees, no jobs, the GPU idle); CI run 510 for `45cd7cf` still in
progress at the check, recorded at the batch's record commit. One citation corrected at the
check: the `TrackingTask` keywords `actions` and `observers` are decision 6's (record section
2), not decision 17's, which names no aliases; the scope is unchanged.

The owner's answers:

1. **Units:** the four units as proposed (U1 to U4), each in a worktree the session creates and
   retires; high effort, U3 at xhigh, the closing neighbour review at xhigh; one integrator,
   one gate on the merged tree.
2. **Fixtures:** none must stay put; each move of a stored value by rounding is declared in the
   batch record.
3. **History:** the frozen instruments' copies under `docs/history/` stay as recorded, only the
   live copies are updated or retired. No `AGENTS.md` text change, history rewrite or discarding
   of work is foreseen; one that arises waits for the next session's interview.
4. **Push:** once this batch's full gate is green (the parallel form, CUDA active, its accounting
   green), push without asking again; a red gate is recorded and reported, never pushed.
5. **New at the check, decision 11 (2):** the "internal use" the decision anticipated exists:
   `GaussianStrongBeamSpec` stores its per-slice kernel as `thin`, an
   `ElementSpec{:thin_strong_beam}` that `ElementSpec` round trips and the TOML snapshot carry
   (`examples/weak_strong_machine_description.toml` writes `thin = { kind = "thin_strong_beam",
   ... }`). The owner's ruling: the kind stays **only as the Gaussian element's stored kernel**;
   `ThinStrongBeamSpec` is removed and refused by name, and a standalone `:thin_strong_beam`
   element in a line is refused by name with the remedy `GaussianStrongBeamSpec` (`ns = 1`);
   the snapshot format and the round trips are unchanged.
