# Common rules for every unit of the simplification batch's third session (2026-12-12)

Octopus is a Julia accelerator-physics package (the root of your worktree). The session is the third of the **rounding
policy's simplification batch** (`docs/design/rounding_simplification.md`, the note): the fixes of the batch's first
review pass, the owner's answers 1, 2 and 4 of today, and the second review pass. The owner approved the plan today:
read `docs/HANDOFF.md` sections 3, 6 and 8 (short). Read `AGENTS.md` first (invariants, verification matrix), then your
brief, then what it names. `docs/experiences.md` is long: read the lessons your brief names and every lesson from "A file
that stops at its first failing unit hides every unit after it" to the end of that group (the second session's).

## Setup (first)

- Your worktree was created at `origin/main` (`2d2b1ed`), which is BEHIND the session's base. Bring it to the base:
  `git merge --ff-only df4f7f0` (local `main`: the approval, the minutes, the evidence directory). Check
  `git rev-parse HEAD`. The repo's local `main` moves as the coordinator integrates units; you can read it
  (`git log main`), never write it. When the coordinator tells you a unit landed, `git rebase main` (your commits on top).
- Every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-<UNIT>`
  (a depot of its own; never plain `julia`; the first run precompiles for some minutes). Pin CPU work to your NUMA node
  with `numactl --cpunodebind=<n> --membind=<n>` (your brief names it). Suite files:
  `<wrapper> --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=<name>"], julia_args=["--threads=4"])'`
  where `<name>` is the file name WITHOUT `test/suite/` and WITHOUT `.jl` (e.g. `only=rounding_float64`; with `.jl` it
  fails). One suite run at a time per unit.
- **Read a suite run's accounting, not its last line.** A suite file stops at its first failing top-level testset and
  every later testset in it does not run: the driver's accounting names them ("exactly-once violations"). Report "green"
  only for testsets that ran; when an early one is red, run the later ones extracted (`test/run_extracted_testsets.jl`)
  and say so. The two rounding files (`rounding_float64`, `rounding_float32`, about 19 and 17 min each with CUDA active)
  are read WHOLE on your final tree if you touched anything they read.
- **A unit that moves a kernel, a reference or a scale re-reads every declaration its ops reach** (`grep -rn
  'DeclaredClass(' src`; the bounds are the census's worst at every turn up to the row's, x 4, to a power of 2; RV-3 is
  what happens otherwise).
- The GPU (one RTX 4500 Ada, 24 GB, attached to NUMA node 0) is SHARED by six units and a reviewer. Unit F6 has priority
  for timing runs. When you time anything on the GPU, check `nvidia-smi --query-compute-apps=pid,process_name
  --format=csv` before and after and state the co-tenants in the output. Never kill a process you did not start.
- Scratch: `/tmp/claude-octopus-sb3/<UNIT>/` for small files (`/tmp` has about 4 GB free and holds seven depots: no bulk
  there); bulk output to `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/<UNIT>/`. Each
  output file starts with the command that made it, the tree (`git rev-parse --short HEAD`) and the pinning. Write files
  with the Write tool where you can: a Bash heredoc whose text contains the letters g-i-t (even inside `digits`,
  `longitudinal`) can be refused by the worktree guard; never `cd` out of your worktree in Bash (use absolute paths).

## Who owns which file (so that the units' commits cherry-pick cleanly)

