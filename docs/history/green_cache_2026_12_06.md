# Plan step 5: `green_cache` as a switch keyed by the interaction grid, and the `:node` route's cross-turn cache (2026-12-06)

**Status (2026-12-06): done; the full gate is recorded in section 4.** Plan step 5 of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md), decision 19), carried out under the handoff the owner
approved on 2026-12-06 in one interview (`../HANDOFF.md`, section 8; committed as `e8fdd39`). The
owner's placement added two items of the row "Plan step 4's leftovers": (c) the wavefront Green-FFT
constant switch, measured and removed, and (d)'s PIC `green_code` hand encoding. The setup the owner
chose: the coordinator lands the switch, the renamed knobs and the refusals first (the refusal
mechanism decided before any fan-out), then two worktree units, then an xhigh neighbour review.

Commits on `main` over `a637957`: the approval `e8fdd39`; stage A `552e3a0`; unit N1 `4072cbb`;
unit N2 `d97376d`; the review's fixes `65386d0` (R1) and `f5598d0` (R2); this record, the
ledger and the next handoff in the markdown-only commit after the gate (section 4).

The unit reports, red and green logs, probes and timing harnesses are kept untracked under
`result/plan5_2026_12_06/` (the owner's usefulness rule of 2026-09-15); every number below is
quoted with its source there.

## 1. What landed

**Stage A, the switch and its refusals** (`552e3a0`, the coordinator).
- `PICPoissonSolver(; green_cache = true)` (default) or `false`, checked by name rather than typed
  (the lesson "A typed keyword is not a named refusal"); `green_cache_min_ratio` and
  `green_cache_growth` replace `slice_pair_green_min_ratio` and `slice_pair_green_growth`. The cache
  keeps one entry per mesh the `interaction_grid` defines: `(i, j, dir)` under `:slice_pair`,
  `(i, 0, dir)` under `:source_slice` (it already did; the word `:slice_pair` named a granularity
  only the default grid matched), `(i, b, dir)` under `:node` (units N1 and N2).
- **The refusal mechanism, decided before the fan-out** (the lesson "A shared rule decided before a
  fan-out still needs its mechanism decided"): one table of removed option spellings,
  `_REMOVED_OPTION_SPELLINGS` (src/knowledge/Knowledge.jl), the sibling of `_REMOVED_STORED_KEYS`,
  keyed by owner type, with two kinds of row: a removed KEY (refused whatever its value, `nothing`
  included, the owner's answer to plan step 4's question 6) and a removed VALUE of a kept key
  (`green_cache = :slice_pair` and `:none`). The rows (`_GREEN_CACHE_REMOVED_SPELLINGS`) are
  registered for four owners: `PICPoissonSolver`, `GaussianPICPoissonSolver` (refused under its own
  name before it forwards its PIC keywords), and the two PIC consistency contracts. Every route reads
  the table: the keyword constructors; the contracts' new keyword door `_contract_from_keywords`
  (they were `Base.@kwdef` structs, whose generated door cannot refuse by name; a `Bool` field given
  `1` is refused instead of converted to `true`); and the snapshot reader's schema-typed objects
  (`_toml_schema_kwargs`), before its unknown-key refusal, with the re-export remedy, so a machine
  file or a run artifact's embedded snapshot written before the removal is refused at its path by
  name. Unknown keywords of the PIC solver and the contracts are refused by name with the keyword
  list (they were a `MethodError`). The three harness copies (`test/examples/strong_strong_tracking.jl`,
  `validation/eic_emittance_benchmark.jl`, `profiling/cuda_device_profile.jl`) read
  `OCTOPUS_PIC_GREEN_CACHE` as `true`/`false` and refuse the old words and the old
  `OCTOPUS_*_SLICE_PAIR_GREEN_*` variables by name.
- **Growth 0 is exact reuse** (decision 19: "growth 0 is documented as exact reuse"). Until this
  batch a growth-0 entry was reused for any later request it covered, so across turns a narrowing
  slice took a hit on the previous turn's wider mesh: not the uncached result. The audit's "exactly
  0 at growth 0" (comprehensive audit 2026-08-04, section 15.6) was measured on one collide, where
  no key is looked up twice. Now `_pic_green_entry_usable` reuses a growth-0 entry only for its own
  mesh pair and `_pic_green_cache_grids` builds it on the request itself, so the cache is pure
  memoization there; `green_cache_min_ratio` is reported inactive at growth 0. One reuse rule and
  one entry-mesh builder serve CPU and CUDA; the CUDA file's copies of the size, coverage and
  expansion helpers were removed (the arithmetic is the same operation by operation: `/2` and
  `*0.5` round alike).
- Tests: "green_cache_growth = 0 is exact reuse: the uncached result bit for bit across turns
  (owner decision 19)" (six turns with a mismatched rotation between collides, so every slice's
  extent breathes; red under the old cover rule, 3 failures with 47 reuses of a non-identical mesh in
  the quantized arm; green 13/13, 17/17 with `:node`), and "Removed option spellings: every row of
  the one table refused by name on every route of its owner (owner decision 19)" (coverage DERIVED
  from the solver and contract type trees; 84/84).
