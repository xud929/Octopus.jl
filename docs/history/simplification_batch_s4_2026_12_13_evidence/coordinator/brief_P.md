# Unit P brief: the pitched frame's exact bound declared from where its B begins (review leads RV3-20, RV3-19; 2026-12-13)

You are unit **P** (effort high), a small fix unit after unit D landed. Read `briefs/common.md` beside this file first,
with these changes: your BASE is **`7fa7721f`** (`git merge --ff-only 7fa7721f`: units W and D have landed; unit S lands
during your work: when the coordinator tells you, `git rebase main`); your wrapper is `.../bin/jl-P`; CPU on NUMA node 0
(`numactl --cpunodebind=0 --membind=0`); the GPU is shared with the reviewer and S. Unit D is retired: you own
`src/elements/misalignment.jl`'s `_declared_class` (the pitched frame) and the pitched rows and witness entries in
`src/contracts/rounding_reader.jl` and `test/suite/common.jl`. Evidence dir:
`docs/history/simplification_batch_s4_2026_12_13_evidence/P/`.

## The leads

The third review pass, `docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/RV3_leads.md` on the reviewer's
branch `worktree-agent-a3d7fbf5a56463f12` (commit `07639b07`; read it with `git show 07639b07:<path>`): RV3-20 and
RV3-19, and RV3-2/RV3-3/RV3-12 for the CPU-against-CUDA bound's history. Unit D's report
`docs/history/simplification_batch_s4_2026_12_13_evidence/D/report.md` (on main), items 4 and 5 and its findings.

- **RV3-20 (Minor):** the pitched frame's exact bound, 32768 (8192 on the base, the same shape), is declared at any
  pitch above zero. A 0.4 m quadrupole and a 0.25 m sextupole pitched 1e-6, 1e-5 or 1e-4 read 1.6 to 64 ulps on x,
  px, py and z, which X alone would pass; under the declaration those coordinates are held at 32768, so X stops reading
  them on every slightly pitched magnet. The exact B starts near 1e-3 (sextupole py 554 at 1e-3, 4.6e3 at 10 mrad). With
  it, D's finding: in Float32 a 1 m offset-only bend gets a pitch sine of 7.45e-9 and takes the pitched cause (py held
  at 32768 where it reads about 2).
- **RV3-19 (Note):** the kicked body's documented limit says "A up to 4 rad, at most 0.74" and "B beyond about 3 rad per
  pass"; D's own `kicktotal` SUM lines read Float64 0.946 at 3 rad with 24 steps and 0.978 / 0.998 at 6 rad, A (at most
  0.45) at 4 to 8 rad with 4 to 31 steps, B only at 12.4 rad (Float64 from 8 steps, Float32 from 16) and at 2 steps in
  the quarter-turn band.

## The work

1. **The exact bound from where its B begins.** Choose by a dense measurement (pitches 1e-7 to 1e-2 on a log grid
   dense around 1e-4 to 1e-3, the longest and strongest pitched magnets of the set and of D's scans, quadrupoles,
   sextupoles, octupoles, bends, both precisions, both arms, N 2000, every turn to 3): either declare the exact bound
   only from a pitch where a B is measured (the same threshold form D used for the CPU-against-CUDA bound, a pitch sine
   of 2^-14, if the dense scan reads every instance below it within X), or scale the exact bound by the quantum as the
   CPU-against-CUDA bound is. Prefer the threshold if it holds on the scan (one mechanism for both bounds). Below the
   threshold every instance must read within X undeclared (state the worst ratio); D's Float32 spurious-sine finding
   must resolve with it (show the offset-only bend undeclared and green). Red first: a slightly pitched magnet with a
   planted exact defect on the CPU arm (or the reference) of a size X catches undeclared and the current 32768 lets
   through.
2. **RV3-19:** make the kicked body's documented limit state the measured onset (the numbers above, re-read from D's
   outputs `D/out/*kicktotal*` or re-measured), conservative where it must be, the remedy wording unchanged.
3. Re-read every declaration your change reaches (the pitched frame merges with others on misaligned magnets: the
   merged bounds per coordinate), F2's/D's bounds tripwire and D's "every cause bounds something" check green.

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree with CUDA active, and both again with
`CUDA_VISIBLE_DEVICES=`, each from a detached worktree of your commit **under /tmp** (a tree under the main checkout reads
the main checkout's HEAD in the accounting), `only=core`. Commit subject e.g. `fix(contracts): the pitched frame's exact
bound declared from where its b begins, ...`. Your FINAL MESSAGE is your report (the coordinator saves it). Stop and
report after about three hours in any case.
