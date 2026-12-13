# Unit D brief: the declarations' findings, measured and decided (2026-12-13)

You are unit **D** (effort high). Read `briefs/common.md` beside this file first. Base `04d71c19`; wrapper
`.../bin/jl-D`; CPU on NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU shared (unit W times on it first).
Evidence dir: `docs/history/simplification_batch_s4_2026_12_13_evidence/D/`.

## The owner's answers you carry out (`docs/HANDOFF.md` section 8)

- **Answer 4:** each finding below is measured first, then decided **in this session**: a declaration by the census's
  rule (the translation case's bound scaled by max(envX, 1), as X is), or a documented limit; a kernel rewrite is only
  proposed, in your report.
- **Answer 5:** the Float32 face cause that never binds is removed.
- **Answer 6 (RV2-10):** a declaration is gated on survival at the turns the row is read.

## Read first

1. `docs/todo.md`, the rows (search their first words): "A stepped bend whose kick carries a gradient ...", "The pitched
   frame: CPU and CUDA differ beyond G inside the guard ...", "G's envT misses a coordinate quantized by a large
   intermediate ...", "A strong translated quadrupole reads beyond the translation declaration's absolute bound ...", "A
   lattice magnet surviving fewer than 3 turns has no declaration at the turns it is read", and the third session's
   small observations (3), (4) and (10).
2. The third session's evidence (`docs/history/simplification_batch_s3_2026_12_12_evidence/`): `RV2/RV2_leads.md` RV2-10
   (line 130), "F2 landed ... checked independently" (line 583: the quarter turn's band) and RV2-12 (line 611) with their
   probes (`RV2/probes/rv2_quarter_pole.jl`, `rv2_pitch_g.jl`, `rv2_g_envt_rows.jl`, `rv2_survival_gate.jl`); unit F2's
   report (`F2/report.md`, "Findings, not fixed" 1, 3, 5, 8; its probe `F2/probes/f2_read.jl <T> <N> scan:<name>`);
   unit F7's report (`F7/report.md`, its guard table and "Findings, not fixed" 1 and 4; probe `F7/probes/f7_read.jl <T>
   2000 <cpu|both> <scan>`).
3. The design note `docs/design/rounding_simplification.md` sections 1 (the reader's X, G and the declarations), 4.1
   and 4.2 (the declared regimes), 6.3 (the survival check); `src/track/Track.jl` (`DeclaredClass`, `_merge_declared`,
   about line 676-800); `src/contracts/rounding_reader.jl` (G and envT: `_rounding_member` about line 72, envT about
   416-476; `_rounding_survival_turns`; the declarations' half; `_rounding_declaration_beyond_rows`);
   `src/elements/misalignment.jl`'s `_declared_class` (about line 310); `src/elements/lattice_magnets.jl`'s
   `_lattice_survives_declared` and `_declared_class` (about line 2664-2760).
4. Lessons (`docs/experiences.md`): "An edge read off a few scan points is not an onset", "A B lives in a parameter
   range, not in a branch", "A unit that removes one of two merged causes re-reads the declaration that remains", "A
   metric's scale is a decision: re-read every witness under a new one", and the third session's small lesson "A declared
   bound is absolute while X scales with envX".

## The work, in this order (stop at five hours and list what remains)

1. **The Float32 face cause (answer 5; small observation (3), F2's finding 5).** It is reached only together with the
   misaligned curved element, whose 8192 bounds the same z (identify it in `misalignment.jl`'s `_declared_class`:
   check, do not assume, that it is "a faced curved body in a rolled frame, Float32"). Remove it, its witness entries
   and any test that names it; show every instance it declared is still declared (by the remaining cause) and green.
2. **The translation's declared bound scaled by max(envX, 1) (answer 4; F7's finding 1).** A 2.5 m quadrupole (k1 2.5,
   nst 8, order 4) offset 0.45 mm reads y 20870 ulps (Float64) / 5351 (Float32) of scale from exact, 0.83 of
   C_A max(envX, 1) with envX about 400, beyond the translation's absolute 4096. Give a declared bound the option to
   scale by max(envX, 1) as X does (a property of the cause, read where the reader applies a declared bound: X's
   comparison, the bounds tripwire, the witness table, the reader's printing), use it for the translation, and re-derive
   the translation's constant by the census's rule in the scaled form over the set's translated instances and a dense
   scan of long and strong translated magnets (offsets 0.1 to 0.5 mm and the guard's edge, lengths to 3 m, the set's
   strongest gradients, both precisions, N 2000, every turn up to 3). Say whether another cause would need the same
   (read each declaration's bound against X's on large-envX instances: the lesson) and leave the others absolute unless
   a measurement says otherwise. The magnet becomes a declared witness (a row), red first on the base.
3. **RV2-10: a declaration gated on survival at the turns the row is read.** Today every lattice-magnet declaration
   reads `_lattice_survives(op, 3)` while the reader judges a row at its own turns (F4's pins: 14 rows per precision
   below 3); an `:exact` sbend (L 3, angle 0.3, k1 1, nst 48, order 4, Float64) surviving 2 turns reads x 79.6 against
   64 at its 2 turns, undeclared and red (`RV2/probes/rv2_survival_gate.jl`). Gate the declaration on survival over the
   turns the reader judges (the reader knows them; the gate takes them, or the reader asks the declaration at the row's
   turns), keeping the note's "a declared bound never reads over a dying beam", and read survival through one route
   (the turns through F4's `_ROUNDING_SURVIVAL` hook and the gate through `_lattice_survives` today). That sbend is the
   red-first witness. Section 6.3's wording is the coordinator's to amend: give the sentence in your report.
4. **The pitched frame (F2's finding 3 with RV2-12, and the range beyond 10 mrad).** (a) A 0.25 m sextupole pitched 10
   mrad reads CPU against CUDA 757 to 1790 ulps (1.5 to 3.5 quanta of ulp(0.01) at px's scale), green or red by whether
   envT sampled a quantum (Float64 N 400: envT 0, G red; N 2000 and Float32 green): decide between a measured
   CPU-against-CUDA bound declared for the pitched frame (as the quarter turn declares one), by the census's rule over
   pitches to 10 mrad on long and strong magnets, and an envT that sees the quantum (members moved by the
   intermediate's scale); the owner's answer allows the declaration in this session; a change to G's estimator is a
   change of acceptance semantics: find every test probing G first. At the least, name an envT of 0 beside a
   many-ulp CPU-against-CUDA difference in the reader's output. (b) Beyond 10 mrad (asin(0.01) (1 + 1e-4)) a 1 m
   sextupole reads px 1164 / 1126, a 0.4 m quadrupole py 761 / 578 ulps (Float64 / Float32), undeclared, kept out of the
   set as witnesses in `_rounding_declaration_beyond_rows`: measure how the B grows with the pitch (to 50 mrad at least)
   and decide: the guard widened with a bound by the rule, or the 10 mrad limit documented (the kernel's docstring, the
   declaration's `why`) with the beyond rows kept as they are.
5. **The quarter turn per step with a gradient (F2's finding 1).** `SBendSpec(L = 1.0, h = 6.282, b0 = 6.282, k1 = 0.1,
   nst = 2)` (1.5705 rad per body step) reads 1.87e5 / 2.69e5 ulps (Float64, 400 / 2000) and 2.29e5 / 3.58e5 (Float32)
   against 65536 / 32768; RV2 read a band about +-1.2e-3 rad wide around pi/2 per step where the kernel leaves its
   cancellation-free form (1844 at 1.570, 9.2e4 to 1.7e5 from 1.5704 to 1.572, 6.5e4 at 1.58), not a pole; the plain
   bend 2.8e3 to 4.8e3 there. Measure the band densely (step angle, k1 from 0.01 to the set's strongest, L, nst, both
   precisions, both arms) and decide: a cause of its own for a stepped body with a gradient in the band (its guard the
   measured band, its bound by the rule), or a documented limit with a beyond row kept out of the set. Re-read the
   quarter turn's existing bounds and F2's tripwire margin (small observation (4): 65536 at exactly twice the rule).
6. **Context, no change unless a measurement asks:** small observation (10) (the Float32 many-steps edge 20 with little
   margin); report anything your scans read there.

For every declaration you add or change: its `why` names the measurement (instances, N, turns, worst reading), the
bound is the census's rule, its witness rows are in the set and in `ROUNDING_DECLARATION_WITNESSES`, F2's bounds
tripwire stays green (with CUDA and with `CUDA_VISIBLE_DEVICES=`), and the coverage and turn-pin tripwires stay green.
A row whose B is documented as a limit is kept out of the set and asserted undeclared, as the 10 mrad rows are.

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree, once with CUDA active and once with
`CUDA_VISIBLE_DEVICES=` (you change checks that read CUDA quantities), `only=elements_tracking`, `only=core`; the
backend script's misaligned instances. Commit subject e.g. `fix(contracts): the translation's declared bound scaled by
envx, ...` (one commit per item is welcome). Your FINAL MESSAGE is your report. Stop and report after about five hours
in any case.
