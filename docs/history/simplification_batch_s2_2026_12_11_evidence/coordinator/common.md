# Common rules for every unit of the simplification batch's second session (2026-12-11)

Octopus is a Julia accelerator-physics package (the root of your worktree). The session carries out the second session
of the **rounding policy's simplification batch**: `docs/design/rounding_simplification.md` (the note, approved with
every default of its section 12). The owner approved the session's plan today (`docs/HANDOFF.md`, section 8: read it,
it is short). Read `AGENTS.md` first (invariants, the verification matrix), then your brief, then what it names.
`docs/experiences.md` is long: read the lessons your brief names, and the section "Small lessons of the rounding
simplification batch's first session".

## Setup (first)

- Your worktree was created at `origin/main` (`448dc3a`). Bring it to the session's base: `git merge --ff-only <BASE named in your brief>`
  (local `main`: the approval and the ledger's answers). Check `git rev-parse HEAD`. The repo's local `main` moves as the
  coordinator integrates units; you can read it (`git log main`), never write it.
- Every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-<UNIT>`
  (a depot of its own; never plain `julia`). Pin CPU work to your NUMA node with `numactl --cpunodebind=<n> --membind=<n>`
  (your brief names the node). Suite files: `<wrapper> --project=. --threads=4 -e 'using Pkg;
  Pkg.test(test_args=["only=<file>"], julia_args=["--threads=4"])'` (the file name without `test/suite/` and without `.jl`, e.g.
  `only=elements_tracking`), one at a time per unit.
- The GPU (one RTX 4500 Ada, 24 GB) is SHARED by the units this session. Unit U3 has priority for timing runs: when you
  time anything on the GPU, check `nvidia-smi --query-compute-apps=pid,process_name --format=csv` before and after and
  say in the output whether another process was on it. Never kill a process you did not start (other units run in other
  worktrees; a `pgrep -f` pattern also matches the shell that runs it).
- Scratch: `/tmp/claude-octopus-sb2/<UNIT>/` for small files (`/tmp` has about 4 GB free: no bulk there); bulk output to
  `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/<UNIT>/`. Each output file starts with
  the command that made it. Write files with the Write tool where you can: a Bash heredoc whose text contains the
  letters g-i-t (even inside `digits`, `longitudinal`) can be refused by the worktree guard; never `cd` out of your
  worktree in Bash (use absolute paths).

## What you may change

- You commit on your own branch; you never push, never touch `main`, never edit the ledger (`docs/todo.md`,
  `docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`): the coordinator writes it from your
  report. Probes and small outputs (no file over about 125 kB) go under
  `docs/history/simplification_batch_s2_2026_12_11_evidence/<UNIT>/{probes,out}/` and are committed with your work.
- Red first: every behavior you change gets a test shown to fail on the base and pass after (run the new test against
  the base's `src/` and keep the output). Before changing acceptance or rejection semantics, find every test and
  contract probing the old behavior (`AGENTS.md`'s invariant) and list them in your report.
- A defect found outside your scope: reported with a reproduction, not fixed.

## Commit and report

- `git commit -F <file>`; subject `type(scope): lower-case summary`; body: what changed, why (the note's section and the
  owner's answer), the red-first evidence, every moved pin or digest with its numbers, the checks run with their result
  lines, and "no gate ran: the session's full gate covers it before the push"; last line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Your FINAL MESSAGE is your report (also write it to `/tmp/claude-octopus-sb2/<UNIT>/report.md`): branch and commits;
  what changed; the red and green runs; every moved pin with numbers; each suite file or script run with its result
  line and minutes; what did not run; anything surprising (with a reproduction). State numbers, not adjectives.
- Stop and report after about five hours of work in any case: commit what is done at a clean boundary and list exactly
  what remains.
