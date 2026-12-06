# Handoff

**Status: approved** (2026-12-06, with the owner's answers in section 8; the leftovers row split by the owner). Written 2026-12-06 by the session that carried out plan step 4,
the hygiene batch and the Twiss tolerances ([record](history/hygiene_batch_2026_12_06.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at plan step 4's interview (after the batch's green full gate). Check:
  `git status -sb` shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool
  shell needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file, `6881fdd`, `92e8628`, `bc033ee`, `92e53a4`, `5f9bc4e`, `4aee3ce`, `b89cbb6`, `a84542d`, `7269f76`, `85e5169`, `ce33f60`, `a4a4ea6`. Check: `git log --oneline -14`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's seven
  worktrees (six units and `plan4-fix`) are retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'`
  and `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of this push (six shard jobs and a join), in progress or done. Read it from the
  public Actions API (`gh` is absent): `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`,
  the jobs of a run with `.../actions/runs/<id>/jobs`, the join's notice annotation from
  `.../check-runs/<job id>/annotations`. Job logs need admin rights (403 without a token), so the
  real-class window line (question 1) cannot be read from them; a red shard job names its failing
  testset in its check-run annotations.

## 2. Done in the last session

- **Plan step 4** ([record](history/hygiene_batch_2026_12_06.md)): six units in worktrees (the CUDA
  PIC family's derived lists; the strong-strong options and copies with `loss_report` for
  `StrongStrongTask`; elements and lattice with the PTC cavities on one reference input; the stored
  keys of removed spellings through one table; the Twiss multiplier 3 and cap 1 after a census, with
  F-179; the test infrastructure's follow-ups), the integration (the PTC `beta0` folded into the one
  table), an independent review in two halves (one defect, seven gaps fixed with red and green), the
  record, the ledger (six rows archived, two opened), seven lessons.
- **Gates:** the full gate in its parallel form, CUDA active, green on `6881fdd` (G2: 28 workers `ok`, 711 testset units each once, 169,304 passes, 21.3 min); the first attempt G1 on `92e8628` was red at one assertion the review's own fix broke (a spy's positive control), fixed by `6881fdd`; a keep-going diagnostic green on `bc033ee` before the review; the markdown-only commit carrying this file passed the fast lane on its tree before the push (the record, section 5).
- **Owed:** the CI run of this push (`main`), recorded at the next ledger touch; its shard holding `analysis_twiss.jl` is the first measurement of the real-class window on CI's arm (section 6, question 3).

## 3. The next task: plan step 5, `green_cache`

The `todo.md` row "`green_cache` as a switch keyed by the interaction grid, and the `:node` route's
cross-turn cache" (owner decision 19).

- **In scope.** `green_cache = true` (default) or `false`, one cache entry per mesh the
  `interaction_grid` defines; `green_cache_growth` and `green_cache_min_ratio` replacing the
  `slice_pair_green_*` knobs, the old spellings refused by name (decision 6's rule; the stored forms
  through `_REMOVED_STORED_KEYS`' sibling for solver options, if one is needed: decide the mechanism
  before any fan-out, the lesson "A shared rule decided before a fan-out still needs its mechanism
  decided"); the `:node` route's cross-turn cache on the CPU, CUDA sequential and wavefront, and MPI
  routes, still decided at turn start; node-mode results change at the cache's growth (1.96e-3
  relative at 0.25, exactly 0 at growth 0), declared; a test that growth 0 reproduces the uncached
  result bit for bit; the node speed-up measured.
- **Out of scope**, unless the owner's answer adds them: the two rows plan step 4 opened (section 6,
  questions 11 and 12); every other plan step.
- **Routing rows.** "Add or modify a solver, policy, or public option" (the effectiveness contract for
  the new options and the refusal of the old ones), "Change CUDA-reachable or concurrent code" (the
  node cache on CUDA and MPI), "Benchmark, profile, or optimize" (the node speed-up: baseline first),
  "Finish and commit any change".
- **Gate owed:** full, CUDA active (the default parallel form, its accounting green).
- **Done:** each option red then green at its consumer; the old spellings refused by name; growth 0
  bitwise; the speed-up measured with its baseline; the neighbour audit; the gate; the record; pushed
  only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5.
- **Effort:** xhigh for the coordinator; the units at high; the closing review at xhigh.
- **Fan-out:** two or three units at most (the option and its refusals with the schemas and contracts;
  the CPU and MPI node cache; the CUDA node cache), the mechanism of the refusals decided before they
  start; or one unit with a reviewer, since the work is one solver family.
- **Machine:** this host, the GPU free during the gate; one suite at a time. The full gate is about
  23 minutes (the parallel form, eight workers).
- **Duration:** about 2 to 3 days (the decision record's estimate, a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the `green_cache` row; the two rows plan step 4 opened.
2. `docs/history/owner_decisions_2026_12_05.md`: decision 19; section 5.1 if the gate's time matters.
3. `docs/history/hygiene_batch_2026_12_06.md`: sections 3 and 6 (the review's carried leads and the
   owner's questions).
4. `docs/experiences.md`: "A cache keyed by a quantity that changes every turn is a leak with a long
   fuse", "A shared rule decided before a fan-out still needs its mechanism decided", "A bitwise
   before/after on a CUDA route needs the same tree run twice first", "A verdict taken before a
   widening is not a verdict on what is built".

## 6. Binding decisions and open questions

Binding: decision 19, the standing rules of the decision record's section 4, the one-interview rule
([guide](guides/session_handoff.md), step 5). Questions for the owner at approval, asked together in
one interview:

1. The setup of section 4, or another split?
2. The push: once the batch's gate is green, push without asking again?
3. Plan step 4's ten questions ([record](history/hygiene_batch_2026_12_06.md), section 6; the row
   "Plan step 4's questions for the owner"): the real-class window's margin on CI (the CI run of this push is the first reading; a red `analysis_twiss.jl` shard there is that finding);
   the zero graph below cap 1 and the uncalled `_dispersion_to_graph`; `Beam`'s Gaussian and RNG
   keywords as a schema class; the PTC cavities' required `gamma0`; the patch's `convention`; removed
   keywords given as `nothing`; the in-place stray-key order; the strong-strong `loss_report` default;
   A1's three; D's two. Each answer that carries work goes to a row and a plan step.
4. The row "Plan step 4's leftovers: review and unit leads": into this batch (the PIC `green_code`
   hand encoding and the wavefront switch's measurement sit in the same solver family), into a later
   step, or a batch of its own?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- Renaming solver options refuses the old spellings everywhere a solver is built from stored data:
  decide the mechanism before a fan-out.
- A cache keyed by a quantity that changes every turn grows without bound: bound it and pin its size.
- Bitwise claims on the CUDA PIC routes need the same tree run twice first (atomic deposits).
- A collective verdict judges what each rank will build, after every rank-local adjustment.

## 8. Approval

**Approved, 2026-12-06**, by the owner in one interview at the session's start (the state of
section 1 verified first: `main` level with `origin/main` at `a637957`, clean, two worktrees, no jobs;
CI run 514 on `a637957` green, six shards and the join, `analysis_twiss.jl` on an icelake-server runner).

1. **Setup:** the coordinator lands the switch, the renamed knobs, the refusals of the old spellings,
   the schemas and the contracts on `main` first, the refusal mechanism decided before any fan-out;
   then two worktree units at high effort in parallel (the CPU and MPI node cache; the CUDA node
   cache); an xhigh neighbour review closes; the worktrees retired at the end.
2. **Push:** authorized once the batch's full gate (parallel form, CUDA active) is green on the final
   tree and its record is committed; a red gate is recorded, not pushed.
3. **Plan step 4's ten questions:**
   (1) the real-class window: keep multiplier 3, the question closed (CI run 514 green; a later red is
   a finding, not a pin to widen);
   (2) close the zero graph below the cap (refuse once the floor reaches the zero graph's own
   residual) and delete `_dispersion_to_graph`;
   (3) schema `Beam`'s Gaussian and RNG keywords as a class in `beam_initialization_option_schema`;
   (4) the PTC cavities' omitted `gamma0` is taken from the executing beam's reference (not kept
   required);
   (5) the patch's own `convention` under the construction-time one-table rule;
   (6) removed keywords given as `nothing`: refuse presence;
   (7) the in-place stray-key order: accepted as is;
   (8) the strong-strong `loss_report` default: keep `true`;
   (9) A1's three: drop the Gaussian-PIC receipt's echoed flags; the wavefront switch measured and
   removed in this step (answer 4 below); add a `device = true` key to the CUDA pair-schedule receipt;
   (10) D's two: restructure the recorder pin so each reading takes a fresh recorder; keep the parent
   watch for the worker's whole life (with the exit hook that stops child process groups).
4. **The leftovers row:** split. Its item (c) (`_cuda_pic_wavefront_green_fft_enabled`, measured fused
   against per pair, then removed) and item (d)'s PIC `green_code` hand encoding join this step; the rest
   of the row, with the work answers (2) to (6), (9) and (10) carry, becomes plan step 5b, right after
   this step.
