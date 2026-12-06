# Handoff

**Status: approved** (2026-12-06, as proposed; the answers in section 8). Written 2026-12-06 by the session that carried out plan step 5,
`green_cache` ([record](history/green_cache_2026_12_06.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's
  word given at plan step 5's interview (after the batch's green full gate). Check: `git status -sb`
  shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an
  ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file, `f5598d0`, `65386d0`, `d97376d`, `4072cbb`,
  `552e3a0`, `e8fdd39`, `a637957`. Check: `git log --oneline -8`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's two unit
  worktrees are retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI: run 515 (id 47706628554) on `a3f48a1` is RED** (completed 2026-12-06T22:26:35Z). Shards 1-4 and
  6 green; shard 5 (job 146262540169) red: `core.jl` failed in "The parallel gate's driver reports a
  failing, a crashed, a hung and a missing worker, and every testset not run exactly once", and the join
  (job 146273506116) reports the four violations that follow (`core.jl` ended failed; its units 21-23 not
  run). The same testset was green in this batch's full gate on `f5598d0`, in the fast lane on `a3f48a1`
  and in four concurrent extracted runs on this host (`result/plan5_2026_12_06/ci515/`); the batch did
  not touch `test/parallel_driver.jl`, `test/suite/core.jl` or `test/runtests.jl`. The failing assertion
  is unknown: the job log and the `crash-report-5` artifact need the owner's authentication (401 without
  a token; `gh` is absent). Read the runs from the public Actions API:
  `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations in `.../check-runs/<job id>/annotations`.

## 2. Done in the last session

- **Plan step 5** ([record](history/green_cache_2026_12_06.md)): stage A by the coordinator (the switch,
  the renamed knobs, one table of removed option spellings read by every route, growth 0 exact reuse);
  unit N1 (the CPU and MPI node cache: 4.60 -> 1.54 s per collide); unit N2 (the CUDA node cache, -11 to
  -25 % per turn; the wavefront Green switch measured and removed; the Green code from one source); an
  independent review in two halves (one pre-existing defect, gaps and docs, all fixed with red and
  green); a diagnostic that found one stage-A defect (the harness headers) and was stopped as
  contaminated by the coordinator's own recompiles; seven lessons.
- **Gates:** the full gate in its parallel form, CUDA active, green on `f5598d0` (28 workers `ok`, 720 testset units each once, 169,566 passes, 21.5 min); a keep-going diagnostic on `d97376d` stopped as contaminated (the record, section 2); the markdown-only commit carrying this file passed the fast lane on its tree before the push (the record, section 4).
- **Owed:** CI run 515's red, investigated and recorded (section 3, first item); a `todo.md` row for it.

## 3. The next task: plan step 5b, the leftovers of plan steps 4 and 5

**First, before plan step 5b: CI run 515's red** (section 1). The failing testset is the parallel-gate
driver's self-test in `core.jl` (test/suite/core.jl, "The parallel gate's driver reports a failing, a
crashed, a hung and a missing worker, ..."), whose wall-clock limits are short: a 2 s silence limit and a
6 s wall limit for the shell workers, and 120 s and 30 s waits for the housekeeping and parent-death
workers (the parent watch during a load, added by plan step 4, first ran on CI in run 514, green). The
leading hypothesis is a timing flake on CI's runner, not a defect of plan step 5; it is unconfirmed until
the failing assertion is read. Steps: the owner reads the failed assertion from job 146262540169's log
(or the `crash-report-5` artifact) or re-runs the job; the assertion decides the fix (a limit that
scales with the runner, or a real defect in the driver); a regression check red on the failing
condition; the ledger records CI run 515 and the fix. Gate: test infrastructure, full.

The `todo.md` row "Plan step 4's leftovers: review and unit leads" (the owner's placement of
2026-12-06), whose items (c) and (d)'s green code plan step 5 closed.

- **In scope.** Its open items: (a) the override guard family; (b) the class form's `gamma0` message;
  the rest of (d) (the Gaussian-PIC receipt's echoed flags, decided: drop them; the launch-config
  contract's hand-spelled flags; the moment observer's hand-spelled cap 256); (e) the three Float32 and
  aspect-ratio candidates; (f) the `::Bool` keyword sweep; (g) the extracted runner's `Logging`; (h) the
  slicing note's number; (i) the census's text needles; (j) the recorder pin on a fresh recorder per
  reading; and the work the owner's answers carry: (k) the zero graph below cap 1 and
  `_dispersion_to_graph` deleted; (l) `Beam`'s Gaussian and RNG keywords a schema class; (m) the PTC
  cavities' omitted `gamma0` from the executing beam's reference; (n) the patch's `convention` at
  construction; (o) a removed keyword given as `nothing` refused; (p) the receipt's echoed flags dropped
  and `device = true` in the CUDA pair-schedule receipt; (q) the parent watch for the worker's whole
  life. Plan step 5 added (r)-(v): (r)-(u) need the owner's answer (section 6), (v) the validation
  scripts that run `:node` at the default cache re-run.
- **Out of scope**, unless the owner's answer adds them: every other plan step (6 onward).
- **Routing rows.** "Add or modify an element" (m, n, o), "Add or modify a solver, policy, or public
  option" (l, p, r), "Add or modify a contract or analysis" (k, r), "Change CUDA-reachable or concurrent
  code" (d, e, p, s), test infrastructure (g, i, j, q), "Finish and commit any change".
- **Gate owed:** full, CUDA active (the default parallel form, its accounting green).
- **Done:** each item red then green at its consumer; the neighbour audit; the gate; the record; pushed
  only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator; the units at high; the closing
  review at xhigh.
- **Fan-out:** four units by area, so no two touch one file: elements and lattice (a, b, m, n, o);
  analysis and beam (k, l); strong-strong and CUDA (the rest of d, e, p, s, t, u); test infrastructure
  and sweeps (f, g, h, i, j, q, v). The removal rule for (o) is the one table's (`_REMOVED_STORED_KEYS`
  for stored keys, `_REMOVED_OPTION_SPELLINGS` for options): decide the mechanism in the briefs.
  **Hand the units their base explicitly** (the lesson "An agent worktree starts at the remote's main"):
  push a stage before the fan-out, or give each brief the patch.
- **Machine:** this host, the GPU free during the gate; one suite at a time and **no Octopus compile
  anywhere while a suite runs** (the lesson "A recompile anywhere during a suite run can delete the image
  its workers mapped"). The full gate is about 23 minutes.
- **Duration:** about 2 to 3 days (a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the row "Plan step 4's leftovers" (items (a)-(v)).
2. `docs/history/green_cache_2026_12_06.md`: sections 3 and 5.
3. `docs/history/hygiene_batch_2026_12_06.md`: sections 3 and 6 (the origin of (a)-(q)).
4. `docs/experiences.md`: the seven lessons of 2026-12-06 at the end of the dated list, and "A shared
   rule decided before a fan-out still needs its mechanism decided".

## 6. Binding decisions and open questions

Binding: the owner's answers of 2026-12-06 (the previous handoff's section 8, in git history at
`e8fdd39`; the leftovers row carries them), the standing rules of the decision record's section 4, the
one-interview rule. Questions for the owner at approval, asked together in one interview:

1. CI run 515 (section 1, section 3's first item): the failed assertion from job 146262540169's log (the
   owner's access), or a re-run of the job; and whether its fix goes first in this batch (recommended)
   or a batch of its own.
2. The setup of section 4, or another split?
3. The push: once the batch's gate is green, push without asking again?
4. Plan step 5's questions ([record](history/green_cache_2026_12_06.md), section 5): (r) an
   `interaction_grid` field for `StrongStrongPICBackendConsistencyContract`; (s) remove the dead
   `green_cache` argument of the CUDA PIC routes; (t) the slice-pair route asserting its cache type; (u)
   rename the cache's internal "slice pair" names.

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- Units removing or refusing spellings in parallel decide the mechanism each their own way: name it in
  every brief.
- An agent worktree starts at `origin/main`; a recompile during a suite run deletes the image its
  workers mapped; a stopped coordinator leaves its workers running.
- A refusal of a retired name is a read of it (header-drift checks); a growth-type default moves
  coverage pins far from its code.

## 8. Approval

**Approved, 2026-12-06** (the plan step 5b session's opening interview), as proposed. The answers to
section 6:

1. CI run 515: its fix goes first in this batch, from the failed assertion the owner pastes from job
   146262540169's log; the fix also makes CI's failure annotation carry the failed assertion's text,
   so a later red reads without the owner's authentication.
2. The setup of section 4: four units by area. The coordinator makes the CI 515 fix first (it shares
   the driver's files with item (q)) and hands every unit that local commit as its base.
3. The push: once the batch's full gate (parallel, CUDA active, its accounting green) is green on the
   final tree, push `main` (with the local `91e0674`) without asking again; then watch and record CI.
4. Plan step 5's questions: (r), (s), (t) and (u) all carried out in this batch.

State verified at the start: `main` at `91e0674`, one ahead of `origin/main` (`a3f48a1`), clean; the
main checkout and `paper-cpc` the only worktrees; no jobs, the GPU idle; CI run 515 not re-run, its
public annotations add that `core.jl` failed after 4.9 min and that the join names units 21-23 not
run (unit 22 with an empty title).
