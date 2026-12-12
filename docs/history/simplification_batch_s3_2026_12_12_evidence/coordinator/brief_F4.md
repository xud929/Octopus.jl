# Unit F4 brief: the instance set's turns and stream ids pinned, the kick fingerprint across U3 (2026-12-12)

You are unit **F4** (effort high). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-F4`; CPU on
NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU is shared (correctness runs only).

Your input: `docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md`, leads RV-14 and RV-15 (read them
whole, with `RV/probes/rv_set_audit.jl`, `RV/probes/rv_u1b.jl` and their outputs); the `docs/todo.md` rows "The
simplification batch's first review pass: its Minor and Note leads" and "Small observations of the simplification
batch's second session" item (8). The note's section 2 (the instance table: "The turns of an instance are the table's (3
unless stated)", the survival tripwire) and section 6.2 are the specification.

## The work, in this order (commit each item separately)

1. **RV-14 (Minor): every row's turns pinned.** `_rounding_survival_turns` derives each row's turns at build time (the
   largest count up to 3 at which every lattice magnet survives) and `_rounding_add!` stores it, pinned nowhere: 14 rows
   per precision run below 3 turns, and a defect that shortens a magnet's survival by one pass lowers its row's turns and
   stays green. Pin each row's turns (a stated value per row, written where the row is defined or in one table keyed by
   label, the derived value asserted equal to it at build time, red by name when it moves), so the survival check selects
   nothing silently. Prefer a form that does not touch every row's call (unit F2 edits some rows in the same function;
   a table keyed by label beside `_rounding_instances` merges cleanly). Red first: a synthetic shortening of one magnet's
   survival is red by name on your tree and green on the base.
2. **RV-15 (Minor): the drawing rows are one instance in every build.** Six rows per precision (`rf modulated`, `crab
   modulated`, `radiation exciting`, `radiation exciting in maps`, `radiation damping in maps`, `radiation neither`) take
   their stream id from the process counter (`fresh_id()` in `_rounding_instances`; the radiation rows' `LumpedRadSpec`
   assigned at construction), so two builds in one process differ and five built alone through `labels=` differ from the
   whole set (U1b's label filter claims "each row exactly as the whole set builds it"). Give each drawing row a fixed
   stream id (a constant per label, claimed or unheld by construction: read how `_unheld_rng_id` and the stream-id
   registry work, and the lock's RNG refusal of plan step 9, before choosing), and add a test comparing two whole builds'
   compiled keys in one process and each row built alone against the whole set (all 274 rows per precision). Red first.
3. **The kick fingerprint across U3 (small observation (8)).** `validation/strong_beam_kick_fingerprint.jl` is a
   two-tree refactor guard (its header says how: `OCT_ROOT` selects the tree). Run it on `41d30e9` (the last tree before
   unit U3's w(z), `2e63c0a`) and on your base `df4f7f0` (the coordinator exported the old tree's `src/`, `ext/`,
   `Project.toml`, `Manifest.toml` and the script to `/tmp/claude-octopus-sb3/F4/tree_41d30e9/`: use it as `OCT_ROOT`
   and `--project`; the coordinator removes it), diff the `BR` lines, and account for every moved line: which
   configurations move (U3's w(z) should move the lines whose kick evaluates w(z) and nothing else; U5's misaligned
   identity and Forest-Ruth set touch no strong-beam kick), by how much (state the largest relative change per
   configuration with a short probe if the digest alone does not say), and whether any move is outside what U3 changed.
   An unexplained move is a finding with a reproduction. Keep both logs' `BR` lines in your evidence.

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree (read the accounting), `only=core`,
`only=turn_modulation` if a stream-id change reaches it. Lessons (`docs/experiences.md`): "A file that stops at its first
failing unit hides every unit after it", and plan step 9's RNG refusal (search `experiences.md` for "stream id").

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F4/`. Commit subjects e.g.
`test(contracts): every rounding row's turns pinned, a shortened survival red by name`.
