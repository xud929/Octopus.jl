# Unit SD brief: the bends' designs formed at compile and stored (plan step 9d)

You are an implementation unit of the Octopus session "plan step 9d" (2026-12-10). Octopus is a Julia accelerator
physics package (repo root of your worktree). Read `AGENTS.md` first (invariants, verification matrix), then this
brief. You edit runtime, tests and documentation inside the scope below, run focused checks, and COMMIT on your
worktree's branch. Never push, never touch the main checkout `/cfs/ad/dxu/Library/Julia/Octopus` (except reading),
never run the full gate.

## Setup (do this first)

- Your worktree was created at `origin/main` = `53aa7dc` (the tooling branches from the remote). Check
  `git rev-parse HEAD` is `53aa7dc...`; that IS your base.
- Run every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-SD`
  (a depot of its own; never plain `julia`, never the default depot: other runs on this host map its images).
  Example: `<wrapper> --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=elements_tracking"], julia_args=["--threads=4"])'`.
- Base tree for before/after comparisons: make a detached worktree of `53aa7dc` at `/tmp/claude-octopus-s9d/SD/base`
  (`git worktree add --detach /tmp/claude-octopus-s9d/SD/base 53aa7dc`), run it with the same wrapper (a different
  project path compiles a different image; that is fine in your depot). Remove that worktree at the end
  (`git worktree remove --force`).
- Scratch and evidence: `/tmp/claude-octopus-s9d/SD/` (probes in `probes/`, outputs beside them). Everything a claim
  in your report rests on (probe scripts, their outputs) stays there; the coordinator commits it as evidence.
- GPU: an RTX 4500 Ada on this host, shared with the other unit. Wrap every CUDA TIMING or register measurement in
  `flock /tmp/claude-octopus-s9d/gpu.lock <cmd>` so two timings never overlap; correctness runs may share the GPU.
- CPU timing: pin with `numactl --physcpubind=20-23 --membind=0` (the other unit uses 24-31), ABAB-interleaved arms,
  one Julia process per tree (`docs/experiences.md`, "Interleave the arms of an A/B").

## The task (owner decision 2026-12-10, `docs/HANDOFF.md` section 8, `docs/todo.md` row "The designs formed at compile")

Plan step 9b (record `docs/history/design_signals_2026_12_10.md`, sections 2.1, 2.2, 5) rewrote two bodies of
`src/elements/lattice_magnets.jl` as departures from a design orbit. The design depends only on the element's
parameters, yet the kernel recomputes it per particle per element per turn:

- `BEND === :drift_kick`: `track_particle(::Symplectic6DMap, elem::LatticeMagnet{...,true,:drift_kick}, ...)` calls
  `st, pend, xend = _dk_design(elem, K0, hstep)` (about 40 transcendental calls at order 4) before its step loop.
- `BEND === true`: `_lattice_bend(h, b0, L, x...)` (called by `_body_step` once per body step, with the step length
  `L` of that body step: the whole `elem.L` without multipole content, `hstep/2` at order 2, `_FR_D1*hstep` and
  `_FR_D2*hstep` (negative) at order 4) forms `C1 = _curv_sin(h, L)`, `C2 = _curv_vers(h, L)`, `cos/sin(h L)`,
  `kappa = h - b0`, `pxd = kappa C1`, and inside `_bend_chord_excess` / `_bend_departure_angle` /
  `_bend_direct_excess` / `_bend_design_excess`: `S1`, `psd`, the design excess `Ed`, and whatever else depends only
  on `(h, b0, L)`.

Cost measured by plan step 9b's review (record section 5; probes in
`docs/history/design_signals_2026_12_10_evidence/probes/R1/`: `cost.jl`, `cost_gpu.sh`, `cost_cpu.sh`, `regs.jl`,
`regs_all.sh`; their paths point at retired worktrees and /tmp dirs, adapt them; the `cell` lattice's TOML is
`validation/reference/madx_translation_ptc_5.09.03.toml`; the ESR source `/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq`):
per turn on CUDA x1.14 / x1.71 (`:exact` DBA ring, Float64 / Float32), x1.50 / x3.11 (drift-kick DBA ring), x1.26 /
x2.33 (translated cell), because a fused kernel's registers are its heaviest member's (drift-kick Float64 162 -> 255,
the maximum, with spills; Float32 111 -> 133; `:exact` Float32 78 -> 89).

**Do:**

