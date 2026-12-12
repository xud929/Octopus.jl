# Unit U5 brief: the Forest-Ruth coefficients consistent in T, and the misaligned identity short-circuited (2026-12-11)

You are unit **U5** (effort high). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-U5`; CPU
on NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU is shared (unit U3 times on it: your GPU runs are the
device-IR check and the backend script, near your end). Two independent parts; commit each separately.

## Part A: the Forest-Ruth coefficients (the owner's answer 1, today)

`docs/todo.md`, row "The Float32 order-4 integrator's Forest-Ruth coefficients are rounded in the kernel, not in the
256-bit reference" (read it whole). The order-4 kernels form their steps as `T(_FR_D1) * hstep`, `T(_FR_D2) * hstep`,
`T(_FR_K1) * hstep`, `T(_FR_K2) * hstep` from the Float64 constants (`src/elements/lattice_magnets.jl:28-32`). In
Float32 the rounded set is not consistent: 2 d1 + 2 d2 and 2 k1 + k2 differ from 1 by the coefficients' rounding, a
first-order error per step (a drift total off by about eps(Float32)), so the Float32 order-4 lines' distance from the
256-bit result grows per pass (unit U0: the need k on case L 9.05 / 14.5 / 25.7 / 31 at 1 / 3 / 10 / 20 turns, 5.4 at 20
when the reference's constants are rounded alike; `docs/history/simplification_batch_s1_2026_12_11_evidence/U0/out/c3_fr_coeff.out`,
probe `U0/probes/u0_fr_coeff.jl`). The owner chose the kernel fix: **the kernel forms a set consistent in T**, e.g.
d1 = T(_FR_D1), d2 = T(1/2) - d1, k1 = T(_FR_K1), k2 = T(1) - 2 k1 (prove each subtraction exact in Float32, Float64
and BigFloat, Sterbenz or by the operands' exponents, and assert it in a test), formed in ONE helper every site calls
(`AGENTS.md`: derive from one source). Sites: `grep -rn '_FR_[DK]' src` (lattice_magnets.jl :1973-1974, :2065-2066,
:2156, :2491-2492, :2719, :3359; `src/elements/ptc_finite_length.jl:639-640`; the design formed at compile,
`_bend_body_design`, and its memo: a design formed with the unrounded constants must not be paired with a kernel using
the consistent set; Contracts.jl :2310-2313 build regime rows from the constants). Then:
- **Float64**: check whether `_FR_D2 == 0.5 - _FR_D1` and `_FR_K2 == 1 - 2 _FR_K1` hold in Float64 bitwise. If yes,
  every Float64 result is bitwise unchanged: show it (the fingerprint's Float64 arrays, the order-4 pins). If not, say
  what moves and by how much.
- **Float32**: every order-4 result moves by about its coefficients' rounding. Re-record the fingerprint's moved
  arrays only (`validation/lattice_magnet_fingerprint.jl`; its header says how; the CPU arrays bitwise between trees
  is the determinism claim, so show which arrays moved and that the rest are bitwise), re-read every Float32 order-4 pin
  (the 256-bit pins `elements_tracking.jl` near :6331, :6519, :7425 and any other; `grep -n 'integrator_order *= *4'`
  in `test/suite/`) with the number each moved by.
- **Measure** the need k on case L at 1 / 3 / 10 / 20 turns in Float32 after the fix with U0's probe (it should fall
  toward the 5.4 the rounded-alike reference gave; the reference still widens the Float64 d1, so the 4th-order condition
  is off by eps(Float32): say what remains).
- **Red first**: a test that the coefficient set sums to 1 exactly in Float32 (fails on the base), and the measured k
  before / after.
- The order-4 bodies are CUDA-reachable: device IR of the lattice-magnet kernels (Float64, Float32) and
  `validation/tracking_backend_consistency.jl` (CUDA; the matrix's "element kernels" row also names the symplecticity
  case: run the suite's symplecticity testset).

## Part B: a misalignment on an element with no field and no length (the owner's answer 4, today)

`docs/todo.md`, row "Small observations of the simplification batch's first session", item (3): the untouched check
(the note's section 1, item 4) reds only misaligned markers: `marker at x_offset 1 cm` moves x on 1987 of 2000 particles
by up to 64 ulps, the marker kind's class point `marker x_offset` on 756 to 772 by at most 1 ulp, pitched markers move z
on one particle: the round trip `x + dx - dx` through `MisalignedElement`'s two frame changes
(`src/elements/misalignment.jl`, `_misalignment_wrap` :475). The owner chose: **short-circuit, at compile, a
misalignment on an element with no field and no length, the identity it is** (exact). Your work:
- Derive the predicate from one source, never a hand list of kinds: what makes the inner op the exact identity (no
  length: L == 0 and no curvature; no field: the compiled inner op tracks every coordinate unchanged). Decide where it
  lives (a trait on the compiled runtime op, or on the spec) and say why.
- Establish that the short-circuit is exact in EVERYTHING observable, not only the tracked coordinates: an aperture or
  loss check applied inside the misaligned frame (a misaligned marker or monitor carrying an aperture is NOT the
  identity: find how apertures compose with `_misalignment_wrap` in `compile_runtime`), observers or monitors that record
  coordinates in the element's own frame (a misaligned BPM reads x - dx: if Octopus records anything inside the
  element's frame, that element is not the identity), `track_luminous` (misalignment.jl :425), the survey / floor plan,
  Twiss and linear maps (`one_turn_matrix`), a misaligned beam line (a girder is never short-circuited), dual and
  BigFloat element types, the knob system (a knob on the misalignment parameter: the compiled op must not lose the
  dependency where a recompile would bring it back). Each case: a test or a stated reason.
- Loud, not silent (`AGENTS.md`): the misalignment parameters stay on the spec and in every record; the docstring of
  `_misalignment_wrap` (and the element docs if they describe misaligned markers) says the identity is short-circuited
  and why. No warning is needed if the result is exact; say so.
- **Red first**: a misaligned marker (offset 1 cm; pitch 1e-3) returns every coordinate bitwise equal to its input on
  the CPU (and on CUDA) after; on the base it moves x (show the count). Find every test probing misaligned markers
  (`grep -rn 'Marker\|marker' test/suite | grep -i 'offset\|pitch\|misalign'`, the MAD-X translation tests with
  misaligned markers, the fingerprint, `validation/`) and re-read each: list what moved.
- The regime table in `src/contracts/Contracts.jl` holds marker rows (`marker at x_offset 1 cm`, the pitched markers):
  leave the table alone (unit U1 rewrites it this session) but report what each marker row reads after your change (the
  old class testset must stay green: run it).

## Checks

`only=elements_tracking.jl`, `only=cuda.jl`, `only=madx_ptc.jl`, `only=madx_translator.jl`, `only=madx_geometry.jl`,
`only=lattice_machine.jl`, `only=analysis_twiss.jl`, `only=core.jl` on your final tree; the fingerprint harness; the
backend script (CUDA); device IR. Lessons (`docs/experiences.md`): "A code constant a kernel converts per precision is
a parameter of the T instance", "A design formed at compile is the exact design, not the kernel's rounded one", "A memo
keys a function, not its methods, and a dual is not a key", "A kernel identity derived for a forward step is probed at a
backward one", "A new route to an old state inherits the old route's missing guards".

Evidence dir: `docs/history/simplification_batch_s2_2026_12_11_evidence/U5/`. Commit subjects e.g.
`fix(elements): the forest-ruth coefficients form a set consistent in the working precision` and
`fix(elements): a misalignment of an element with no field and no length compiles to the identity`.