- Checkpoint on `552e3a0`: `only=strong_strong,lattice_machine,contracts_metadata,cuda,elements_tracking`
  with CUDA active, green (core 338, lattice_machine 2,863, elements_tracking 5,371, strong_strong
  33,139, cuda 591, contracts_metadata 1,055 passes; 16.1 min; `result/gates/plan5/A_only_ss_lm_cm.log`).

**Unit N1, the CPU and MPI node cache** (`4072cbb`).
- Under `:node` with the cache on, each node mesh and its Green FFT are the persistent entry
  `(source slice, node, direction)` (`_pic_node_mesh`), decided at collide start in
  `_pic_build_node_grids!` from the final boxes (on MPI after their all-min/all-max exchange, so
  every rank decides on the same numbers and holds the same cache) through the one reuse rule, built
  on the one builder; the bookkeeping is the slice-pair route's, lifted into
  `_pic_green_cache_probe!` and `_pic_green_cache_store!`. Bounded by construction:
  `nslices1 * (nslices2 + 1)` keys per direction, fixed after the first turn.
- Measured (CPU, 150,000 particles per beam, 15 slices, grid 128, 8 threads, five interleaved
  base/new process pairs, load 4.5-8.1 of 128 cores): **4.60 -> 1.54 s per collide (3.0x)**, the
  `false` route unchanged (4.59 vs 4.64). Node results at the default growth move by 3.2e-3 relative
  in coordinates and 3.0e-4 in luminosity against `green_cache = false` (`:slice_pair`: 3.3e-3 and
  2.8e-4 on the same beams), declared in the docstrings.
- MPI: the divided route at 1, 2, 3 and 4 ranks records the same `(hits, misses, rebuilds) =
  (16, 24, 32)` and keys on every rank as one process, physics within 1e-12. Two MPI node arms that
  pin dropped charge moved to growth 0: the grown mesh covers the escapees the plain mesh dropped,
  and the pins exist to exercise the dropped count's cross-rank sum.

**Unit N2, the CUDA node cache, the wavefront Green switch, the Green code** (`d97376d`).
- Both CUDA node routes (the sequential non-async route and the fully indexed wavefront) take the
  node meshes from the workspace's persistent cache under `(i, b, dir)` at turn start, through the
  slice-pair routes' own lookup (`_cuda_pic_slice_pair_cached_prep!` -> `_pic_green_entry_usable`,
  `_pic_green_cache_grids`): no second copy of the rule. On the exact-reuse fixture (3,000 particles
  per beam, 3 slices, 32x32, the breathing rotation, 4 turns) the CPU and both CUDA routes record the
  same `(hits, misses, rebuilds)`, `(18, 24, 54)` at growth 0.25 and `(0, 24, 72)` at growth 0, and
  agree within 1e-12 against a measured floor of 1.1e-15 (coordinates) and 5.3e-15 (luminosity).
