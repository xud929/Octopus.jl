# Handoff

**Status: approved** (2026-12-05, as written, with the four owner rows of section 6 decided;
section 8). Written 2026-12-05 by the session that carried out plan step 2,
the API cleanup ([record](history/api_cleanup_2026_12_05.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the
  owner's word given at the session's interview (after a green full gate; the commit carrying
  this file is markdown-only and had its fast lane before the push). Check: `git status -sb`
  shows `## main...origin/main` with nothing ahead or behind.
- **The last commits:** the commit carrying this file, `1593416`, `d63c51f`, `716c52a`,
  `5be9a7a`, `05a3d46`, `05f5f66`, `a2e681c`, `8e927f6`, `835467a`, `3e67513`. Check:
  `git log --oneline -12`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's
  five worktrees (four units and the fix branch) are retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'`
  and `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of this push (the sequential form, CPU only), in progress or done; read it from
  the public Actions API (`gh` is absent: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`).

## 2. Done in the last session

- **Plan step 2, the API cleanup** ([record](history/api_cleanup_2026_12_05.md)): every replaced
  spelling removed and refused by name with its replacement (the seven `_DEPRECATIONS` entries,
  the table and its machinery with them; the four `Base.depwarn` spellings; the `TrackingTask`
  keywords `actions` and `observers`; and the `Beam` keyword `seed`, found outside the table); the
  thin cavities' single reference input (`gamma0` or the energy, `beta0` derived at compile); the
  prepared ramp route's boxed plan segment; `configuration_report(task)`; the refused claim on
  another kind's constructor type; `:thin_strong_beam` kept as the Gaussian strong beam's stored
  kernel only (the owner's ruling at the interview); the strong-strong example's distinct stream
  ids. Four units in worktrees, an independent neighbour review in two halves (21 leads: 17 fixed,
  4 carried to `todo.md` for the owner), a keep-going diagnostic run that found three red
  testsets the units could not reach (CUDA-only), all fixed.
- **Gate:** the full gate in its parallel form on `1593416`, CUDA active, 52.8 min, exit 0, the
  21 workers `ok`, the accounting 67 of 67, 0 exactly-once violations, 707 top-level rows with
  168,051 passes and 3 broken marks (record, section 6). The commit carrying this file is
  markdown-only, its fast lane green before the push.
- **Ledger:** five rows closed into the archive (with CI run 510, green), the knob-given survivors
  row trimmed to item (3), four rows opened (section 6 below), four lessons in `experiences.md`.
- **Owed:** the CI run of this push, recorded at the next ledger touch.

## 3. The next task: plan step 3, the parallel gate's stage 2

The `todo.md` row "Parallel gate: the same checks, side by side, in two stages" (stage 2), owner
decision 2 and the audit item U33-5 it carries.

- **In scope.** The other eight peels of `test/suite/legacy.jl` in ONE batch (the lists of
  `history/suite_split_2026_11_27_peels.md`, refreshed on the tree: the census is valid for one
  tree), every file a worker, slowest first (measured per-file times may order better than the
  derived proxy, stage 1 record section 6); CI split into parallel jobs
  (`.github/workflows/ci.yml`); the suite's RNG save and restore (U33-5); the three owed artifact
  testsets named in the stage 1 record; the default flipped (plain `Pkg.test()` runs the parallel
  form) with the `AGENTS.md` gate commands updated; an equivalence run (sequential against
  parallel on one tree, `test/compare_gate_logs.jl`) and repeat runs for flakiness; addenda to
  `design/testing_lanes.md`, section 6. Target 15 to 25 minutes.
- **Out of scope.** Every other plan step; the owner rows this session opened (section 6), unless
  the owner's answer at the interview makes one a small item of this batch.
- **Routing rows.** "Change CUDA-reachable or concurrent code" (the driver is concurrency),
  the matrix's "test infrastructure: lanes, gates, the driver, the layout of `test/suite/`" (the
  skip banner still appears; the layout tripwire), "Change public documentation or APIs" (the
  `AGENTS.md` and `testing_lanes.md` text), "Finish and commit any change".
- **Gate owed:** full, CUDA active, in the parallel form with its accounting green, AND the
  sequential form once on the same tree for the equivalence (stage 1's method).
- **Done:** the peels moved through the parser (`test/move_testsets.jl`), each file's count of
  top-level expressions accounted; the equivalence shown; CI's parallel jobs green on the push;
  the record; pushed only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5.
- **Effort:** xhigh for the coordinator; the peels at high (mechanical, through the mover, one
  agent in one worktree, structural checks only, as stage 1 did); an independent review of the
  driver and CI changes at xhigh.
- **Fan-out:** small: the peels are one mechanical move and the driver/CI work is coupled; one
  peel agent plus the coordinator, then the review.
- **Machine:** this host, the GPU free during gates; one suite at a time (the gates alone take
  about 2.5 hours: the sequential form ~95 min and the parallel ones).
- **Duration:** about 3 days (the decision record's estimate, a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the parallel-gate row and the four rows opened 2026-12-05 (section 6).
2. `docs/history/owner_decisions_2026_12_05.md`: decision 2 and section 5.1.
3. `docs/history/parallel_gate_stage1_2026_12_05.md`: sections 1, 2, 2b and 6.
4. `docs/design/testing_lanes.md`, section 6.
5. `docs/history/suite_split_2026_11_27_peels.md` (the peel lists; refresh them on the tree).
6. `docs/experiences.md`: "A file run alone is an order the suite never had", "Exactly once is a
   property of what the parser can see", "A wrapper around top-level code is a scope", "A suite
   file is addressed through the parser, not through its indentation", "A merged log interleaves
   its streams", "One suite at a time on one machine, whatever the worktree", "A census is a
   snapshot of one tree; the edits it drives must land on that tree", and from 2026-12-05 "Units
   removing spellings in parallel decide the stored form each their own way" (decide shared rules
   before a fan-out).

## 6. Binding decisions and open questions

Binding: decision 2 (stage 2's scope and target; "full gate before every push" unchanged), the
standing rules of the decision record's section 4, and the one-interview rule
([guide](guides/session_handoff.md), step 5). Questions for the owner at approval, asked together
in one interview:

1. The setup of section 4, or another split?
2. The `AGENTS.md` text: the parallel form becomes the default full gate (plain `Pkg.test()`), the
   sequential form kept as `parallel=1` or a named form, the "opt-in until stage 2" wording
   removed. The session drafts the exact text before the interview and asks for it word for word.
3. CI split into parallel jobs (`.github/workflows/ci.yml`): approve the change of the workflow?
4. The push: once the batch's gates are green (parallel, CUDA active, and the equivalence run),
   push without asking again?
5. The owner rows opened by the API cleanup (each a decision, answerable at this interview even
   though the work is a later batch's):
   (a) **one rule for the stored forms of removed spellings** -- the cavities' `beta0` is refused on
   every route, old snapshots included, while the radiation `sigma` and the strong beam's `mean` and
   `hvoffset` stay readable where stored and are writable as new input through the override routes;
   (b) **`Beam`'s explicit `rng`**: a supported convenience or a replaced spelling;
   (c) **the PTC finite-length cavities' `beta0` alone**: does decision 4's rule apply;
   (d) **a cavity reference at rest**: decision 4 kept "`gamma0 >= 1`"; the batch refuses `gamma0 = 1`
   and a non-finite reference (they tracked to NaN; `ReferenceParticle` refuses the same): confirm.
   The fourth row, a stray cavity key refused only at compile, is a nit for the hygiene batch.

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A peel changes what runs before a file: run each new file alone with `keep_going=true` before the
  gate (stage 1's finding, a stream-id pin that leaned on `core.jl`'s state).
- CUDA-only testsets are invisible to CPU checkpoints: the API cleanup's units passed every CPU run
  and its keep-going diagnostic run with CUDA active found three red testsets; keep the CUDA-active
  diagnostic run before the gate.
- The extracted runner keeps only the first method of a helper (a `todo.md` row): a block red under
  it may be green under the driver; confirm with `only=<file>`.
- A merged log interleaves its streams: the comparator keys on content.

## 8. Approval

**Approved, 2026-12-05,** in one interview at the start of the session that carries out plan
step 3, after its check of section 1: the state as recorded (`main` level with `origin/main` at
`3b6cada` after a fetch, clean, the two worktrees, no jobs, the GPU idle); CI run 511
(id 47583905692) for `3b6cada` still in progress at the check, recorded at the batch's record
commit.

The owner's answers:

1. **Setup:** as section 4 recommends: the coordinator at xhigh; one peel agent at high in a
   worktree (the moves through `test/move_testsets.jl`, structural checks only); an independent
   review of the driver and CI changes at xhigh; the session creates and retires its worktrees.
2. **`AGENTS.md`:** approved word for word as drafted. The `test/runtests.jl` source-map bullet
   reads "(the lanes, `only=`, `parallel=`, `shard=`, the layout tripwire, the include list)".
   The matrix's commands: the full gate's comment becomes "full gate at CI settings, each suite
   file a worker process: the finish line for every class but one" over the unchanged plain
   `Pkg.test(julia_args=["--threads=4"])`; the fourth command becomes "the same full gate in one
   process, file after file: the reference of an equivalence run" over
   `Pkg.test(test_args=["parallel=off"], julia_args=["--threads=4"])`. The paragraph's sentences
   from "The parallel form is the full gate" to "CI runs the sequential form." become: "The full
   gate runs every suite file as a worker process, slowest first, at most `parallel=<N>` at a
   time (the default derived from the machine and printed), and counts when its accounting
   testset is green: the same testsets under the same settings, each exactly once, shown
   equivalent to the sequential form (`parallel=off`, an equal gate) on one tree
   (`docs/design/testing_lanes.md`, section 6); `keep_going=true` makes it a diagnostic, never a
   gate. CI splits the same gate into parallel jobs, one `shard=` each, and is green only when
   every job and the job that joins their accounting are."
3. **CI:** approved: K parallel jobs (about 4 to 6, balanced by measured per-file times), each
   `shard=k/K` at `--threads=4` with the core-dump and crash-report steps, each uploading its
   accounting report; one final job joins the reports and asserts every suite file and every
   testset unit ran exactly once across the shards under one settings record.
4. **Push:** once the batch's gates are green (the parallel form, CUDA active, its accounting
   green; the sequential form on the same tree for the equivalence; the repeat runs), push
   without asking again: first to a temporary branch to see the split CI green, then `main`,
   then delete the temporary branch. A red gate is recorded and reported, never pushed.
5. **The owner rows of section 6** (decisions recorded in their `todo.md` rows; the work is a
   later batch's):
   (a) **refuse everywhere:** a stored key of a removed spelling (the thin cavities' `beta0`,
   the radiation `sigma`, the Gaussian strong beam's `mean` and `hvoffset`) is refused by name on
   every route, the reading of a machine file written before the cleanup included (standalone
   TOML and the snapshot a run artifact embeds; the remedy is to re-export), and the committed
   snapshots that store one are regenerated (`examples/weak_strong_machine_description.toml`
   stores `mean` and `hvoffset`). Asked at the interview what an "old snapshot" is, the answer
   given: a file `write_machine` wrote before 2026-12-05, standalone or embedded in an artifact
   under `/machine_snapshots/<sha256>`;
   (b) **`Beam`'s explicit `rng` is a supported convenience:** the two "deprecated path"
   comments corrected, documented as ignoring `rng_id` and making no cross-backend claim, a
   schema entry if it is public configuration;
   (c) **the PTC finite-length cavities take decision 4's rule:** `gamma0` or the energy as the
   one reference input, `beta0` derived at compile, `beta0` alone refused by name;
   (d) **confirmed:** a thin cavity's reference is finite with `gamma0 > 1` strictly; the
   refusal of `gamma0 = 1` and of a non-finite reference stays as landed.
