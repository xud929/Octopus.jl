# Unit UF brief: the pole faces and the dipole fringe read b0 + kn[1] (2026-12-11)

You are unit **UF** of the Octopus session that runs the first session of the **rounding policy's simplification
batch** (`docs/design/rounding_simplification.md`, approved by the owner today with every default of its section 12).
Octopus is a Julia accelerator-physics package (the root of your worktree). Read `AGENTS.md` first (invariants, the
verification matrix), then this brief, then the note's **section 8** (lines 631-659) and section 11's UF row. You
IMPLEMENT one decided change, with its red-first regression test, its blast-radius search and its evidence. You commit
on your own branch; you never push, never touch `main`, never edit the ledger (`docs/todo.md`,
`docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`): the coordinator does those from your
report.

## The decision (binding; do not reopen)

The owner's answer 2 of 2026-12-11: "the faces and the dipole fringe read b0 + kn[1] (PTC's total `bn(1)`), confirmed
against PTC's source before it lands, the `:exact` and `:drift_kick` twins then equal". The `docs/todo.md` row "The
faces' dipole when b0 and a kick dipole are both set" has the defect and its numbers.

## Setup (first)

- Your worktree was created at `origin/main` (`6cfd0f3`). Bring it to the batch's base: `git merge --ff-only 94781b4`
  (local `main`, the approval commit; markdown only on top of `6cfd0f3`). Check `git rev-parse HEAD` = `94781b4...`.
