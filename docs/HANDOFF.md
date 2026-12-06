# Handoff

**Status: approved, with changes (2026-12-06; section 8).** Written 2026-12-06 by the session that carried out plan step 3,
the parallel gate's stage 2 ([record](history/parallel_gate_stage2_2026_12_05.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the
  owner's word given at the session's interview (after the batch's green gates, the split CI
  green on a temporary branch first). Check: `git status -sb` shows `## main...origin/main` with
  nothing ahead or behind.
- **The last commits:** the commit carrying this file, `aa62334`, `f478e57`, `0ed6280`, `70f1574`, `2625f1b`, `aa0f555`, `f042515`, `277a533`, `d86611f`. Check: `git log --oneline -10`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's
  two worktrees (`stage2-peel`, `stage2-fix`) are retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'`
  and `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** since this batch CI runs six shard jobs and a join job per push
  (`.github/workflows/ci.yml`); the run of this push, in progress or done. Read it from the
  public Actions API (`gh` is absent): `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`,
  and the jobs of a run with `.../actions/runs/<id>/jobs`; the join's notice annotation (each
  file's minutes on the runners) from `.../check-runs/<job id>/annotations`.

## 2. Done in the last session

- **Plan step 3, the parallel gate's stage 2** ([record](history/parallel_gate_stage2_2026_12_05.md);
  design: [`design/testing_lanes.md`](design/testing_lanes.md), section 6.1): `legacy.jl` peeled
  into eight area files (28 suite files, each a worker); the parallel form the default
  (`parallel=<N>`, the default derived from the machine and printed; `parallel=off` the
  sequential form); workers ordered by measured minutes (`test/suite_minutes.tsv`); the RNG
  bracket around every testset unit (U33-5); CI as six shard jobs and a join job
  (`test/join_shard_reports.jl`); the `AGENTS.md` text the owner approved word for word; an
  independent review (one medium, eight low findings, fixed or recorded); one red unit the first
  diagnostic found (a strong-strong twin bitwise by luck of its stream id, now at a stated 8-ulp
  bound).
- **Gates:** the full gate in its parallel form (now the default) on `f478e57`, CUDA active, twice
  (20.5 and 20.6 min in the workers, every worker `ok`, 689 testset units exactly once, the two
  logs equivalent: 710 rows, 168,151 passes, 3 broken marks); the sequential form shown
  equivalent on `0ed6280` (93.6 min, one row a warning cut read by hand); the six shards and
  their join green locally; a CPU-only keep-going diagnostic green; the markdown-only commits'
  fast lanes green; the split CI green on a temporary branch (run 512, 42 min, the six shard jobs and the join) before the push
  (record, sections 4 and 5).
- **Ledger:** two rows closed into the archive (the parallel gate; the suite split's peels) with
  CI run 511 (green, 93 min); the four rows the interview decided carry their decisions; a new
  row, "The parallel gate's stage 2 follow-ups" (five small test-infrastructure items); four
  lessons in `experiences.md`.
- **Owed:** the CI run of this push (`main`), recorded at the next ledger touch.

## 3. The next task: plan step 4, the hygiene batch and the Twiss tolerances

The `todo.md` rows "The hygiene batch: the audit leftovers' fixes and derived lists" (owner
decision 18) and "Twiss analysis: the owner's acceptance-shape items" (owner decision 14).

- **In scope.** The hygiene row's fixes (U31-6, F-179, the knob-valued `ref_tilt`, the inert
  placement `name` override, the strong beams' undeclared enums, the MAD-X benchmark's coasting
  precondition, the `:extrema` extent overflow, the crab-noise backends driver's exit status, the
  dead `_moment_denominator`, the world-age access in the testset "The standalone theory
  script's constants match the framework's", now in `test/suite/strong_strong.jl`; and the stray
  cavity key refused only at compile, the nit the API cleanup left to this batch); its derived
  lists for hand copies (six CUDA route lists, `_active_cuda_launch`'s `:auto` rule, three
  spectral mesh-arithmetic copies, fifteen deposit ids, five registry restores, the PIC receipt
  shapes, the ForwardDiff twin gate); its additions (a `loss_report` option for
  `StrongStrongTask`; `_cuda_pic_async_luminosity_enabled` measured, removed or declared;
  `validation/gaussian_slicing_convergence.jl` re-run). Decision 14: `_REAL_CLASS_MULTIPLIER`
  from 1 to 3; `_INVARIANCE_RESIDUAL_CAP` from 3 to 1 after measuring how many valid cases have a
  floor in [1, 3); K11 and `c_inv = 256` closed as undecided by any fixture; the
  benchmark-maps header at benchmark C's next regeneration.
- **Out of scope**, unless the owner's answer at the interview adds them: the three rows the
  last interview decided that carry work (section 6, question 4), the stage 2 follow-ups row
  (question 5); every other plan step.
- **Routing rows.** "Diagnose or fix a defect", "Add or modify a solver, policy, or public
  option" (the `loss_report` option: its effectiveness contract), "Change CUDA-reachable or
  concurrent code" (the CUDA route lists, the async luminosity switch), "Add or modify a
  contract or analysis" (the Twiss constants: acceptance semantics, "every probing test found
  first"), "Finish and commit any change".
- **Gate owed:** full, CUDA active (the default parallel form, its accounting green); the
  sequential form is an equal gate if a comparison is wanted.
- **Done:** each fix red then green; every probing test of the Twiss constants found and
  re-measured; the derived lists each with a coverage tripwire; the neighbour audit; the gate;
  the record; pushed only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5.
- **Effort:** xhigh for the coordinator; units at high (mechanical fixes and derived lists), the
  Twiss measurement unit and the closing neighbour review at xhigh.
- **Fan-out:** four to six units in worktrees grouped by file family (CUDA route lists and the
  async switch; the spectral and deposit copies; the elements and lattice fixes; the
  strong-strong option; the Twiss constants), one integrator, one gate on the merged tree; decide
  any shared rule (a derived list's source, a refusal's wording) before the units start.
- **Machine:** this host, the GPU free during the gate; one suite at a time. The full gate is
  now about 23 minutes (the parallel form, eight workers), the sequential form about 95.
- **Duration:** about 4 to 5 days (the decision record's estimate, a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the hygiene row, the Twiss row, the stage 2 follow-ups row, and the rows
   decided 2026-12-05 (the stored forms of removed spellings, `Beam`'s explicit `rng`, the PTC
   cavities' `beta0`) with the stray cavity key's row.
2. `docs/history/owner_decisions_2026_12_05.md`: decisions 14 and 18.
3. `docs/history/twiss_dispersion_analysis_history.md`, "Ledgered, not fixed".
4. `docs/design/testing_lanes.md`, section 6.1 (how the gate runs now).
5. `docs/experiences.md`: "Units removing spellings in parallel decide the stored form each their
   own way" (decide shared rules before a fan-out), "A removed check takes its side effects with
   it", "A bitwise twin that passes on one draw is a claim about that draw", "`muladd` is a 1-ulp
   coin that refactoring flips".

## 6. Binding decisions and open questions

Binding: decisions 14 and 18, the standing rules of the decision record's section 4, the
one-interview rule ([guide](guides/session_handoff.md), step 5). Questions for the owner at
approval, asked together in one interview:

1. The setup of section 4, or another split?
2. Decision 14's measurement first: if more than a handful of valid cases have an invariance
   floor in [1, 3), is the cap still moved to 1 (those cases then refused by name), or does the
   batch stop at the measurement?
3. The push: once the batch's gate is green, push without asking again?
4. The three rows the last interview decided that carry work (the stored forms of removed
   spellings refused everywhere, old machine files included; `Beam`'s explicit `rng` a supported
   convenience; the PTC cavities on decision 4's rule): into this batch, or a batch of their own?
5. The new row "The parallel gate's stage 2 follow-ups" (the comparator's row cut after its first
   count, the process-wide `@allocated` class of about sixty pins, a worker loading when its
   parent dies, the peeled files' section comments, the minutes refresh): into this batch, or
   later?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A fan-out that changes several refusals decides the shared rule once, before the units.
- Moving an acceptance constant changes what every probing test sees: find them first.
- A derived list's tripwire must be shown failing on a synthetic omission.
- CUDA-only testsets are invisible to CPU checkpoints: keep a CUDA-active keep-going run before
  the gate.
- A bitwise pin that fails after a pure move: bisect what changed the data first.

## 8. Approval

**Approved with changes, 2026-12-06** (the owner, at the interview of the session that carries
out plan step 4; the state of section 1 verified first: `main` level with `origin/main` at
`c3b1034`, the tree clean, the two worktrees named, no job running, the GPU free; one difference,
the CI run of this push, run 513 (id 47630673471), done and **green**, about 39 min, owed to the
next ledger touch). The answers to section 6:

1. **Setup:** as section 4 recommends, the units run as background subagents, each in its own
   worktree; the coordinator decides the shared rules (a derived list's source, a refusal's
   wording) before the units start; one integrator, one gate on the merged tree.
2. **Decision 14:** the invariance cap moves to 1 **regardless** of the measurement; every valid
   case with a floor in [1, 3) is then refused by name and listed in the batch's record.
3. **Push:** once the batch's full gate (the parallel default, CUDA active) is green on the final
   tree, push to `origin/main` without asking again, then record the CI run; the session's
   worktrees are retired once their commits are on `main`. A red gate is recorded, never pushed.
4. **The three decided rows join this batch:** the stored forms of the removed spellings refused
   everywhere; `Beam`'s explicit `rng` a supported convenience; the PTC finite-length cavities on
   decision 4's rule.
5. **The stage 2 follow-ups row joins this batch** (its five items; the change class "test
   infrastructure" adds its own checks to the matrix).