1. **The storage mechanism (decided; implement exactly this, the other unit builds on it).** `LatticeMagnet` gains a
   LAST type parameter `DES` and a LAST field `design::DES`. `DES === Nothing` (field `nothing`) iff `BEND === false`.
   - `BEND === :drift_kick`: `design` holds exactly what `_dk_design(elem, K0, hstep)` returns today,
     `(stations, P_end, X_end)`, an isbits tuple of `T`; the kernel reads `elem.design` instead of calling
     `_dk_design`. (Unit O4 will later change the design's CONTENT, the full kick at the stations, not the slot; keep
     one function that forms it, called by the compile, e.g. `_dk_body_design(T, h, K0, kn, ks, psi, hstep, order)`.)
   - `BEND === true`: `design` holds one step design per distinct body-step length the kernel uses (1 entry without
     multipole content or at order 2, 2 entries at order 4: d1 and d2), each an isbits tuple / NamedTuple of `T` with
     every quantity `_lattice_bend` and its helpers form from `(h, b0, step length)` alone, plus the branch predicate
     `abs(h L) < pi/2` if that helps. `_lattice_bend` gets a method taking the step design; the old
     `_lattice_bend(h, b0, L, x...)` signature stays (it forms the step design in `T` on the fly and calls the new
     one), because the suite and probes call it (`test/suite/elements_tracking.jl` many sites). `_body_step` for
     `BEND === true` passes the right step design (change its arity or add an index; then grep the WHOLE `src/`,
     `test/`, `validation/`, `profiling/` for every `_body_step` / `_lattice_bend` / `_dk_design` /
     `LatticeMagnet{` caller: `validation/bbscl_comparison/eltype/probe_strang.jl` calls `_body_step`;
     `test/suite/elements_tracking.jl` lines ~6321 and ~6581 rebuild a `LatticeMagnet` from its type parameters and
     fields; several tests match `LatticeMagnet{...}` positionally). Keep e3eb90d's runtime `elem.b0 == 0` test in
     the `BEND === true` `_body_step` (read the long comment above `_body_step` for why).
   - Where it is formed: in `_lattice_magnet` (the single construction site, ~line 2598), after `bend` is decided.