- Every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-UF`
  (a depot of its own; never plain `julia`). Example: `<wrapper> --project=. --threads=4 <script.jl>`.
- Scratch: `/tmp/claude-octopus-sb1/UF/` (probes in `probes/`, outputs in `out/`; each output file starts with the
  command that made it). Write files with the Write tool where you can: a Bash heredoc whose text contains the letters
  g-i-t (even inside `digits`, `longitudinal`) can be refused by the worktree guard.
- `/tmp` is small (3.8 GB free): keep scratch modest, no copies of depots.
- The GPU (RTX 4500 Ada) is yours alone during this unit; nothing else runs on it.

## What to do

1. **PTC's convention, read in its source** (the note's section 8 names the lines; confirm them yourself): the two
   copies on this host are `/cfs/ad/dxu/Library/AcceleratorCodes/madx-5.03.06/libs/ptc/src/` and
   `/cfs/ad/dxu/Library/AcceleratorCodes/bmad-ecosystem/forest/code/`. `Sn_mad_like.f90` (the SBEND's `K(1)=B0+K(1)`),
   `Sh_def_kind.f90` (`fringe_TEAPOTr`, `FACER`, `FRINGE_dipoleR`, `wedger`, `SSECH1R`, `EDGER`, `MULTIPOLE_FRINGER`).
   If anything reads differently from the note, STOP the code change and report it.
2. **Red first.** Write the twins' regression test before the fix and show it red on the base: R1-3's (a) and (b)
   (reproductions in `docs/history/designs_at_compile_2026_12_10_evidence/probes/R1/probes/warnmiss.jl` and `dualb0.jl`;
   the note's section 8 gives the parameters and the numbers: (a) `:exact` against `:drift_kick` px -2.0e-6 against
   1.8e-13 on the base; (b) a ForwardDiff dual b0 of value 0 against the Float64 element, 4.81e-6 in x). Put it in the
   suite file that holds the lattice-magnet face/fringe tests (`test/suite/elements_tracking.jl`, near the faces'
   testsets; follow the file's conventions, a testset title that names the convention and "the simplification batch's
   unit UF"). State each tolerance with its cause (the integration's own 1.8e-13 / R1-3's 6.5e-19 without faces). Keep
   the red run's output.
3. **The change** (section 8, "What changes"): `_bend_strength(b0, kn)` becomes `b0 + kn[1]` (`kn[1]` where N >= 1,
   else `zero(T)`... mind the types: b0 and kn share T; a dual or a complex b0 must still work), read by the entrance
   and exit faces and the hard-edge dipole fringes (`_entrance`, `_exit`: `_face_c`, `_fringe_dipole_exact`,
   `_fringe_dipole_sad`, the SAD soft edge, `_wedge_after_rot`, `_wedge_before_rot`), by `_face_pair_is_identity` and by
   `_sad_soft_edge_unmeasured`. Re-walk every reader (`grep -rn _bend_strength src/`) and every call of each reader;
   check the multipole fringe's `drop1` still leaves kn[1] to the dipole fringe. The `LatticeMagnet` docstring's "the
   faces must see the same field either way" becomes true; the compile comment at `lattice_magnets.jl:3240-3256` and the
   theory note `docs/theory/lattice_hamiltonian_and_conventions.md` (around lines 618-633) lose their exception: rewrite
   them to state the convention, citing the PTC lines you confirmed (file:line in both copies). Check
   `_bend_strength`'s other readers' sense where kn[1] = -b0 (the total zero: is the face pair then the identity? say
   what PTC does there and match it).
4. **CUDA-reachable**: these functions run inside the fused CUDA kernels. Every branch must compile as device IR (no
   dynamic message, no allocation): run the CUDA arm of your tests and `validation/tracking_backend_consistency.jl`
   (CUDA) on your branch; read its verdict line, and its wall time against its 1800 s guard.
5. **The blast radius** (`AGENTS.md`: "Before changing acceptance or rejection semantics, find every contract and test
   probing the old behavior"): find every test, pin, digest, contract, example or validation script whose magnet has
   b0 and kn[1] both nonzero with faces or the dipole fringe (grep the suite for `b0=` together with `k0`/`kn`/`k1`
   spellings that set kn[1], and the `e1`/`e2`/`fint` face keywords; the PTC comparison files `test/suite/ptc_elements.jl`,
   `madx_ptc.jl`). Run at least `only=elements_tracking.jl`, `only=ptc_elements.jl`, `only=madx_ptc.jl` and
   `only=cuda.jl` on your final tree (`Pkg.test(test_args=["only=<file>"], julia_args=["--threads=4"])` through your
   wrapper; one at a time, never two suites at once). A pin that moves is re-pointed only with the number it moved by
   and the reason; nothing is loosened to make a red pass.
6. **The fingerprint** (`validation/lattice_magnet_fingerprint.jl`, read its header): `run` the base tree (a detached
   checkout of `94781b4` in your scratch, `git worktree add --detach`, removed after) and your tree, each in its own
   process, both `cuda`; `compare`; the cases that move must be exactly the `:exact` magnets with b0 and kn[1] both
   nonzero and faces or the dipole fringe (name each with its size in ulps of scale); every other case bitwise. Then
   re-record the committed table `validation/lattice_magnet_fingerprint_digests.tsv` on the moved cases only, its header
   stating every moved array with its size against `94781b4` (follow the header's existing pattern for plan step 8's
   unit KR). Same for `validation/strong_beam_kick_fingerprint.jl` only if it holds such a magnet (it should not).
7. **Commit** on your branch, one commit (or two: the red test, then the fix, if that reads better), message through
   `git commit -F <file>`: subject `fix(elements): ...` lower case; body: what changed, why (the owner's answer 2, PTC's
   lines), the red-first evidence, the moved pins and fingerprint cases with their numbers, the checks run and
   "no gate ran: the session's full gate covers it before the push"; last line
   `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Probes and their outputs that support a claim in the
   commit go under `docs/history/simplification_batch_s1_2026_12_11_evidence/UF/` in the same commit (small text files
   only; the coordinator writes that directory's README).

## Rules

- `docs/experiences.md` applies; in particular "A fix's neighbours include the walker and the twin that did not change",
  "A moved pin has copies the fix did not move", "A red check is test code, and it must be red for the defect's reason",
  "An exact kernel breaks the pins that leaned on its rounding", "Nothing that recompiles may run while a gate or a
  launcher does" (one suite at a time in your depot).
- Every number you report names its script, output file, tree, precision and particle count. Report what did NOT run.
- Stop and report after about three hours of work in any case, saying what remains.

## Report

Your FINAL MESSAGE is the report (the coordinator saves it; also write it to `/tmp/claude-octopus-sb1/UF/report.md` if
the harness lets you): your branch name and commit hash(es); the PTC lines confirmed; the red run and the green run;
every reader re-walked; the blast-radius list (each hit, moved or not, with numbers); the fingerprint compare's summary
and the moved cases; the backend-consistency verdict and wall time; each suite file run with its result line and
minutes; anything surprising (a defect found on the way is reported with a reproduction, not fixed); what the todo row's
closure should say.
