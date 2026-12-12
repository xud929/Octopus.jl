# Unit F2 brief: the declared classes' bounds, guards and witnesses (2026-12-12)

You are unit **F2** (effort high). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-F2`; CPU on
NUMA node 0 (`numactl --cpunodebind=0 --membind=0`); the GPU is shared (your CUDA runs are the declared instances' CUDA
arms, correctness only).

Your input: `docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md`, leads RV-3, RV-4, RV-8, RV-11
(its first two parts), RV-13 (read them whole, with `RV/probes/rv_reread.jl`, `rv_bounds.py`, `rv_set_audit.jl` and
their outputs); the `docs/todo.md` rows "Two declared bounds are wider than the census's rule on the integrated tree"
(with the owner's answer 2 of today on it), "The simplification batch's first review pass: its Minor and Note leads",
"Small observations of the simplification batch's second session" items (3) to (7), and every row a declaration names
(`grep -rn 'DeclaredClass(' src`: each carries its row). The note's sections 4.1 and 4.2 are the specification (a guard
reads the kernel's own quantity; a bound is the census's worst at every turn up to the row's, x 4, to a power of 2,
"on THIS tree"; every declared class keeps a row inside its guard and one outside; its witness beyond C_A(P)
max(envX, 1)).

## The work, in this order

1. **Re-read every declaration's bounds on the base tree** (`df4f7f0`; RV's `rv_reread.jl` at N = 2000, both arms, both
   precisions, every turn up to the row's; and at N = 400, the suite's) and keep the table as your first output. Then
   **RV-3 (Major), the owner's answer 2:** re-derive both wide bounds by the rule: the near-round strong beam's Float64
   exact bound 8192 -> 1024 (worst 145.6 ulps on RV's tree) and the skew drift-kick body's Float32 exact bound 2048 ->
   1024 (worst 231); **a B reading 1.03 to 1.75 of the bound stays declared** (the owner's answer: the near-round witness
   "round at IP, alpha" reads 1.03 of C_A max(envX, 1); keep its declaration and say so in its `why`). Any other bound
   your re-read finds off the rule: re-derive it too and list it. The declarations' `why` and comments state the numbers
   of THIS tree (U3's and U5's moves included).
2. **RV-4 (Minor): guards no broader than their B.** Seven guards hold inside instances that read A (factors 97 to 11,400
   between the bound and the reading, RV-4's table). For each guard, measure the B's onset on the kernel's own quantity
   (a scan of the guard's quantity across the edge, both precisions, at N = 400 and 2000) and move the edge to it; where
   the onset cannot be separated from A (a B that comes and goes with the parameters), keep the edge and state the factor
   in the declaration's `why`. Include the row's small observations: (3) a roll alone on a bend in three declarations at
   once, and a Float32 `x_offset 1e-4 only` picking up a pitch from rounding; (4) the quarter-turn edge inside in Float64
   and outside in Float32 (`Float32(1.56) < 1.56`: compare in the guard's own precision deliberately); (5) the solenoid's
   onset at 3.0 rad per body step never scanned (scan it); (6) the patch's guard. The reader's stale-declaration red
   witness ("(5)" in `rounding_float64.jl`'s red-witness testset uses `sbend at the quarter-turn edge`, which reads A
   inside the guard) moves to an instance made for it if the guard moves (coordinate with F1, who owns that testset: make
   the minimal change and say so).
3. **RV-13 (Note): merge per coordinate.** `_merge_declared` (`src/track/Track.jl`) bounds a coordinate by a cause that
   does not act on it and names a Float32-only regime on a Float64 instance; merge per coordinate (each coordinate the
   larger of the bounds of the causes that name it) and name only the causes that apply in the instance's precision.
4. **RV-8 (Minor): rows that reach a kernel.** After U5 the ten marker rows per precision (`marker x_offset` ...
   `marker at x_offset 1 cm`, in `_rounding_instances` near the kept edges) compile to the bare marker and reach no
   misalignment branch: replace each by a row that reaches the branch it was meant to (U5's suggested patch moved nine
   onto the misaligned zero-zeta crab dispersion:
   `result/simplification_batch_s2_2026_12_11/U5/suggested_regime_rows_for_U1.patch` if it exists, else
   `docs/history/simplification_batch_s2_2026_12_11_evidence/U5/`), and add a magnet pitched just beyond 10 mrad as the
   pitched-frame declaration's upper outside row (it is undeclared today: if it reads B, it is a finding for the
   declaration's row, not a reason to widen silently). Keep the coverage tripwire ("Every concrete track op ... appears in
   the compiled line of an instance") green.
5. **RV-11, first two parts: no hand-copied lists.** `ROUNDING_DECLARATION_WITNESSES` (`test/suite/common.jl`) lists each
   entry's precisions by hand: derive them from the inside row's declaration in each T (`_declared_in`); the testset
   "(6)" of `rounding_float64.jl` asserts seven todo-row titles open by hand, one of them ("The rounding policy's
   simplification batch") named by no declaration since U3: derive the list from the declarations (their rows are
   already checked in `rounding_suite_declarations`) or remove the hand list where it duplicates that check.
6. **Small observation (7):** `_todo_open_rows` reads `docs/todo.md` from the package directory at run time, so an
   installation without its docs cannot run the declarations' tripwire: make that case loud and named (a skip printed
   with its reason, counted), never a silent pass and never an unexplained error.

## Coordination

Unit F4 pins every row's turns and fixes the drawing rows' stream ids in the same file (`_rounding_add!`, `fresh_id`):
leave those functions to it; your row edits are the marker rows and the new pitched magnet. Unit F6 may change the
Float32 strong-beam w(z): its near-round Float32 numbers are its own to re-read; your near-round bound is the Float64 one.
Unit F1 changes the reader's judging (the scale over survivors, RV-5): a scale change moves every reading slightly;
the coordinator re-reads the bounds on the integrated tree.

## Checks

Red first (the bounds tripwire reading the new bounds against the base's numbers; the guard edges; the merge).
`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree (read the accounting), `only=core`,
`only=elements_tracking` if a guard it reads moved. Lessons (`docs/experiences.md`): "A unit that removes one of two
merged causes re-reads the declaration that remains", "A B lives in a parameter range, not in a branch", "A metric's
scale is a decision: re-read every witness under a new one".

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F2/`. Commit subjects e.g.
`fix(elements): the near-round and skew-content declarations' bounds re-derived by the census's rule on this tree`.
