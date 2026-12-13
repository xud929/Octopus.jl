# Common rules for every unit of the faces' offset and Horner loop session (2026-12-13)

Octopus is a Julia accelerator-physics package (the root of your worktree). The owner chose, at this session's
interview, a small code batch of two owner items the rounding simplification batch's fourth session left
(`docs/HANDOFF.md` section 8, short; the fourth session's record `docs/history/simplification_batch_s4_2026_12_13.md`,
sections 5 to 7; its evidence `docs/history/simplification_batch_s4_2026_12_13_evidence/`, with the units' reports
`{W,D,S,P}/report.md` and the third review pass's leads `RV3/RV3_leads.md`). The rounding policy is
`docs/design/rounding_simplification.md` (the census's rule, the reader's X and G, declarations). Read `AGENTS.md` first
(invariants, verification matrix), then your brief, then what it names. `docs/experiences.md` is long: read the lessons
your brief names and every lesson from "A file that stops at its first failing unit hides every unit after it" to
"Small lessons of the rounding simplification batch's fourth session" inclusive (the last three sessions').

## Setup (first)

- Your worktree was created at `origin/main` (`02ed0a53`), one commit BEHIND the session's base. Bring it to the base:
  `git merge --ff-only 465e4705` and check `git rev-parse HEAD`. The repo's local `main` moves as the coordinator
  integrates units; you can read it (`git log main`), never write it. When the coordinator tells you a unit landed,
  `git rebase main` (your commits on top) at a moment no suite run of yours is reading the tree.
- Every Julia command through your wrapper
  `/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/bin/jl-<UNIT>` (a depot of its own; never
  plain `julia`; the first run precompiles for some minutes). Pin CPU work to your NUMA node with
  `numactl --cpunodebind=<n> --membind=<n>` (your brief names it). Suite files:
  `<wrapper> --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=<name>"], julia_args=["--threads=4"])'`
  where `<name>` is the file name WITHOUT `test/suite/` and WITHOUT `.jl` (e.g. `only=rounding_float64`). One suite run
  at a time per unit, and **no other process of yours compiles Octopus in your depot while a suite runs** (core.jl's
  precompile check goes red otherwise).
- **Read a suite run's accounting, not its last line.** A suite file stops at its first failing top-level testset and
  every later testset in it does not run: the driver's accounting names them ("exactly-once violations"). Report "green"
  only for testsets that ran; when an early one is red, run the later ones extracted (`test/run_extracted_testsets.jl`)
  and say so. The two rounding files (`rounding_float64`, `rounding_float32`, about 20 and 17 min each with CUDA active)
  are read WHOLE on your final tree if you touched anything they read. **A commit or a rebase in your worktree voids a
  suite run reading it**, and a tree copied under the main checkout reads the main checkout's HEAD in the accounting:
  run suites from a detached worktree of your commit **under /tmp** (`git worktree add --detach
  /tmp/claude-octopus-fh/<UNIT>/wt <commit>`; remove it when done), or change nothing until they end.
- **A unit that moves a kernel, a reference or a scale re-reads every declaration its ops reach** (`grep -rn
  'DeclaredClass(' src`; a bound is the census's worst at every turn up to the row's, x 4, rounded up to a power of 2:
  the rule `rounding_suite_declared_bounds` holds) and lists each in its report with its old and new bound. A bound
  is read against the best instances it covers too, not only the worst (the fourth session's lesson).
- **A check whose inputs come from the CUDA arm** (a CPU-against-CUDA reading, a device result) gets a named, visible
  skip where CUDA is inactive, never a comparison against an empty reading (CI's runners have no GPU). If you add or
  change such a check, run its suite file once with `CUDA_VISIBLE_DEVICES=` as well.
- The GPU (one RTX 4500 Ada, 24 GB, attached to NUMA node 0) is SHARED by the two units and the reviewer. **Unit H has
  priority for timing runs**: before a GPU suite run or probe longer than a few minutes, F and the reviewer check
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`. When you time anything on the GPU, check it before
  and after and state the co-tenants in the output. Never kill a process you did not start.
- Scratch: `/tmp/claude-octopus-fh/<UNIT>/` for small files (`/tmp` has about 10 GB free and holds the depots: no bulk
  there); bulk output to `/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/<UNIT>/`. Each
  output file starts with the command that made it, the tree (`git rev-parse --short HEAD`) and the pinning. Write files
  with the Write tool where you can: a Bash heredoc whose text contains the letters g-i-t (even inside `digits`,
  `longitudinal`) can be refused by the worktree guard; never `cd` out of your worktree in Bash (use absolute paths).

## Who owns which file (so that the units' commits cherry-pick cleanly)

| unit | owns |
|---|---|
| F | `src/elements/misalignment.jl` (`_survey_frame`, `_misalign_frames`, `_misalign_frames_from`, `_misalign_matrix`, the pitched frame's `_declared_class` causes and their constants), `src/elements/floor_plan.jl`'s misaligned-line frames if the change reaches them, `docs/theory/misalignment_and_patch_maps.md`, the pitched and misaligned rows of `_rounding_instances` and the declarations' beyond rows in `src/contracts/rounding_reader.jl`, their entries in `test/suite/common.jl`'s `ROUNDING_DECLARATION_WITNESSES`, the misalignment testsets |
| H | `src/math/SpecialMath.jl`'s Float64 Faddeeva path (`faddeeva_w_upper_reim` for Float64, `_faddeeva_w_series_reim`, the Weideman loop, their constants and comments; NOT the Float32 functions), `src/elements/strong_beam.jl` and `src/track/strong_beam_track.jl` only if the kick's call needs it, the Faddeeva Float64 testsets of `test/suite/elements_tracking.jl`, `validation/faddeeva_bigfloat.jl` |

A change you need in another unit's file: make it minimal, say so in your commit message and report (the coordinator
resolves the cherry-pick), or ask the coordinator in your report. The coordinator integrates each unit onto `main` by
fast-forward or cherry-pick as it lands and tells the others (SendMessage) to rebase.

## What you may change

- You commit on your own branch; you never push, never touch `main`, never edit the ledger (`docs/todo.md`,
  `docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`) nor `docs/README.md` nor the evidence
  directory's `README.md` nor `docs/design/rounding_simplification.md`: the coordinator writes them from your report.
  Probes and small outputs (no file over about 125 kB) go under
  `docs/history/faces_offset_horner_2026_12_13_evidence/<UNIT>/{probes,out}/` and are committed with your work; strip
  trailing whitespace from outputs before committing (`git diff --check` must be clean).
- Red first: every behavior you change gets a test shown to fail on the base and pass after (run the new test against
  the base's `src/` and keep the output). Before changing acceptance or rejection semantics, or moving results that
  tests pin (digests, values, ulps), find every test, contract and validation script probing the old behavior
  (`AGENTS.md`'s invariant; `grep -rn` over `test/`, `validation/`, `src/contracts/`) and list them in your report.
- Every branch reachable from a CUDA kernel compiles as device IR (static throw messages; `Base.tail` of a long tuple is
  a dynamic call on the device: loop over the whole tuple); a concurrency surface keeps the `Core.Box` tripwire green
  and is thread-count invariant.
- Your brief's own scope only. Any other kernel rewrite (the fourth session's proposals other than yours) is not made;
  a defect found outside your scope: reported with a reproduction, not fixed.

## Commit and report

- `git commit -F <file>`; subject `type(scope): lower-case summary`; body: what changed, why (the row, the lead, the
  owner's answer), the red-first evidence, every moved pin or digest with its numbers, the checks run with their result
  lines, and "no gate ran: the session's full gate covers it before the push"; last line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Your FINAL MESSAGE is your report (the harness refuses a subagent's write of a report file; the coordinator saves it
  as `docs/history/faces_offset_horner_2026_12_13_evidence/<UNIT>/report.md`): branch and commits; what changed and
  each decision with its measurement; the red and green runs; every moved pin and bound with numbers; each suite file or
  script run with its result line, its accounting (units run, exactly-once violations) and minutes; what did not run;
  findings not fixed, each with a reproduction. State numbers, not adjectives.
- Stop and report after about five hours of work in any case: commit what is done at a clean boundary and list exactly
  what remains.