| unit | owns |
|---|---|
| F1 | `src/contracts/rounding_reader.jl` from the top through `_rounding_g` (the judging half, ending before `_todo_open_rows`); `src/track/phase6d_track.jl`'s element-boundary hook; `test/suite/common.jl`'s rounding rule helpers (the functions that run the reader on the set and assert its verdicts, NOT the witness table); the red-witness testset of `test/suite/rounding_float64.jl` ("The rounding reader's red witnesses ...") and the reader's constants testset; `validation/rounding_triage.jl`'s copy of the suite's rule |
| F2 | every `_declared_class` method and guard constant (`src/elements/{lattice_magnets,misalignment,strong_beam,solenoid,patch,radiation}.jl`, near the methods), `src/track/Track.jl`'s `DeclaredClass` and `_merge_declared`, `rounding_reader.jl` from `_todo_open_rows` through `_rounding_declaration_problems`, the instance set's rows that serve a declaration (`_rounding_instances`: the marker rows, the pitched magnets), `test/suite/common.jl`'s `ROUNDING_DECLARATION_WITNESSES` and `rounding_suite_declarations`, the declarations testsets |
| F3 | `src/contracts/Contracts.jl` (`_widen_through` and its callers), `src/elements/turn_modulated.jl`'s widening and spectral synthesis, `src/knobs/`, the widening testsets of both rounding files, `validation/tracking_backend_consistency.jl`, the compile-time design formation's MPFR warming (`src/elements/lattice_magnets.jl` near `_formed_design_wide` and `_memoized`, or `__init__`) |
| F4 | `rounding_reader.jl`'s `_rounding_survival_turns`, `_rounding_add!` and the drawing rows' stream ids (`fresh_id` and the radiation rows), the instance-set testsets (the label filter), `validation/strong_beam_kick_fingerprint.jl`'s run |
| F5 | `src/elements/lattice_magnets.jl`'s large-step warning (`_warn_dk_large_step`, `_dk_survival_verdict`, its constants and docstrings), the warning's testsets in `test/suite/elements_tracking.jl`, the theory note's paragraph on the warning |
| F6 | `src/math/SpecialMath.jl` (the Float32 methods of the Faddeeva function), `src/track/strong_beam_track.jl` and the strong beam's near-round switch, `validation/near_round_gaussian_transition.jl`, `validation/faddeeva_bigfloat.jl`, the strong beam's testsets |

A change you need in another unit's file: make it minimal, say so in your commit message and report (the coordinator
resolves the cherry-pick), or ask the coordinator in your report. The coordinator integrates each unit onto `main` by
cherry-pick as it lands and may tell you (SendMessage) to rebase.

## What you may change

- You commit on your own branch; you never push, never touch `main`, never edit the ledger (`docs/todo.md`,
  `docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`) nor `docs/README.md` nor the evidence
  directory's `README.md`: the coordinator writes them from your report. Probes and small outputs (no file over about
  125 kB) go under `docs/history/simplification_batch_s3_2026_12_12_evidence/<UNIT>/{probes,out}/` and are committed
  with your work; strip trailing whitespace from outputs before committing (`git diff --check` must be clean).
- Red first: every behavior you change gets a test shown to fail on the base and pass after (run the new test against
  the base's `src/` and keep the output). Before changing acceptance or rejection semantics, find every test, contract
  and validation script probing the old behavior (`AGENTS.md`'s invariant) and list them in your report.
- Every branch reachable from a CUDA kernel compiles as device IR (static throw messages); a concurrency surface keeps
  the `Core.Box` tripwire green and is thread-count invariant (1 and 4 threads).
- A defect found outside your scope: reported with a reproduction, not fixed.

## Commit and report

- `git commit -F <file>`; subject `type(scope): lower-case summary`; body: what changed, why (the lead or the owner's
  answer), the red-first evidence, every moved pin or digest with its numbers, the checks run with their result lines,
  and "no gate ran: the session's full gate covers it before the push"; last line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Your FINAL MESSAGE is your report (also commit it as `docs/history/simplification_batch_s3_2026_12_12_evidence/<UNIT>/report.md`):
  branch and commits; what changed; the red and green runs; every moved pin with numbers; each suite file or script run
  with its result line, its accounting (units run, exactly-once violations) and minutes; what did not run; anything
  surprising (with a reproduction). State numbers, not adjectives.
- Stop and report after about five hours of work in any case: commit what is done at a clean boundary and list exactly
  what remains.