- Measured at 500,000 particles per beam, 15 slices, 128x128, RTX 4500 Ada, the arms interleaved and
  the processes pinned to the GPU's NUMA node (unpinned processes running the same code read per-turn
  times 20 % apart): per turn **-11 to -14 % on the sequential route and -15 to -25 % on the indexed
  wavefront**, 87 % hits (4,615 hits, 480 misses, 185 rebuilds over 11 collides; 480 keys, the bound);
  `green_cache = false` unchanged within the spread.
- **The wavefront Green-FFT switch** (`_cuda_pic_wavefront_green_fft_enabled() = true`, the leftovers
  row's item (c)): per-pair Green FFTs against the fused stacked build, `green_cache = false`, the same
  size, seven interleaved pairs after the same-tree floor: **+11.1 % per turn on the non-indexed
  wavefront and +60.5 % on the indexed one**, equal within the floor (6e-15 coordinates, 1e-15
  luminosity). By owner decision 18's rule the switch went and the fused build stays as the plain
  code; the suite's tripwire "No constant switch hides a live branch in the strong-strong solvers" now
  allows none (red on the base).
- **The PIC Green code from one source** (the leftovers row's item (d), its `green_code` part):
  `_PIC_GREEN_TYPES`, `_pic_green_code`, `_PIC_GREEN_CODE_INTEGRATED` (interface.jl) read by both
  refusals, both CUDA launch sites and both kernels; a tripwire in `cuda.jl`, red on a synthetic
  omission (six failures naming each reverted site).
- Blast radius: the dropped-charge reader's `:node` arm passes `green_cache = false`, the 30-line pin
  of the CUDA workspace key kept by rewording a comment to its old length (two lessons, section 7).

## 2. Integration

The units were started in agent worktrees whose briefs named stage A's commit as their base; the
tooling created both at `a637957` (`origin/main`). N1 applied stage A to its working tree as a diff;
N2 fast-forwarded its own branch (a VCS write its brief excluded, harmless on its branch). Each was
integrated as its diff over `552e3a0` (`git apply`, both clean; N2's CPU-against-CUDA tests had run
on a scratch merge of both units, which differs from the integrated tree only by N1's last
loud-assertion test lines). The lesson is in section 7.

Checkpoints on the way (never gates): `only=strong_strong,lattice_machine,contracts_metadata,cuda,elements_tracking`
on `552e3a0` with CUDA active, green; `only=mpi` on `4072cbb` with the GPU hidden, green (3,870
passes, `result/gates/plan5/N1_only_mpi_cpu.log`); N2's `only=strong_strong,cuda` on its merged
scratch tree, CUDA active, green. A keep-going diagnostic on `d97376d`
(`result/gates/plan5/diag1_keepgoing.log`) found one defect of stage A (section 3, "the harness
headers") and was then stopped as contaminated: the coordinator's extracted runs on the edited tree
recompiled Octopus into the shared depot and deleted the package image eight running workers had
mapped ("The run left every package image this process mapped in place", red in eight files; the
lesson is in section 7). Stopping its coordinator left its workers running (their parent watch
covers only the load); they were killed by PID.

## 3. The neighbour review

Two independent reviewers at xhigh, read-only, given the code and the decision, not the
coordinator's conclusions (`result/plan5_2026_12_06/R1`, `R2`): R1, the option switch and its
refusals (1 defect, pre-existing; 4 gaps; 1 doc; 4 nits); R2, the cache's runtime behaviour (no
defect; 2 gaps, 2 doc, 2 nits). R1 confirmed every row refused by name with its stamp and a working
replacement on every constructor and on the snapshot reader (as Symbol and as String, `nothing`
included), growth 0 bit for bit on the direct collide, the task route at 4 threads and Gaussian-PIC,
the report's inactive rules against the declared dependencies, and no leftover spelling repo-wide.
R2 confirmed the cache bounded by construction (480 entries and flat device memory over 40 GPU
turns on both node routes), MPI decisions on the exchanged boxes with no new one-rank throw, growth
0 bit for bit with hits (`:node` 55), a pool of 4 workspaces equal to a pool of 1 bit for bit, CPU and
CUDA building the same entry mesh from the same unpadded boxes, coverage, representability and
dropped-charge counting consistent with the grown meshes, the moved pins keeping their purpose, the
switch removal neutral, and the runtime-cache keys right after the rename.

Fixed (`65386d0`, `f5598d0`), each new assertion red on `d97376d` and green after (logs
`result/plan5_2026_12_06/R1fix_*.log`, `R2fix_tests_1.log`):
- **R1-2**: the MPI PIC contract's child command line, a route the contract is built from, read the
  removed word `green_cache=slice_pair` as Julia's unnamed "invalid Bool representation", ignored
  unknown words (`slice_pair_green_growth=0.0`) and read `green_cache=1` as `true`; it now refuses a
  removed word through the one table, an unknown word by name, and any Bool word but `true`/`false`.
- **R1-6**: Gaussian-PIC answered an unknown keyword as `PICPoissonSolver`, listing the PIC keywords
  only; it answers under its own name with its own keywords.
- **R1-10**: a hand-written `{ symbol = "none" }` in a machine file escaped the by-name refusal.
- **R1-3 (defect, pre-existing)**: the Gaussian-PIC branches of `validation/eic_emittance_benchmark.jl`
  and `profiling/cuda_device_profile.jl` read and printed the two cache knobs and never passed them.
  **R1-4**: the `OCTOPUS_CUDA_PIC_GREEN_CACHE_*` aliases the mechanical rename had invented are gone.
- **R1-1, R1-5, R1-8 (gaps)**: the exact-reuse testset's quantized arm runs on every interaction grid
  with hits > 0 (the breathing arms record none on `:slice_pair` and `:node`); a new testset varies
  `green_cache_min_ratio` on every grid (nothing varied it; the effectiveness contract's inactive row,
  which named a contract that never varies it, now names this testset); the coverage derivation walks
  every contract type. **R1-7, R1-9**: the `:slice_pair` remedy says the old word was inert under
  `:node`; stale prose and a dead `isa Bool` check.
- **R2-1 (gap)**: no CPU pin saw the physics of a node-cache hit at positive growth: the review's
  injected hit (the request mesh with the entry's Green FFT) passed every CPU pin; a new testset holds
  every node mesh the prebuild hands the pair loop to the Green FFT of its own mesh (24 of 96 meshes
  mismatched under the injection).
- **R2-6 (latent gap)**: both CUDA Green kernels decoded `:integrated` and computed every other code
  as `:standard`; they decode both device types explicitly and write a NaN table for any other code
  (reported by the non-finite guards), the CPU builder refuses another type before its threads, and a
  tripwire pins the decoded set.
- **R2-2, R2-3, R2-5 (doc), R2-4 (nit)**: the CUDA node decision is the CPU's rule on the same
  quantities (the same numbers on Float64 beams up to device rounding; Float32 beams with a Float64
  `kbb` decide in different precisions, the leftovers row's (e)(2)); the node key count is
  `nslices1*(nslices2+1) + nslices2*(nslices1+1)` in all; growth 0 on CUDA differs from `false` by the
  run-to-run floor and, on the slice-pair wavefront routes, the per-pair against fused Green build's
  last ulp; the CUDA cache report reads "CUDA PIC Green cache".
- **The harness headers (stage A's defect, found by the diagnostic)**: the strong-strong harness and
  the EIC benchmark check that their headers name exactly the variables their bodies read; stage A's
  refusal of the four retired `OCTOPUS_*_SLICE_PAIR_GREEN_*` variables read them unnamed, and both
  scripts died at load (four suite testsets that run them). The headers name them.

## 4. The gate

The full gate in its parallel form, CUDA active, on `f5598d0` (the batch's final code tree; tree
`d09d97f`), `result/gates/plan5/gate_G1.log`: **green**, 28 workers `ok` at most 8 at a time,
720 testset units each run exactly once (exactly-once violations 0), 169,566 passes, 0 failed, 0
errored, 1 broken (lattice_machine.jl's standing mark), wall 21.5 min (21:13:50 to 21:36:44 UTC); the
CUDA arm ran its 24 validation scripts (249 passes, 13.5 min), among them
`validation/strong_strong_pic_cache_backend_consistency.jl`,
`validation/public_configuration_effectiveness.jl` and the two strong-strong benchmarks the
harness-header defect had stopped in the diagnostic. The markdown-only commit carrying this record,
the ledger, the lessons and the next handoff is pushed only after the fast lane passes on its tree
(`result/gates/plan5/fastlane_final.log`), on the owner's word given at the interview; a red fast lane
would leave the push owed.

## 5. Questions for the owner (the next handoff asks them)

Recorded for the next interview (the units and the reviewers raised them; none blocks this batch):
1. `StrongStrongPICBackendConsistencyContract` cannot contract `interaction_grid = :node` (it has no
   such field); the CPU/CUDA node cache-history parity lives only in the suite. Add an
   `interaction_grid` field (a public contract option)?
2. The CUDA PIC routes still thread a `green_cache` argument that `_cuda_pic_green_cache*` always set
   to `nothing` (the CUDA cache lives in the workspace): remove the dead parameter and its three
   helpers?
3. The slice-pair route ignores a cache object of another element type (`cache isa
   _PICSlicePairGreenCache{T}`), where the node route asserts: make the slice-pair route assert too
   (latent; the types always match today)?
4. The internal names still say "slice pair" (`_PICSlicePairGreenCache`, `_pic_slice_pair_green!`,
   `workspace.slice_pair_green_cache`) though they serve every interaction grid: rename them in a
   later hygiene step?

## 6. Ledger

- `docs/todo.md`: the `green_cache` row closed into the archive with its measurements; the plan of
  record's step (5) done; the leftovers row's items (c) and (d)'s green code closed, its items (j)
  and (q) and the questions above carried into plan step 5b; the latest-closure line.
- `docs/history/todo_ledger_archive.md`: a dated note with the closed row as it stood.
- `docs/README.md`: the index entry for this record. `docs/HANDOFF.md`: the plan step 5b handoff (the
  consumed one copied to `result/handoff/`).

## 7. Lessons recorded

Seven, in `docs/experiences.md`: "An agent worktree starts at the remote's main, not at the commit
the brief names"; "A recompile anywhere during a suite run can delete the image its workers mapped";
"A memoization claim measured on one call is not a claim across calls"; "A growth cache turned on by
default moves pins far from the cache"; "A refusal of a retired name is a read of it"; "An extracted
MPI block without its launcher is a pass that launched nothing"; "A tripwire that pins a block's line
count makes a comment edit red".

## 8. Not verified

- The fast lane on the record's markdown commit is the only run on the final tree after the gate
  (section 4); CI's own run of the push is recorded at the next ledger touch.
- The CPU-only CI arm runs none of the CUDA node-cache testsets (they skip loudly without a device);
  the gate above ran them on this host's GPU.
- The validation scripts that run `:node` at the default cache
  (`validation/pic_option_consistency.jl`, `validation/slice_interpolation_emittance_growth.jl`) were
  not re-run: their node numbers move by about 3e-3 relative (the recorded U44 node-versus-base
  7.4e-4 in luminosity was measured without a node cache).
- The CUDA node cache through `StrongStrongTask` was run by the review (R2), not by a suite testset;
  Float32 beams on the CUDA node cache likewise; the CUDA node-mode result change was measured on the
  32x32 fixture only (6.8e-4 in coordinates, 6.1e-3 in luminosity), not at production size.
- The timings are one operating point each (CPU 150k/15/128 at 8 threads; CUDA 500k/15/128), on a
  shared machine, relative.
