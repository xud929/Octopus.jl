# Common rules for every unit of the simplification batch's fourth session (2026-12-13)

Octopus is a Julia accelerator-physics package (the root of your worktree). The session is the fourth of the **rounding
policy's simplification batch** (`docs/design/rounding_simplification.md`, the note): the follow-ups the third session
left, as the owner answered them today (`docs/HANDOFF.md` section 8, short; sections 3 and 6 for the questions). Read
`AGENTS.md` first (invariants, verification matrix), then your brief, then what it names. `docs/experiences.md` is long:
read the lessons your brief names and every lesson from "A file that stops at its first failing unit hides every unit
after it" to "Small lessons of the rounding simplification batch's third session" inclusive (the last two sessions').
The third session's record is `docs/history/simplification_batch_s3_2026_12_12.md`; its evidence (reports, the second
review pass's leads `RV2/RV2_leads.md`, probes and outputs) is `docs/history/simplification_batch_s3_2026_12_12_evidence/`.

## Setup (first)

- Your worktree was created at `origin/main` (`1295e006`), one commit BEHIND the session's base. Bring it to the base:
  `git merge --ff-only 04d71c19` and check `git rev-parse HEAD`. The repo's local `main` moves as the coordinator
  integrates units; you can read it (`git log main`), never write it. When the coordinator tells you a unit landed,
  `git rebase main` (your commits on top) at a moment no suite run of yours is reading the tree.
- Every Julia command through your wrapper
  `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-<UNIT>` (a depot of its own; never
  plain `julia`; the first run precompiles for some minutes). Pin CPU work to your NUMA node with
  `numactl --cpunodebind=<n> --membind=<n>` (your brief names it). Suite files:
  `<wrapper> --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=<name>"], julia_args=["--threads=4"])'`
  where `<name>` is the file name WITHOUT `test/suite/` and WITHOUT `.jl` (e.g. `only=rounding_float64`). One suite run
  at a time per unit, and **no other process of yours compiles Octopus in your depot while a suite runs** (core.jl's
  precompile check goes red otherwise: the third session's lesson).
- **Read a suite run's accounting, not its last line.** A suite file stops at its first failing top-level testset and
  every later testset in it does not run: the driver's accounting names them ("exactly-once violations"). Report "green"
  only for testsets that ran; when an early one is red, run the later ones extracted (`test/run_extracted_testsets.jl`)
  and say so. The two rounding files (`rounding_float64`, `rounding_float32`, about 20 and 17 min each with CUDA active)
  are read WHOLE on your final tree if you touched anything they read. **A commit or a rebase in your worktree voids a
  suite run reading it**: commit between runs, or run the suite from a detached worktree of your commit.
- **A unit that moves a kernel, a reference or a scale re-reads every declaration its ops reach** (`grep -rn
  'DeclaredClass(' src`; a bound is the census's worst at every turn up to the row's, x 4, rounded up to a power of 2:
  the rule `rounding_suite_declared_bounds` holds) and lists each in its report with its old and new bound.
- **A check whose inputs come from the CUDA arm** (a CPU-against-CUDA reading, a device result) gets a named, visible
  skip where CUDA is inactive, never a comparison against an empty reading (CI's runners have no GPU: CI run 528). If you
  add or change such a check, run its suite file once with `CUDA_VISIBLE_DEVICES=` as well.
- The GPU (one RTX 4500 Ada, 24 GB, attached to NUMA node 0) is SHARED by three units and a reviewer. Unit W has
  priority for timing runs. When you time anything on the GPU, check `nvidia-smi --query-compute-apps=pid,process_name
  --format=csv` before and after and state the co-tenants in the output. Never kill a process you did not start.
- Scratch: `/tmp/claude-octopus-sb4/<UNIT>/` for small files (`/tmp` has about 10 GB free and holds the depots: no bulk
  there); bulk output to `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/<UNIT>/`. Each
  output file starts with the command that made it, the tree (`git rev-parse --short HEAD`) and the pinning. Write files
  with the Write tool where you can: a Bash heredoc whose text contains the letters g-i-t (even inside `digits`,
  `longitudinal`) can be refused by the worktree guard; never `cd` out of your worktree in Bash (use absolute paths).

## Who owns which file (so that the units' commits cherry-pick cleanly)

| unit | owns |
|---|---|
| W | `src/math/SpecialMath.jl`'s Float64 Faddeeva path (`_faddeeva_w_cf_reim` and its callers' Float64 branches; not the Float32 functions), `src/elements/strong_beam.jl` (the near-round constants and switch, `_declared_class(::GaussianStrongBeam)`, the kick), `src/track/strong_beam_track.jl`, `validation/near_round_gaussian_transition.jl`, `validation/faddeeva_bigfloat.jl`, `docs/theory/near_round_bassetti_erskine_switch.md`, the strong-beam rows of `_rounding_instances` and their turn pins, the Faddeeva Float64 testset of `test/suite/elements_tracking.jl` and the strong beam's testsets |
| D | every `_declared_class` method but the strong beam's and the solenoid's, and their guard constants (`src/elements/{lattice_magnets,misalignment,patch,radiation}.jl`), `src/track/Track.jl`'s `DeclaredClass` and `_merge_declared`, `src/contracts/rounding_reader.jl`'s G (`_rounding_member`, envT, `_rounding_g`) and the declarations' half (`_todo_open_rows` through `_rounding_declaration_problems`, `_rounding_declaration_beyond_rows`), `_rounding_survival_turns` and the survival gate, the lattice, patch and misalignment rows of `_rounding_instances`, `test/suite/common.jl`'s `ROUNDING_DECLARATION_WITNESSES` and `rounding_suite_declarations` / `rounding_suite_declared_bounds`, the declarations' testsets |
| S | `src/elements/solenoid.jl`'s `_declared_class` and guard, the solenoid rows of `_rounding_instances` (and their lines in the witness table, D's: minimal), `ext/OctopusForwardDiffRules.jl` (the dual rule of `faddeeva_w`) and its test, `src/math/SpecialMath.jl`'s Float32 functions (RV2-13's edges; not the Float64 path), `src/elements/strong_beam.jl`'s `_near_round_moments_0_6` alone (W's file: touch nothing else there), the pin check at the end of `_rounding_instances`, `test/suite/common.jl`'s `rounding_suite_instances` cache and the turns testset, the reader's number printing, the Forest-Ruth source tripwire in `test/suite/elements_tracking.jl` |

