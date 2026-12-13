# Unit F brief: a pitched frame's faces' longitudinal offset formed from small quantities (2026-12-13)

You are unit **F** (effort high). Read `briefs/common.md` beside this file first. Your BASE is **`465e4705`**; your
wrapper is `.../bin/jl-F`; CPU on NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU (node 0) is shared, unit
H has the timing priority. Evidence dir: `docs/history/faces_offset_horner_2026_12_13_evidence/F/`.

## The item

The owner's answer 1 of this session (`docs/HANDOFF.md` section 8): the first of the fourth session's proposed kernel
rewrites, item (4) of the `docs/todo.md` row "Kernel rewrites proposed by the simplification batch's fourth session",
from unit P's report (`docs/history/simplification_batch_s4_2026_12_13_evidence/P/report.md`, "Proposal" and "Findings
not fixed"; its probes `P/probes/p_zoffset.jl`, `p_read.jl`; outputs `P/out/zoffset_*`).

A straight magnet pitched by p about its centre has faces displaced along s by L/2 - (L/2) cos p. `_misalign_frames`
(`src/elements/misalignment.jl:168`) does not write that expression: it falls out of the generic frame composition at
compile time (`Ob = C + Ac d`, `Ab = Ac W`, `o_in = Ob + Ab Xen`, `o_ex = Ob + Ab Xex`, `o_out = Q_ex' (Xd - o_ex)`), so
the faces' z offsets are differences of numbers near L/2 and carry an ulp of L/2 whatever the pitch. Measured (unit P):
z up to 1191 ulps of its scale from exact on a 3 m magnet, 2317 on 10 m (Float64); in Float32 cos p rounds to 1 below
about 3e-4, the offset is 0 and its error L p^2 / 4 itself, so a straight magnet beyond about 20 m pitched just under
3.05e-5 reads B undeclared (P's finding 1). Today this is the declared cause "a pitched frame's face offset" in
`_declared_class(::MisalignedElement)` (`src/elements/misalignment.jl`, about line 364): z, Float64 8192 at any pitch,
Float32 4096 from a pitch sine of 2^-15.

## The work

1. **Form the frames' offsets relative to the design faces from small quantities**, so that the faces' s-offset of a
   pitched straight magnet is formed as (L/2) 2 sin^2(p/2) (or the equivalent for a pitch in x and y, and with roll)
   with no difference of numbers near L/2. One natural form: `o = (design face) + Ac (d + (W - I) X)`, with `W - I`
   built from sines and versines (`2 sin^2(theta/2)`) of the misalignment angles rather than as `W` minus the identity;
   you choose, the criterion being z's offset correct to a few ulps against a 256-bit evaluation of the same geometry.
   Cover both conventions (`:bmad`, `sref = L/2`; `:madx`, `sref = 0`, whose exit face carries L - L cos p) and the
   `ref_tilt` route. Check whether a curved element (`h != 0`) and a misaligned beam line (`_misalign_frames_from`, the
   floor plan's frames, `src/elements/floor_plan.jl`) take the same cancellation, and apply the same form where it
   extends without redesigning the curved survey: the curved element's frame change as small rotations is a separate
   proposal (item (5), after step (10)), not yours: report what the curved route reads after your change.
2. **Red first:** a test that fails on the base and passes after: the compiled frame's face offsets (`oin`, `oout` z
   components of `MisalignedElement`) of pitched straight magnets (both conventions, both precisions, pitches 1e-8 to
   10 mrad, lengths to 10 m) against a 256-bit evaluation, within a few ulps of L p^2; and the Float32 offset nonzero
   (L p^2 / 4 to a few ulps) at a pitch where the base gives 0. Plus a tracking-level check of z on a pitched straight
   magnet if the frame test alone would not catch a regression in `_frame_change`'s use of it.
3. **Re-read every declaration the change reaches** (the census's rule, both precisions, both arms, N 2000, every turn
   to 3, the dense pitch scan of unit P: pitches 1e-8 to 10 mrad dense around 2^-15 to 2^-14, in x, in y and in both,
   quadrupoles, sextupoles, octupoles, multipoles and bends of 0.2 to 10 m): remove the face-offset cause if z now reads
   within X everywhere it was declared (state the worst ratio), or narrow it to where a B remains (stating what and why).
   The Float32 length limit in the cause's text goes with it if the scan to 10 m and beyond (try 20 and 30 m) reads
   within X. Re-read the merged bounds the cause shared a coordinate with (the misaligned curved element's z, the
   momenta's cause, the translation's) and list each with its old and new bound. The declared-bounds tripwire, the
   witness table (`ROUNDING_DECLARATION_WITNESSES`), the beyond rows and "every cause bounds something" stay green;
   `_todo_open_rows` reads `docs/todo.md`: if a cause you remove is the last to name a row, say so in your report (the
   coordinator edits the ledger), do not edit `docs/todo.md`.
4. **Blast radius:** moving z on every pitched magnet moves anything pinned on one: find them first (`grep -rn
   'pitch' test/ validation/` and the digests of misaligned lattices) and list each with its old and new value.

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree with CUDA active, and both again with
`CUDA_VISIBLE_DEVICES=`, each from a detached worktree of your commit under `/tmp`; the suite file holding the
misalignment testsets whole; `only=core`; `validation/tracking_backend_consistency.jl` (the routing row "element
kernels, compile_runtime, coordinate conversions", with the symplecticity case). Commit subject e.g.
`fix(elements): a pitched frame's faces' offset formed from small quantities, ...`. Your FINAL MESSAGE is your report
(the coordinator saves it). Stop and report after about four hours in any case.
