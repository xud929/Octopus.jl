# Unit F3 brief: the widening through T, the backend script's NOT JUDGED reasons, the design formation's MPFR caches (2026-12-12)

You are unit **F3** (effort high). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-F3`; CPU on
NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU is shared (your CUDA run is the backend script, near your
end: correctness, not timing).

Your input: `docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md`, leads RV-6, RV-16 and RV-10 (read
them whole, with `RV/probes/rv_widen.jl`, `RV/out/rv_widen.out`, `RV/out/rv_warn.out`); the `docs/todo.md` row "The
simplification batch's first review pass: its Minor and Note leads". The note's section 3 ("The widening through T",
"The leaf check stays strict") is the specification: every stored parameter of a reference's spec is rounded through T
before it widens, rule parameters, sources and table entries included, and a type left out is red by name.

## The work, in this order (commit each item separately)

1. **RV-6 (Minor): the widening misses `SpectralNoise` tables and knob expressions.** `_widen_through`
   (`src/contracts/Contracts.jl`) falls back to `x -> x` for every type without a method; `SpectralNoise` has none
   (`src/elements/turn_modulated.jl`: `_spectral_synthesis` forms the table in Float64 and converts, so a BigFloat compile
   widens the Float64 table, not the Float32 one), and a knob expression (`KnobConst(value::Float64)`, `src/knobs/Knobs.jl`)
   resolves in Float64 at compile (RV: 64 of 64 table entries not Float32 values, up to 5.31e-8 relative; the knob
   quadrupole's compiled reference 3.97e-8 relative from its literal twin). Give `SpectralNoise` a widening (its sigma and
   band rounded through T, the BigFloat compile synthesising the table in T and widening it, or the table synthesised in
   T and carried), round knob expressions at resolution where the spec is a reference's (or give `KnobConst` a method),
   and replace the blind spot with a tripwire on the SPEC: every float of the widened spec, at any depth, a value of T
   (RV's walk in `rv_widen.out` is one), over every spec instance of the set and over the cases RV built (a crab cavity
   with `SpectralNoise` on phase and strength, an RF cavity with `SpectralNoise` on strength, a quadrupole with k1 the
   knob expression `0.3 * 4`). Also check the fallback's other users: list every type that reaches `x -> x` on the set
   and on those cases, and give each either a method or a stated reason (a type with no float field). Red first: the
   tripwire red on the base for each case. The widening testsets of both rounding files ("The 256-bit reference rounds
   every stored parameter through T before it widens") are yours.
2. **RV-16 (Note): the backend script names only the reasons the set can give.**
   `validation/tracking_backend_consistency.jl`'s per-instance arm collects every NOT JUDGED and passes; its line arm
   (`_line_arm_g`) errors unless the reason is a declared member. Make the per-instance arm accept only the reasons the
   instance set can give (a declared member; whatever else the contract's G names for a set instance, listed from
   `_rounding_g`'s reasons), and error on the rest, naming it. Red first with a synthetic NOT JUDGED of another reason.
   Run the script whole (CUDA active) at the end: its result line and minutes.
3. **RV-10 (Note): compile-time 256-bit design formation and MPFR's caches.** `_formed_design_wide`
   (`src/elements/lattice_magnets.jl`, `setprecision(BigFloat, _DESIGN_PRECISION)`) runs on whatever task compiles, and
   U6's eight-task test (`test/suite/elements_tracking.jl`, `_dk_survival_verdict` on eight tasks) forms designs
   concurrently, with no warming of MPFR's constant caches at that precision (the lesson "Threaded BigFloat code can
   deadlock in MPFR's constant cache"). Warm the caches once (in `__init__`, `src/Octopus.jl`, at the largest precision any
   compile-time formation uses, or by forming designs under the existing warming helper); measure the cost of what you
   add to package load (it must be small: state it in ms) and show the formation's results bitwise unchanged. A
   deadlock reproduction is not required (RV could not make one); a test that the warming happened (the cache's
   precision at least the design precision after load) is.

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree (read the accounting), `only=turn_modulation`,
`only=contracts_metadata`, `only=core`, `only=elements_tracking` (the eight-task test), the backend script (CUDA).
Lessons (`docs/experiences.md`): "A 256-bit reference built from the wider literal is the exact answer to another
problem", "A code constant a kernel converts per precision is a parameter of the T instance", "Threaded BigFloat code can
deadlock in MPFR's constant cache".

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F3/`. Commit subjects e.g.
`fix(contracts): the widening through t reaches spectral noise tables and knob expressions, checked on the spec`.