A change you need in another unit's file: make it minimal, say so in your commit message and report (the coordinator
resolves the cherry-pick), or ask the coordinator in your report. The coordinator integrates each unit onto `main` by
fast-forward or cherry-pick as it lands and tells the others (SendMessage) to rebase.

## What you may change

- You commit on your own branch; you never push, never touch `main`, never edit the ledger (`docs/todo.md`,
  `docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`) nor `docs/README.md` nor the evidence
  directory's `README.md` nor `docs/design/rounding_simplification.md`: the coordinator writes them from your report.
  Probes and small outputs (no file over about 125 kB) go under
  `docs/history/simplification_batch_s4_2026_12_13_evidence/<UNIT>/{probes,out}/` and are committed with your work;
  strip trailing whitespace from outputs before committing (`git diff --check` must be clean).
- Red first: every behavior you change gets a test shown to fail on the base and pass after (run the new test against
  the base's `src/` and keep the output). Before changing acceptance or rejection semantics, find every test, contract
  and validation script probing the old behavior (`AGENTS.md`'s invariant) and list them in your report.
- Every branch reachable from a CUDA kernel compiles as device IR (static throw messages); a concurrency surface keeps
  the `Core.Box` tripwire green and is thread-count invariant.
- The owner's answer on decisions (section 8, answer 4): a declaration by the census's rule, or a documented limit, is
  decided in this session on your measurement; **a kernel rewrite is not made**: describe it (what, why, the measured
  gain you expect) in your report as a proposal, and the coordinator carries it as a row to the next interview.
- A defect found outside your scope: reported with a reproduction, not fixed.

## Commit and report

- `git commit -F <file>`; subject `type(scope): lower-case summary`; body: what changed, why (the lead or the owner's
  answer), the red-first evidence, every moved pin or digest with its numbers, the checks run with their result lines,
  and "no gate ran: the session's full gate covers it before the push"; last line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Your FINAL MESSAGE is your report (the harness refuses a subagent's write of a report file; the coordinator saves it
  as `docs/history/simplification_batch_s4_2026_12_13_evidence/<UNIT>/report.md`): branch and commits; what changed and
  each decision with its measurement; the red and green runs; every moved pin and bound with numbers; each suite file or
  script run with its result line, its accounting (units run, exactly-once violations) and minutes; what did not run;
  proposals (kernel rewrites) and findings not fixed, each with a reproduction. State numbers, not adjectives.
- Stop and report after about five hours of work in any case: commit what is done at a clean boundary and list exactly
  what remains.