2. **Extended precision.** For `T in (Float32, Float64)` form every design quantity in `BigFloat` (256 bits, a scoped
   precision, thread-safe: `setprecision(BigFloat, 256) do ... end` is task-scoped in Julia 1.12, check) from the
   element's STORED `T` parameters (`T(h)`, `T(b0)`, `T(L)`, `T(K0)`, ...: the exact design of the element the kernel
   tracks), with cancellation-free closed forms (`_curv_vers`, `_curv_sin`, `_curv_sin_excess` use Float64-grade
   series below a crossover: in BigFloat use closed forms or enough terms; `docs/experiences.md` "A 256-bit reference
   is as exact as the series inside the kernel"), then round ONCE to `T`. For every other `T` (a ForwardDiff dual: a
   parameter derivative; `Complex` or a complex step; `BigFloat`, the 256-bit reference) form the design in `T`
   itself by the same generic functions, so derivatives propagate and the reference stays self-consistent. Any
   compile decision on a value reads `_primal` (`docs/experiences.md`, "A compile decision read in a dual type reads
   the partials at a tie").
3. **Small observation (2) of plan step 9b** (`docs/todo.md` row "Small observations of plan step 9b"): in
   `_lattice_magnet`, `bend = !(b0 == 0)` takes the bend arm for a dual `b0` of value 0 while its primal takes the
   drift: read the primal as `_dk_route` does; a test (red first) differentiating through `b0 = 0` with both signs of
   the partial.
4. **Measure, before (53aa7dc) and after, and report in a table** (the cost is a per-segment cost: `docs/experiences.md`,
   "A fused kernel's registers are its heaviest member's"):
   - `ptxas -v` registers, stack frame, spills of the fused track kernel: DBA ring `:exact` and `:drift_kick`, the
     translated cell, Float32 and Float64.
   - Per-turn time, ABAB pairs (at least 3 pairs), CUDA 1e6 particles F32 and F64 on the R1 configurations, CPU 4
     threads pinned F64 (DBA exact, DBA dk, ESR as translated if it runs in reasonable time).
   - Kernel-parameter bytes: `sizeof` of each bend runtime before / after, and the segment count `:auto` takes for the
     DBA ring, the cell and the ESR (`_cuda_segment_plan`, `src/track/phase6d_track.jl`), since a bigger tuple can
     cross the 32764 B limit.
   - Accuracy: distance from the 256-bit result (ulps of each coordinate's scale) on the triage's bend instances and
     plan step 9b's DK/WB testsets' instances, before / after: nothing may get worse beyond rounding noise, and say
     where it got better. Probe at `L < 0` and at both integrator orders (`docs/experiences.md`, "A kernel identity
     derived for a forward step is probed at a backward one").
   - `validation/lattice_magnet_fingerprint.jl run` on base and new (CPU and CUDA, your wrapper, the GPU lock), then
     `compare`: every `BEND === false` case must stay BITWISE on CPU and CUDA (the owner was told "every other magnet
     stays exactly as it is"); list each moved array with its size in ulps of scale and confirm it moved toward the
     256-bit result. Do NOT re-record `validation/lattice_magnet_fingerprint_digests.tsv` (the coordinator does, on
     the merged tree, on a quiet GPU); the suite's stored-digest check (if any runs in your `only=` files) will then
     be red for moved cases: say which.
5. **Tests** (in `test/suite/elements_tracking.jl` unless an existing testset's home is elsewhere; red on the base
   first where it can be red): the stored design equals its 256-bit value rounded once (`T` Float32 and Float64, both
   bodies, both orders, L < 0 substeps included); `DES === Nothing` for every `BEND === false` magnet and not for the
   others (a structural tripwire over the six kinds that compile to `LatticeMagnet`); a knob that moves a bend's
   strength recompiles it and the stored design follows (find how knobs reach `_lattice_magnet`); a parameter
   derivative through a stored-design bend and a drift-kick body against a central difference and a complex step
   (plan step 9b's R1-1 testset "... the route ..." must stay green); the CUDA lane: a bend tracked on the device
   equals the CPU within its existing rounding class. Update every test that rebuilds or matches `LatticeMagnet`'s
   type positionally.
6. **Docs**: the theory note `docs/theory/lattice_hamiltonian_and_conventions.md` sections 5.2 and 5.4 (where the
   design is formed, in what precision), the long comments in `lattice_magnets.jl` that say the design "is formed
   once per particle", `LatticeMagnet`'s docstring (~line 1511), the `_DK_ORDER4_WHY` text only if a statement in it
   becomes false (unit O4 owns the order-4 regime).

**Not yours:** the order-4 drift-kick remainder (unit O4: the full kick at the design's stations, a divided-difference
departure kick, the regime bound); the compile-time warning for large order-4 steps (the coordinator); re-recording the
fingerprint table; the rounding classes' bounds (do not loosen any; if a class turns red, stop and report).

## Checks before you report

- `only=elements_tracking` and `only=core` green (the core file holds source sweeps: `Core.Box`, detached docstrings,
  control characters, pins); `only=contracts_metadata` if you touched a contract; the CUDA lane runs inside those
  files when a GPU is visible: say which CUDA testsets ran.
- `validation/tracking_backend_consistency.jl` (CPU and CUDA) green on your tree.
- `git diff --check` clean; no stray files.

## Report

Commit on your branch with a message `type(scope): lower-case summary` and a body (what, why, the checks run); then
write `/tmp/claude-octopus-s9d/SD/report.md`: the commit sha, every file changed, the mechanism as built (field types
per BEND, the formation function names: unit O4 needs them), the measurement tables (registers, per-turn ratios with
[min, max] over pairs, bytes and segments, accuracy before/after), the fingerprint compare summary, every test added
(red on the base? how), what you could not verify, and anything surprising. Your final message: the sha, the
report path, and a 10-line summary.

## Lessons that apply (`docs/experiences.md`, read each section named)

"Removing an untaken branch is not arithmetic-neutral on the device"; "Small lessons of plan step 9b" (naming a
condition moves device rounding; a reused product is spelled `_mul_rn`; a `pgrep -f` wait loop matches itself: wait on
a pid); "A bitwise before/after on a CUDA route needs the same tree run twice first"; "A performance fix is proven
bitwise before it is timed" (here the design values move by design: say exactly which arrays move and why);
"A fused kernel's registers are its heaviest member's ..."; "A compile decision read in a dual type reads the partials
at a tie"; "A check at compile needs the compile cache to key on what it checks"; "Nothing that recompiles may run while
a gate or a launcher does" (your depot protects you).
