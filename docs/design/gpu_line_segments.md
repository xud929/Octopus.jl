# GPU line segments: a fused CUDA line launched in pieces

> **Status: implemented (2026-12-08, plan step 8, unit SG; phase 1 the probe and this note, phase 2 the
> implementation on the same day).** The decision to build it is the owner's (decision 3 of 2026-12-05,
> `../history/owner_decisions_2026_12_05.md`), and so are its four forms and its bitwise clause (the answer
> of 2026-12-08 to plan step 7's questions, recorded in `../HANDOFF.md` section 8, answer 2). The coordinator
> accepted D1 to D15 as written and took the proposals of section 7 as engineering defaults, the owner to
> confirm them at the next interview. Sections 3 and 4 were written from a probe of the split's CUDA
> rounding that ran on the tree at `7def736` (section 3); every number in them was measured that day on the
> RTX 4500 Ada (sm_89, PTX 9.0, CUDA runtime 13.0, driver 13.3, CUDA.jl 6.3.1), the probe scripts and their
> logs named in section 6. Section 5 says what landed where. It closes the `todo.md` row "Large CUDA fused
> tuple exceeds kernel parameter memory" (D14). The split class was re-measured on the merged tree `35ede04`
> (unit KR's face and `_rot_xz` rewrites in) by `validation/gpu_line_segments_split.jl` at its full point:
> section 3.7; the numbers of sections 3.2 to 3.5 are 7def736's kernels, kept as the record of the probe.

## 1. The problem

A CUDA line is tracked by ONE kernel, `cuda_track_kernel!(rep, elems, turns[, ctx])`
(`src/track/phase6d_track.jl`), whose second argument is the whole compiled line, a tuple of isbits runtime
elements that `fusedTrack` unrolls at compile time. A kernel's arguments travel in the launch's parameter
space, which CUDA.jl caps: `sum(aligned_sizeof, [KernelState, converted argument types...])` against
4096 B, or 32764 B when the device's base capability is at least 7.0 and the PTX ISA at least 8.1
(CUDA.jl 6.3.1, `CUDACore/src/compiler/compilation.jl`, the check before the `ptxas` call). On this
device that is 32764 B = 31.996 KiB, and the stage-0 fixture of 1024 operations needs 36088 B in Float32
and 67832 B in Float64 (section 3.1): the launch is refused, nothing tracked (the refusal probe,
`../history/api_migration_stage7_2026_12_03_evidence/cuda_tuple/`). A real ring is longer than that (the
translated ESR has 5,446 placements, `large_lattice_execution.md`), and one kernel over a whole machine is
also one compile over the whole machine, the cost the CPU's bounded host plan was built to avoid.

The owner's decision: `segments` on `CUDALaunchConfig`, in four forms, `:auto` keeping today's one kernel
where the line fits. The bitwise clause (answer 2 of 2026-12-08): splits are bitwise if they can be shown
so; otherwise a split's deviation is a measured rounding class with per-precision bounds by the x4 rule.
`:auto` on a line that fits is today's kernel, bit for bit; the CPU is unaffected.

## 2. What exists

- **The one launch.** Every fused CUDA launch of a line goes through `_cuda_launch_track_policy!`: the
  task's fast loop and its plan loop (`FusedSegment`), the bare `track!` with or without a context, the
  elementwise walker's flushes, and the strong-strong task's line blocks (through `track!`). It resolves
  the block count (`_cuda_fused_occupancy_blocks`, cached by line type), records the `:cuda_fused_launch`
  receipt and launches. It is the single site a size rule must sit at.
- **A per-turn host loop over segments already exists, twice.** `_track_cuda_policy_elementwise!`
  splits a line around the elements lifted out of the fused kernel (strong beams, wrappers holding one),
  per turn, each piece launched as a one-turn fused kernel under the turn's context; and the task's plan
  (`_build_tracking_plan`) cuts the line into `FusedSegment`s at every active in-line hook (an observer,
  an action, a phase-space reset, a particle-tunes map), each launched per turn. A segmented launch is
  the same shape with cuts the hooks did not ask for.
- **The task already launches one turn at a time.** Both task loops call `track!(rep, line, 1, policy,
  ctx)` per turn, after `update_line` realised the turn's modulated elements on the host; only the bare
  `track!(rep, line, turns; ...)` runs its turns inside the kernel.
- **Names live in the task, not the runtime.** A task's elements are placements with occurrence paths
  (`RING/ARC1[2]/CQS[1]/QF[1]`; `placement_table`, `find_placements`), dissolved to leaves at the task
  boundary (`_task_description_entries`) except a line with state of its own (a misaligned girder), which
  compiles to ONE op (`CompositeLine`, possibly inside a `MisalignedElement` or a `RefTilted`). The
  compiled physics line holds one op per placement, hooks and inert markers dropped.

## 3. What was measured (2026-12-08, tree `7def736`)

### 3.1 The limit and the payload

CUDA.jl's count, reproduced from the converted types (`bytes_probe.jl`): the fixed part of the context
kernel's arguments is `KernelState` 16 B + the converted representation 192 B (six `CuDeviceVector`s of
32 B) + `turns` 8 B + `TrackingContext` 32 B = 248 B (216 B for the contextless kernel). The stage-0 fixture
of 1024 operations is 35840 B of elements in Float32 and 67584 B in Float64, totals of 36088 B = 35.242 KiB
and 67832 B = 66.242 KiB: the two figures of CUDA.jl's recorded refusal, to the byte. Against the 32764 B
limit the largest prefix of that fixture that launches is 928 operations in Float32 and 493 in Float64 (the
row's "about 930 and 495"). A selection of the 35 registry kinds' converted bytes (all in the log), Float64
and Float32: marker 0 and 0; kicker 16 and 8; thin quadrupole 48 and 24; thin RF cavity 56 and 28; drift
144 and 88; sector bend 144 and 88; quadrupole 176 and 104; sextupole 192 and 112; lumped radiation 216 and
112; `Linear6D` 288 and 144, the largest. So one Float64 segment holds about 185 quadrupoles or 225 drifts and
bends (32516 B of budget), and 580 to 2000 thin kicks.

### 3.2 The split's rounding

**Method** (`split_probe.jl`). The real path, `execute!` of a `TrackingTask`, so the task's compile, binding,
per-turn `update_line` and context are today's, with the one launch function `_cuda_launch_track_policy!`
redefined (`@eval`, the GPU probe method of `docs/experiences.md`) so that, given cut positions, it cuts the
tuple it receives and launches the existing kernel on each piece, per turn, with `turns = 1` and that turn's
context: the shape D8 implements. With no cuts the redefined body is today's, verbatim. Beam: the
cross-backend point's, the first 10000 particles of `_contract_default_initial_rep` in each precision, the
elements built in it, the point's RNG state. Arms per line, precision and turn count (1 and 20): the
unchanged route twice (the run-to-run floor; the fused kernel has no atomics), the redefined route without
cuts against the stock one, equal splits at k = 2, 3, 4, one cut at the first occurrence of every adjacent
kind pair, and a cut at EVERY boundary (each operation its own kernel). Recorded per arm: bitwise, max and
median ulps of each coordinate's scale, the fraction of particles differing. Controls: the bare `track!`'s
in-kernel turn loop against a host loop of one-turn launches (bitwise on every line), and the task's line
against the bare `compile_runtime` of its specs (bitwise without a ring cavity; with one the task's survey
binding makes it another line, 3.5e-7 m in z in both precisions, which is why that control is not a
rounding comparison).

| line | operations | kinds | split arms | bitwise |
|---|---|---|---|---|
| FODO cell + sextupole (`_lattice_cell_specs(:fodo)`, nst 4, order 4) | 5 | quadrupole, drift, sextupole | 28 | 28 |
| DBA cell + sextupole | 10 | quadrupole, drift, sbend, sextupole | 36 | 36 |
| TBA cell + sextupole | 14 | quadrupole, drift, sbend, sextupole | 36 | 36 |
| stage-0 cycle x 8 | 64 | drift, thin quadrupole, thin sextupole, marker, xy coupling, momentum and crab dispersion, chromaticity kick | 48 | 48 |
| BBSCL case L, 8 cells (nst 1, order 2) | 81 | thin RF cavity, quadrupole, sextupole, drift, sbend with fringes | 40 | 40 |
| mixed line: FODO working point with two misaligned quadrupoles, an RF cavity with a turn-table phase, two crab cavities with white phase and turn-table amplitude noise, a tilted sextupole, an sbend with `ref_tilt`, faces and fringes, a thin multipole, a patch, a marker | 15 | 9 | 68 | 53 |
| every registry kind's example that chains (26 kinds; 1 and 3 turns) | 26 | 26 | 116 | 107 |

In all, 348 of 372 split arms bitwise. Every floor arm and every redefined-without-cuts arm was bitwise
(4 of 4 per line). The fifteen moving arms of the mixed line are the cuts on either side of its sector bend
(after the misaligned quadrupole, before the patch) and the splits containing them (k = 3, every
boundary); the nine of the registry line, the cut between the solenoid and the patch, the one between the
patch and the RF cavity (Float64, 3 turns: 2 particles of 10000, 0.03 ulps of z's scale) and every
boundary. Their sizes, in ulps of the coordinate's scale against the one kernel:

| arm | Float64, 1 turn | Float32, 1 turn | Float64, 20 (3) turns | Float32, 20 (3) turns |
|---|---|---|---|---|
| mixed, quadrupole / bend | 64 (px), 9.5 % of particles | bitwise | 540.5 (y), 83 % | 522.5 (y), 55 % |
| mixed, bend / patch | 25 (px), 16 % | 26 (px), 11 % | 439.5 (y), 93 % | 483.5 (y), 73 % |
| mixed, every boundary | 88.5 (px), 23 % | 26 (px), 11 % | 572.5 (y), 99 % | 625 (y), 81 % |
| registry, solenoid / patch | 1 (x), 10 % | 1 (x), 10 % | (3 turns) 120 (z), 69 % | (3 turns) 128 (z), 70 % |
| registry, every boundary | 4 (px), 28 % | 4 (px), 27 % | (3 turns) 128.5 (z), 81 % | (3 turns) 128 (z), 81 % |

Every moving cut sits next to an element that opens with the plain radicand `(1 + pz)^2 - px px - py py`:
the patch (`_patch_map`) and the bend's pole face (`_rot_xz`, present because the mixed line's bend has
`e1` and `e2`; the cells' and case L's bends have none and never moved). The narrowing probe
(`narrow_probe.jl`, three-element lines, one turn, the bare per-turn route) and two A/B steps settle it:

- the mixed line's moving cuts reproduce on [misaligned quadrupole, that bend, patch] alone (Float64: 128 ulps
  of px's scale cut after the quadrupole, 50 after the bend; Float32: 0.2 of py's and 50 of px's), while the
  same bend between drifts, the bend's faces without the tilt, the tilt without the faces, a ref-tilted
  quadrupole and the patch between drifts are each bitwise across both cuts in both precisions: the effect
  needs the neighbours, as a choice the compiler makes over the code around an operation does;
- with the plain radicand spelled `_ps_radicand` (one `fma`, the lattice drift's form) in `_patch_map` and
  `_rot_xz`, redefined in the probe process only, that three-element line becomes bitwise across both cuts
  in Float64 and across the second in Float32; with the roll's products (`_s_rotate`, `c x + s y`) also
  rounded once each, bitwise across both in both precisions. So the operation the cut changes is the plain
  radicand's product-into-subtraction fusion (with the roll's `c x + s y` a 0.2-ulp second), the shape the
  lattice drift's `_ps_radicand` was spelled to remove after the same accident ("A bitwise cross-backend
  agreement is only as explained as its last accident");
- the registry's [solenoid, patch, drift] still moves by 1 to 2 ulps across the cut after the solenoid with
  both spelled; it was not traced further (the coordinator's 30-minute box).

Against an exact evaluation (each line's specs in 256-bit `BigFloat` on the CPU, the T beam converted
exactly, the first 2000 particles; ulps of each coordinate's scale in T): the one kernel, the split and the
CPU are the same distance from it. On the three-element mixed context in Float64, x 30.2, 31.0 and 30.6 and
px 241.9, 241.9 and 239.5 (one kernel, cut after the quadrupole, CPU); in Float32, px 140.9 (one kernel),
139.0 (cut after the bend), 159.8 (CPU); on the solenoid and patch in Float64, px 2.9, 2.9 and 3.1. The
distance is the line's own conditioning (the pole faces' cancellation class), and a split only reorders
the last bits within it: it does not move the result away from the exact answer.

### 3.3 Why it is a measurement and not a construction

The PTX of the context kernel on case L in Float64 (`ptx_probe.jl`, `CUDA.code_ptx(...; kernel = true,
dump_module = true)`, 4.7 MB) has the kernel calling ONE device function, `julia_fusedTrack`, with all 81
elements inlined into it; its only calls are slow paths (930 trigonometric reductions, 32 `pow`, the
exception reporters). Inside: 4350 basic blocks, 19675 `fma.rn.f64`, 7473 plain `mul.f64` (which `ptxas`
may still fuse into a following add), 1956 `mul.rn.f64` (the spelled `_mul_rn`), 2123 `add`, 2964 `sub`, 2700
`div.rn`, 388 `sqrt.rn`. An element boundary is therefore not a call boundary: the compiler sees the line as
one straight function, and a rounding choice that depends on the code around an operation can differ
between the one kernel and a piece of it (3.2 measures where it does).

### 3.4 The cost per turn and the compile (`timing_probe.jl`)

Case L (81 operations, nst 1, order 2), 1,048,576 particles of the point's closed-form beam, through
`execute!` with `record_turn_times`; arms k = 1 (today's one kernel), k = 2 (a cut after 40) and k = 4 (after
20, 40, 61), interleaved A B C six times in one process, 50 turns a round, the median turn of each round and
the median over rounds; the GPU lock held throughout, the probe the only compute process on the device
before and after, the host's load average 35 to 40 (other units compiling).

| precision | k = 1 | k = 2 | k = 4 | spread of the six rounds |
|---|---|---|---|---|
| Float64 | 101.64 ms | 101.67 ms (1.000) | 101.54 ms (0.999) | 101.30 to 101.81 ms |
| Float32 | 15.94 ms | 10.11 ms (0.634) | 7.16 ms (0.449) | 15.72 to 16.24, 9.92 to 10.15, 7.09 to 7.26 ms |

The first `execute!` of each arm (three turns, every segment kernel compiled; k = 1 ran first and also carries
the process's first host compiles): 115.1, 54.8 and 43.4 s in Float64, 78.1, 58.0 and 46.2 s in Float32. A
kernel's compile grows faster than its length here, so pieces compile in less time than the whole.

### 3.5 The split class's measurement (`class_probe.jl`)

(On 7def736's kernels, the record of the probe; the class on the merged tree, after unit KR's rewrites, is
section 3.7: 243.5 / 264.0, bound 1024 / 2048.)

The x4 rule wants the largest difference over EVERY turn count up to the point's, not the last one, because
ulps of a coordinate's scale move with the scale (`docs/experiences.md`, "A count relative to a moving scale
is monotone in nothing"). On the mixed line, through the task route, one `execute!` per turn, every split
arm compared with the one kernel after each of 20 turns (the floor, one kernel twice, 0 at every turn):

| arm | Float64, max over turns 1-20 | Float32, max over turns 1-20 |
|---|---|---|
| k = 2 (cut after 8) | bitwise at every turn | bitwise at every turn |
| k = 3 | 1913.0 | 1911.0 |
| cut after the quadrupole (9) | 2299.0 | 2667.0 |
| cut after the bend (10) | 1913.0 | 1911.0 |
| every boundary | 2733.5 | 3173.9 |

Every maximum falls at turn 17, in px, where px's scale dips; the every-boundary arm in Float64 read 88, 84,
101, 80, 222, 176, 432, 1120, 1047, 407, 184, 130, 263, 281, 311, 639, 2734, 638, 313 and 572 over the 20
turns, so the twentieth turn alone would have under-read it almost fivefold. By the x4 rule: 4 x 2733.5 =
10934, rounded up to 16384, in Float64, and 4 x 3173.9 = 12696, rounded up to 16384, in Float32. For scale,
the same line's three-element core differs between CPU and CUDA by 199.6 (Float64) and 138 (Float32) ulps
after ONE turn, and a split sits as far from the exact answer as the one kernel does (section 3.2).

### 3.6 The 1024-operation fixture launched (`large_probe.jl`)

The stage-0 fixture through `execute!`, cut by D3's rule (greedy, the count from the converted types; the
incremental layout checked equal to each converted segment tuple's `aligned_sizeof`). Float32: two segments,
operations 1 to 928 (32480 B) and 929 to 1024 (3360 B). Float64: three, 1 to 493 (32504 B), 494 to 984 (32440
B), 985 to 1024 (2640 B). The first `execute!` took 109.3 s in Float32 (the 928-operation kernel's compile
dominates) and 66.4 s in Float64. Against the CPU's run of the same task (4097 particles of the point's
closed form, one and three turns), in ulps of each coordinate's scale: Float32 at most 25.5 (x) after one
turn and 28.5 (x) after three, py and z bitwise; Float64 at most 61 (px) and 168 (px). An earlier run of the
probe, with a cut one position late by the probe's own slip, put 929 operations in the first Float32
segment, and CUDA.jl refused it: "32.047 KiB exceeds the 31.996 KiB limit", 32816 B, which is D3's count
for 929 operations to the byte (248 + 32480 + one 88-byte Float32 drift). The count is exact on both sides
of the limit.

### 3.7 The split class on the merged tree (`35ede04`)

The coordinator's full run of `validation/gpu_line_segments_split.jl` on `35ede04` (unit KR's composed face
momentum and `_rot_xz` rewrite in; `result/plan8_2026_12_08/gates/split_full_35ede04.log`, its table
`result/gpu_line_segments_split/split_class.toml`): 128 arms over the six point lines and both precisions,
120 bitwise at every turn to 20; the 8 that move are all on the mixed line (k = 3, the cut before its bend,
the cut before its patch, every boundary). The largest, 243.5 ulps of scale in Float64 and 264.0 in Float32,
fall at turn 20; by the x4 rule 1024 and 2048 (4 x 264.0 = 1056 rounds up to 2048, which is why the Float32
bound is twice the Float64 one). The cut before the patch now moves from turn 1 in Float64 (2.0) but only from
turn 2 in Float32 (bitwise at turn 1, then 1.0, 7.0, ...), so the CUDA-lane pin compares two turns (reviewer
R3's lead R3-11). Reviewer R3 measured the mixed line's own conditioning at the same point on the host (one
ulp added to every px after every turn reads 497.5 / 473.25 ulps of scale at its worst turn): the merged
class is a reorder amplified by the line, below what a one-ulp-per-turn perturbation does to it. On 7def736's
kernels the probe had read 2733.5 / 3173.9 (section 3.5), about 5.5 times that response: KR's rewrite removed
most of it, as the A/B of section 3.2 named the faces' radicand.

## 4. Decisions

- **D1 One option, four forms.** `CUDALaunchConfig(; threads = 256, blocks = :auto, segments = :auto)`, a
  third field beside the two it has, so only a CUDA policy carries it. The forms are values of one exported
  abstract type, `AbstractLineSegments`, defined beside `CUDALaunchConfig` in `src/policies/Policies.jl`,
  plus the symbol `:auto` (the `blocks` precedent: `:auto` is the one symbol accepted):
  - `:auto` (the default): one kernel when the line fits, today's call (D4); otherwise the fewest fitting
    segments.
  - `MaxSegment(; elements = n)` or `MaxSegment(; bytes = b)`: segments of at most `n` operations, or of at
    most `b` bytes of element payload (D3), filled in line order; the device's limit applies as well.
  - `SegmentCuts(cuts...)`: exact cuts. A cut is an `Integer`, the 1-based position on the compiled line of
    the operation that STARTS a new segment, or a `String` in the placement selector grammar
    (`find_placements`), cutting before every placement it matches; a matched sub-line occurrence cuts
    before its first operation.
  - `SubLines(; level = 1, per_segment = 1)`: cuts at the line's sub-lines of depth `level`, `per_segment`
    consecutive ones per segment (D7).

  Each constructor checks its arguments by name before anything is built: `MaxSegment` takes exactly one
  keyword, a positive integer; `SegmentCuts` at least one cut, each an integer of at least 2 (a cut at 1
  cuts nothing) or a non-empty string, none repeated; `SubLines` positive integers; `segments` any other
  symbol or type is refused naming the four forms. Texts for the implementation to keep (the remedy in each
  is a working spelling): "`MaxSegment` takes exactly one of `elements = n` or `bytes = b`; got both: give
  one, e.g. `MaxSegment(elements = 200)`"; "`SegmentCuts(1)`: position 1 starts the line and cuts nothing;
  give the position of an operation that starts a later segment, e.g. `SegmentCuts(41)`"; "`segments =
  :fewest`: `segments` is `:auto`, `MaxSegment(...)`, `SegmentCuts(...)` or `SubLines(...)`".

- **D2 A segment is a contiguous run of compiled operations; nothing is cut inside an operation.** The unit
  is the tuple the fused launch receives, one runtime op per placement, so a cut always falls between two
  placements. A kept-whole sub-line (`CompositeLine` inside its `MisalignedElement` or `RefTilted` frame) is
  ONE op whose entrance and exit frames enclose its members; a cut inside it would track those members
  outside the frame. A selector reaching a member of a kept-whole op is refused by name, whatever else it
  matches ("`SegmentCuts("ARC/GIRDER[2]/QF[1]")`: the selector reaches a member of the kept-whole line
  `ARC/GIRDER[2]`, ONE operation ...: cut before the kept-whole line, `SegmentCuts("ARC/GIRDER[2]")`", the
  remedy resolved before it is printed). An op whose own payload exceeds the budget cannot launch at all:
  refused by name at the launch, naming its placement and its bytes (the largest registry kind is 288 B,
  a hundredth of the budget, so this needs a kept-whole line of some hundred members; Q2).

- **D3 The fit rule is CUDA.jl's own count, from the converted types.** A segment fits when
  `aligned_sizeof(KernelState) + aligned_sizeof(typeof(cudaconvert(rep))) +
  aligned_sizeof(typeof(cudaconvert(segment))) + aligned_sizeof(Int) [+ aligned_sizeof(TrackingContext)]` is
  at most the device's limit: every argument type `@cuda` passes, converted by the function its argument
  conversion calls, so a turn-modulated wrapper counts as the element it realises and a frame wrapper as its
  frame and its inner, padding included, with no per-kind table to keep. Section 3.1 shows this count
  reproducing CUDA.jl's refusal to the byte. The limit is CUDA.jl's rule, read from the compiler
  configuration CUDA.jl builds for the device (`sm`, `ptx`): 4096 B, or 32764 B at a base capability of 7.0
  or more with PTX 8.1 or more. The rule is a copy (CUDA.jl does not export it as a function), so a CUDA-lane
  tripwire holds the copy to the original: a kernel whose arguments total exactly the limit compiles, one
  byte more is refused with CUDA.jl's message. No margin: the count is exact, and the tripwire watches both
  halves of the comparison. The fixed part (all but the elements) is 248 B with a context and 216 B without
  on this device, an element budget of 32516 B (32548 B contextless). `MaxSegment(bytes = b)` counts the
  element payload only (`aligned_sizeof` of the converted segment tuple): the fixed part is the launch's, not
  the line's. A `b` above the budget is honoured as written and the budget applies as well (both are upper
  bounds; the receipt records both).

- **D4 `:auto` on a line that fits is today's call.** The launch first asks whether the whole tuple fits,
  a lookup in a cache keyed as the occupancy cache is (the line's type, the representation's type, whether
  a context is passed). If it fits, the launch runs the code it runs today: the same `_cuda_launch_track_kernel!`
  call on the same tuple, so the same kernel and the recorded device code (nothing in the kernel changes;
  "Removing an untaken branch is not arithmetic-neutral on the device" is why the check stays on the host),
  and the same receipt with `segments = 1`. A line that does not fit is cut greedily in line order, each
  segment filled until the next operation would overflow. That is the fewest segments, because a run inside
  a fitting run fits: its C layout is never larger (shift the run's layout down by its start rounded down to
  the sub-run's largest alignment; a layout from zero is at most that), so filling greedily is optimal, the
  standard argument. Each segment is still measured before it launches, so a count that disagreed with
  CUDA.jl would be a refusal by name, never a launch CUDA.jl refuses.

- **D5 Size rules at the launch, name rules in the task.** `:auto` and `MaxSegment` read only the tuple's
  types, so they live in `_cuda_launch_track_policy!` and every route gets them: both task loops, the bare
  `track!`, the elementwise walker's flushes around lifted strong beams, the strong-strong task's line
  blocks. `SegmentCuts` and `SubLines` read placement paths, which only a task has: a `TrackingTask` resolves
  them once per compile (`_runtime_entries`) against its placements into start positions on its physics
  line, and its plan builder cuts there as it cuts at an in-line hook (`_build_tracking_plan` flushes a
  `FusedSegment` at each position, on a CUDA policy only, so the CPU's plan is untouched). The fast loop is
  not taken when the policy carries explicit cuts: one clause in `_fast_tracking_path`, the one predicate the
  loop and its receipt read. Each piece then passes the launch's size rule like any tuple. The bare `track!`
  refuses an explicit form by name ("`SegmentCuts` and `SubLines` are resolved against a task's placements;
  a bare `track!` takes `segments = :auto` or `MaxSegment(...)`; for cuts by name use
  `TrackingTask(line; policy = ...)`"); the `StrongStrongTask` takes the size rules and refuses the explicit
  forms by name in this batch (Q3).

- **D6 `SegmentCuts` is exact or refused.** Resolution runs at the task's compile, before any turn: each
  integer within `2:n` of the physics line ("`SegmentCuts(97)`: the compiled line has 81 operations; a cut is
  a position from 2 to 81"); each string matching at least one placement (else refused naming the string and
  the line, pointing to `line_tree(line)` for the paths); no cut inside a kept-whole op (D2); one position
  reached twice (`41` and `"RING/CELL[5]"`, say) refused as a repeat. Then each piece is measured (D3), and
  one that does not fit is refused by name with its first and last placement, its bytes, the budget and a
  remedy computed by the greedy rule and checked before it is printed ("... add the cuts 41 and 77:
  `SegmentCuts("RING/CELL[5]", 41, 77)`, or use `segments = :auto`"). As landed after the fix unit FX-SG
  (reviewer R3's leads R3-1, R3-2, R3-6): every piece over the budget is counted and the remedy is the union
  of their greedy cuts; a selector whose only match starts the line (it cuts nothing, as `SegmentCuts(1)`)
  is refused with a cut after its run; a selector reaching a member of a kept-whole line is refused even
  when it also matches loose placements (one naming the kept-whole line itself, which reaches its members by
  path prefix, is a cut before it); and every remedy a refusal prints is first resolved through the same
  rule (`_segment_cuts_remedy`), `segments = :auto` printed instead when it would be refused.

- **D7 `SubLines` cuts at the hierarchy, and falls back loudly.** A sub-line is read from the placement
  paths, which survive dissolution (`ARC1/CQS[2]/QUADRUPOLE[1]`): at `level = 1` the groups are the runs of
  operations whose paths share their first two segments (the line's own name, then its direct sub-line
  occurrence); a kept-whole sub-line (a misaligned girder, ONE operation) is the sub-line its own path names,
  so two adjacent girders are two groups and a line of girders has sub-lines (the fix unit FX-SG, reviewer
  R3's lead R3-4); operations placed at a shallower depth (a cavity between cells) form one group per maximal
  run. `per_segment` consecutive groups make a segment. A segment that does not fit is cut back to single
  groups; a group that still does not fit is cut at its own sub-lines (`level + 1`), recursively, and at the
  leaves by size (greedy, D4). ONE warning per run names the first piece cut back that way (a chunk cut back
  to single groups included, since FX-SG: R3-3) and how many there were; the receipt carries every cut and
  every piece (`segment_fallback`) and the form itself (`segment_rule`, R3-8). A line compiled to one
  operation (a kept-whole line given whole) is refused by name with `segments = :auto` for either form
  (R3-14). A level with no sub-line is refused by name with the deepest level
  the line has ("the line `RING` has no sub-line at level 2 (its deepest is 1): `SubLines(level = 1)`, or
  `segments = :auto`"). The form's purpose is the compile: equal sub-lines compile to equal segment types,
  so a ring of 64 identical cells compiles one kernel for all of them, where greedy cuts at arbitrary
  positions compile one kernel per segment (section 3.4 measures a compile).

- **D8 The segmented launch: a host loop over turns and segments, in line order, on one stream.** For each
  turn `t` of the call (one on every task route; `turns` on the bare `track!`), the context is the one the
  in-kernel loop computes, `with_turn(ctx, ctx.turn + t - 1)`, index offset unchanged; each segment launches
  the existing kernel on its sub-tuple with `turns = 1` and that context, on the caller's stream, with no
  synchronization between segments (launches on one stream run in order). The block count is resolved per
  segment by the existing rule, whose cache is keyed by the tuple's type; the kernel is grid-stride, so a
  particle's arithmetic does not depend on it. Lifted strong beams are untouched: the elementwise walker
  already flushes around them, and each flushed piece passes the size rule. Turn-modulated elements are
  realised on the host by `update_line` before the launch; a realised element's type is the same every turn,
  so the cut positions are a property of the line's type, computed once, and each turn's updated tuple is
  sliced at them (a generated getfield sequence below the host fusion bound, `_HOST_FUSION_LIMIT`, an
  inference-erased loop above it, as `large_lattice_execution.md` requires of every walk of a machine-sized
  tuple).

- **D9 The receipt.** `:cuda_fused_launch` keeps its five fields and adds: `segments` (the count; 1 on a line
  that fits under `:auto`), `segment_rule` (the requested form, printed in its own spelling),
  `segment_starts` (the 1-based start of each segment on the tuple the launch received), `segment_bytes`
  (each segment's element payload), `fixed_bytes` and `limit_bytes`; on a cut line `blocks` holds one count
  per segment. One receipt per launch call, as before (a cut line's call launches all its segments for all
  its turns), recorded only under an active audit, so a run with no audit builds nothing per turn. A task's
  explicit cuts are on its `:tracking_turn_timing` receipt beside `fast_path`, which they turn off:
  `segment_cuts` (the start positions), `segment_paths` (each segment's first operation and placement) and
  `segment_fallback` (the `SubLines` groups cut deeper or by size); each piece of the plan then records its
  own `:cuda_fused_launch` receipt.

- **D10 Inactive and invalid.** A CPU policy has no `segments`: it is a field of `CUDALaunchConfig` only, and
  no CPU constructor takes the keyword. On a line that fits, `:auto` is inert by design and says so, in the
  receipt (`segments = 1`) and in `configuration_report` (`segments`, `:unresolved`: "one kernel when the line
  fits, else the fewest fitting segments, resolved at the launch"); an explicit form is `:resolved`. An
  explicit form on a line that would fit is a request and is honoured. Schema: `segments =
  ConfigurationOptionMeta(Union{Symbol,AbstractLineSegments}, :auto, ...; supported_backends =
  (CUDABackend,), consumer = :cuda_fused_launch)`, pinned against the constructor by
  `validate_configuration_metadata()`.

- **D11 The effectiveness test at the consumer.** In `PublicConfigurationEffectivenessContract` and a
  `test/suite/cuda.jl` testset, on the FODO cell of `_lattice_cell_specs` (and on a two-cell line for
  `SubLines`): each form changes what the launch does, read from the receipt (`segments`,
  `segment_starts`), and the tracked coordinates compare to `:auto`'s by D13's rule; `MaxSegment(elements = 1)`
  gives one segment per operation, `MaxSegment(bytes = b)` with `b` one operation's payload the same,
  `SegmentCuts` by position and by name start a segment where asked, `SubLines` on two cells gives two
  segments. The stage-0 fixture, refused today, launches under `:auto` (D14). Each refusal of D1, D2, D5, D6
  and D7 has a red test on its text, and its remedy is built and run through the same checks.

- **D12 The cost: none measured in Float64, a gain in Float32, and a smaller compile.** A segment boundary
  adds one launch and one global read and write of the six coordinates per particle per turn (the fused
  kernel keeps a particle in registers across the whole line), and each distinct segment type compiles its
  own kernel. Measured on case L at 1,048,576 particles (section 3.4): no cost in Float64 (101.6 ms per turn
  at k = 1, 2 and 4, within 0.1 %), and in Float32 the cut line is FASTER, 15.9 ms per turn in one kernel,
  10.1 ms in two, 7.2 ms in four; the compile of the pieces took less than that of the whole. So
  "one kernel when the line fits" is the owner's rule for `:auto` because it is today's route and bitwise,
  not because it is the fastest: a Float32 user who wants speed asks for `MaxSegment` or `SubLines`, and
  `measure_execution` (unit ME) is the instrument that finds it (D15). The per-segment occupancy resolution
  (D8) is what lets a small kernel run more blocks than the large one; why the large Float32 kernel is that
  much slower (registers, occupancy, instruction cache) was not investigated.

- **D13 The bitwise clause: a measured class, one bound per precision.** Splits are not bitwise by
  construction (section 3.3), and the probe found cuts that move (section 3.2): every moving cut sits next
  to an element that opens with `ps = sqrt((1 + pz)^2 - px px - py py)` in its plain form, a `Patch` or a
  pole face (`_rot_xz`), and the A/B of section 3.2 names the operation: that radicand's
  product-into-subtraction fusion, which the device decides over the code around it. Every other cut
  measured (the lattice magnets, drifts, thin kicks, cavities, turn-modulated wrappers, misalignments, the
  registry's other kinds) was bitwise. By the owner's clause, therefore:
  1. `:auto` on a line that fits is the recorded kernel (D4): bitwise by construction, on every line.
  2. A split against its one-kernel run is of ONE class, `_CUDA_SPLIT_BOUNDS` (src/track/Track.jl), with one
     bound per precision by the x4 rule, written by the validation script's `--write`: on the merged tree
     `35ede04` 1024 ulps of a coordinate's scale in Float64 and 2048 in Float32 (4 times the largest
     measurement over every turn count from 1 to 20, 243.5 and 264.0, rounded up to a power of two; section
     3.7). On 7def736's kernels the probe gave 2733.5 and 3173.9, so 16384 in both (section 3.5). No
     per-cut, per-kind-pair or per-line class.
  3. Its measurement point: the lines of `_cuda_split_point_lines(T)` (src/contracts/Contracts.jl; the FODO,
     DBA and TBA cells with a sextupole, the stage-0 cycle x 8, case L at 8 cells, the mixed line; keyed by
     their compiled values, `_line_key`), both precisions, at most
     `_CUDA_SPLIT_TURNS` = 20 turns, the point's beam (the first `_CUDA_SPLIT_PARTICLES` = 10000 particles of
     `_contract_default_initial_rep`) and RNG (`_cross_backend_point_rng()`). The registry line of the probe
     (measured at 1 and 3 turns only, below the mixed line's maximum) is not in the point: a split of it is
     a diagnostic. At the point a
     reader judges the class; off it the numbers are a diagnostic, NOT JUDGED, as the cross-backend line
     rule treated an unmeasured line (a rule the rounding simplification batch removed, 2026-12-12), because a cut's last-bit difference is amplified by the rest of the
     line by a factor no member bound predicts ("A bound in ulps of the output's scale does not compose over
     a line"; the mixed line's cut after the quadrupole reads 64 ulps after one turn and 2299 after
     seventeen). The case is narrow in use: a
     line that does not fit has no one-kernel run to compare with, and one that fits runs one kernel under
     `:auto`; only an explicit form on a fitting line, or a comparison of two segmentations, meets it.
  4. It lives beside the cross-backend classes in `src/track/Track.jl`, the pattern the brief names: the
     bounds and the point's constants, `_cuda_split_bound(T)`, `_cuda_split_at_point(elements; turns, beam,
     rng)` (the conditions the cross-backend classes' judgement read, turns, beam, RNG and precision, plus
     the line's membership in the point; since the rounding simplification batch, 2026-12-12, which removed
     those classes and their judgement, the split's point check is its own, its 10000 particles the bitwise
     prefix of `_contract_default_initial_rep`: `../design/rounding_simplification.md`, section 4.3) and `_cuda_split_judgement(agreement; ...)` (bitwise passes anywhere; at the
     point judged against the bound; off it NOT JUDGED with the reasons); the validation instrument of section 5 is its measurement and its
     regression check, and a CUDA-lane suite pin runs its cheapest line (the mixed line's moving cut, two
     turns since the merged tree, where the Float32 cut is bitwise at turn 1; both precisions) against the
     bound and the FODO cell against bitwise.
  5. Nothing is spelled to make the moving cuts bitwise: spelling the radicand of `_patch_map` and
     `_rot_xz` as `_ps_radicand` is local but not free, since it moves today's CPU and CUDA results of every
     patch and pole face (Q5), and `_rot_xz` is being rewritten in this batch by unit KR, after which the
     class is re-measured on the integrated tree before its bounds are written into the source.
  6. CPU against CUDA is unchanged: a split line is judged by the cross-backend classes as its one-kernel
     run is (since the rounding simplification batch, by the rounding reader's G and X, as any line).

- **D14 The large-tuple row closes with a launch above the old cap.** The closure test is the stage-0
  fixture of 1024 operations (the refusal probe's eight-kind cycle) through `execute!` under `:auto`, Float32
  and Float64, and section 3.6 shows the launch works: 2 segments in Float32 (928 and 96 operations) and 3
  in Float64 (493, 491 and 40), where today both are refused. The test checks the receipt (`segments`,
  `segment_starts`, every `segment_bytes` within the budget), `next_turn`, and the coordinates against the
  CPU (the large-line host plan). As landed (the coordinator's decision of 2026-12-08, after the cost below
  was measured; the owner's direction of the same day: a fixture's few-ulp agreement is a stated tolerance,
  not table machinery), the CPU-against-CUDA agreement is held to a bound stated in the test itself, the x4
  rule on a measurement at the point's beam, counts and RNG, every turn count to 3: 175 ulps of scale in
  Float64 (px, 3 turns, 10000 particles) and 48.5 in Float32 (x, 2 turns), so 1024 and 256, with its
  provenance in the test's comment. A measured-line row of the regime table (src/contracts/Contracts.jl's,
  removed with the cross-backend classes on 2026-12-12) was built first and dropped: every reader of the table iterates it, and it cost the backend-consistency script's
  gate arm about 4.6 minutes (980 s at load 30 against 704 s with the fixture shrunk to eight members, over
  the arm's 900 s kill; 428 s recorded alone in plan step 7) and the CUDA class testset 3.3 minutes (11m54s
  against 8m21s-8m46s). Its first build also exposed the key defect of section 5 (`_line_key`), which stays
  fixed. The refusal probe's record stays as the before.

- **D15 What `measure_execution` reads (unit ME; wired as landed, section 8).** A variant is compared with
  the first bitwise first (ME's rule, M10): `matches` is true when every coordinate is bitwise, which is what
  `threads` and `blocks` variants give (the grid-stride kernel tracks each particle alone; ME measured 64,
  128 and 256 threads bitwise on case L). With no `match_rule`, a not-bitwise CUDA variant of a
  `TrackingTask` whose policy differs from the reference's ONLY in `segments` (every other field of the
  policy and of its launch compared, read from the types: `_measure_same_fields`) is the split class's
  question (`_measure_split_variant`), judged by `_cuda_split_judgement` (`_measure_judge_split`, in
  `src/tasks/ExecutionMeasurement.jl`): at the class's point within its bound a match, beyond it excluded
  from `best` with the reason; off the point (another line, more than 20 turns, another beam or RNG, a window
  that does not start at turn 0, or a reference that is itself cut) NOT JUDGED with its size, and NOT a
  match (`matches == false`, since the fix unit FX-SG: reviewer R3's lead R3-10 found the earlier "kept a
  match" made the check unable to fail off the point). `best` ranks it, with the reason as the note on its
  entry and in its display, only while its size is within the class's bound for its precision, the bound
  taken as a guide and not a judgement (`_cuda_split_guide`; `judged_by = :split_class_not_judged`, which
  `best` reads, never the reason's text); beyond that bound it is excluded with its size and the bound in the
  reason (the fix unit FX-SG2: reviewer R3's lead R3b-3 found an off-point variant of any size ranked first;
  the coordinator's engineering default of 2026-12-08, recorded beside Q6 for the owner). A value finite on
  one side only is no rounding difference and is excluded wherever it happens. A caller's `match_rule` is applied as given, and a CPU variant against a CUDA one keeps ME's rule
  (bitwise unless a rule is given; the cross-backend classes are a rule a caller may pass).

## 5. Implementation and verification (phase 2, as landed)

- **The option.** `src/policies/Policies.jl`: `AbstractLineSegments`, `MaxSegment`, `SegmentCuts`, `SubLines`
  (exported, each constructor checking its arguments by name, each printed in its own spelling), the
  `segments` field of `CUDALaunchConfig` and of `ResolvedCUDAExecutionPolicy` (whose three-argument form
  stays, `:auto`), the schema entry (`consumer = :cuda_fused_launch`) and the `configuration_report` row
  (`src/beam/Beam.jl` passes the form through resolution and reports it); `validate_configuration_metadata()`
  pins the default and the field set (`src/tasks/strongstrong/interface.jl`).
- **The launch.** `src/track/phase6d_track.jl`: outside the CUDA block, the pure planning
  (`_segment_layout_bytes`, `_greedy_segment_starts`) and the refusal of an explicit form on a route
  without placements (`_reject_explicit_segments`, called by the public `track!` after resolution and by
  the `StrongStrongTask`); in it, the limit (`_cuda_param_limit`), the fixed bytes, the plan
  (`_cuda_segment_plan`, cached beside the occupancy cache, every planned segment checked against its
  converted tuple's own `aligned_sizeof`), the receipt (`_cuda_fused_receipt!`) and the segmented branch of
  `_cuda_launch_track_policy!` (`_cuda_launch_segmented!`).
- **The task.** `src/tasks/Tasks.jl`: `_resolve_task_segment_cuts` (once per `execute!`, after the compile,
  before any turn; the placement walk `_physics_placements` counted against the compiled line, a
  disagreement refused by name), `_resolve_segment_cuts` and `_resolve_sub_lines` with their refusals,
  the plan builder's cuts (`_build_tracking_plan(...; cuts)`), the `_fast_tracking_path` clause and the
  receipt fields of D9; the launch then sees the task's policy with `segments = :auto`.
- **The class.** `src/track/Track.jl`: `_CUDA_SPLIT_BOUNDS` (written by the validation script),
  `_cuda_split_bound(T)`, `_cuda_split_at_point(elements; turns, beam, rng)` and `_cuda_split_judgement`;
  `src/contracts/Contracts.jl`: the point's lines (`_cuda_split_point_lines`), the 1024-operation fixture
  (`_cuda_split_stage0_fixture`; D14, judged against its stated bound in its test, no table row), and
  `_segments_effectiveness`, which `PublicConfigurationEffectivenessContract` runs on CUDA.
- **Tests.** `test/suite/contracts_metadata.jl` (CPU lane): "GPU line segments: the four forms are checked
  by name, ...": every construction refusal with its remedy built as written, the printing, the schema and
  report, the layout rule against real tuple types, the planner, the placement walk against the compiled
  line on every line shape (the point lines, a ring with sub-lines, a misaligned girder and an in-line
  observer, nested tuples, a compiled op), the sub-line grouping, the kept-whole test, and the split class's
  judgement at and off its point. `test/suite/cuda.jl` (CUDA lane): "GPU line segments: the parameter limit
  is CUDA.jl's, and every form changes the launch at its consumer" (the limit tripwire; each form on the
  FODO cell and a ring of cells, receipts and bitwise results; every task-side refusal before any turn, with
  its remedy run; the bare `track!` refusal and its size rule with and without a context) and "GPU line
  segments: the 1024-operation fixture launches above the old one-kernel cap, and a moving split is within
  its class" (D14 judged against the CPU by its stated bound; the mixed line's moving cut judged within the
  class).
- **The thread limit of a fused kernel (found by unit ME; the class of the 2026-10-18 audit's F-2).** The
  policy checks the device's ceiling (1024 threads), which cannot see register pressure: on 7def736's
  kernels, in a plain process, case L's 81 operations compiled to 172 registers, 256 threads per block at
  most, and `threads = 512` (or 1024) died in CUDA's launch ("Grid dimensions CuDim3(0, 1, 1) are not
  positive", the occupancy rule's 0 blocks) on the task and bare routes alike (on the merged tree, after KR's
  rewrites, case L launches at 512 in a plain process, reviewer R3's lead R3-15; the weak-strong kernels and
  any fused kernel under `--check-bounds=yes` still meet the limit). `_cuda_check_fused_threads`
  (src/track/phase6d_track.jl) reads the compiled kernel's `maxthreads` before the launch and refuses by name
  with the kernel's maximum, its register count, the device's ceiling and a thread count that launches
  (`_refuse_fused_threads`); the weak-strong kernels the same way (`_cuda_check_kernel_threads`). Since the
  fix unit FX-SG (reviewer R3's lead R3-13) a PRE-FLIGHT (`_cuda_preflight!`) checks every kernel a call
  will launch -- every segment of a cut, every lifted strong beam, every wrapped one -- before the call's
  first launch, and a task checks every kernel of a turn plan when it builds the plan, before the turn's
  first segment runs (`_cuda_preflight_plan!`). Since the fix unit FX-SG2 (reviewer R3's second pass): a
  TrackingTask with task-level actions resolves and pre-flights the turn's plan BEFORE the actions run
  (`_tracking_turn_plan!`, R3b-2); a StrongStrongTask pre-flights every block plan of both lines before the
  turn's first launch (`_strong_strong_preflight_turn!`, R3b-1; the collisions' kernels are capped at their
  own maximum by F-2 and never refuse a count); the pre-flight walks a line through the launch's own walker
  (`_cuda_walk_elementwise`), and a lifted kind with no pre-flight method is refused by name (R3b-4). So a
  refusal leaves the beam and the turn as they were, except where a plan first appears later in a window
  (an action that changes which hooks are active, a recompile), which is pre-flighted at its build, before
  that turn's first segment. A passed check is remembered by the kernels' types and
  the policy. F-2 caps the strong-strong kernels (grid-strided partitions of one result) with a warning and
  a receipt; the tracking launch honours an explicit request or refuses it, never changes it. The suite's
  pin: test/suite/cuda.jl, "GPU fused launch: a thread count the line's kernel cannot launch with is refused
  by name before the launch, every segment checked".
- **Line keys of long lines.** `_line_key` (src/track/Track.jl) keys a tuple of more than 32 members and an
  array's values as a vector of keys: a 1024-member row's Float32 key meeting its Float64 key in one probe
  slot of the measured-line table (removed with the line rule, 2026-12-12) compiled Base's recursive tuple `isequal` over 1024 members for 279 s (the
  table's first build 372 s, every CPU-only class reader paying it; 143 s after the change). The row was
  then dropped (D14); the change stays, pinned by "A measured line's key holds no concrete tuple of more than
  32 members, ..." (test/suite/elements_tracking.jl, red on the old methods).
- **Validation.** `validation/gpu_line_segments_split.jl`, the probe of section 3.2 made the committed
  instrument of D13 (its header; `validation/README.md`, "GPU Line Segments: the CUDA Split Class"); the
  gate's CUDA arm runs it reduced (the FODO cell, 2 turns).
- **Gate:** full, CUDA active, as the plan step's row says.

## 6. Evidence

The probe scripts and their logs (unit SG's scratch, `/tmp/claude-octopus-plan8/SG/probe/` and its `out/`,
to be committed with the batch's record): `split_probe.jl` (the real `execute!` path with
`_cuda_launch_track_policy!` redefined to cut the tuple it receives; per turn, each segment launched with
`turns = 1` and the turn's context; the cells, the stage-0 cycle and case L) and `split_probe2.jl` (the same
on the lines of `split_common.jl`, the one source of the lines: the mixed line and the registry line),
`bytes_probe.jl` (the limit and the payload), `ptx_probe.jl` (the fused kernel's PTX), `narrow_probe.jl` (the
three-element lines, the BigFloat distances and the two A/B steps), `class_probe.jl` (every turn up to 20),
`large_probe.jl` (the 1024-operation fixture launched in segments) and `timing_probe.jl` (the cost per turn
and the compile); `mixed_cpu_check.jl` and `bigfloat_cpu_check.jl` checked on the CPU that a line stays
bounded for 20 turns and tracks in `BigFloat` before any GPU time was spent on it. Each prints one tagged
line per measurement (`SG-SPLIT`, `SG-BYTES`, `SG-PTX`, `SG-NARROW`, `SG-CLASS`, `SG-LARGE`, `SG-TIME`) and
writes a TOML table.

Phase 2 (implementation; unit SG's scratch `/tmp/claude-octopus-plan8/SG/p2/`, to be committed with the
batch's record beside the probes): `smoke_cpu.jl` and `smoke_gpu.jl` (every form, refusal and receipt on the
real routes), `d14_measure.jl` (the D14 row's measurement), `red_placements.jl` (the placement walk's count
tripwire red on a synthetic omission), `threads_red.jl` and `threads_neighbours.jl` (the thread limit, red on
the fused and weak-strong launches), and the cost probes of the measured-line table (`d14_cpu_cost.jl`,
`d14_cpu_split*.jl`, `d14_hash.jl`, `d14_fn.jl`, `d14_after.jl`, `d14_baseline.jl`), each with its log.

## 7. Open questions for the owner (recorded, not asked)

Each was taken by the coordinator as the engineering default proposed below, the owner to confirm at the
next interview (2026-12-08): Q1 D13 as stated; Q2 an operation larger than the budget refused by name; Q3
cut-by-name and sub-line cuts refused on a `StrongStrongTask` in this batch; Q4 `:auto` stays the plain
greedy fill, `SubLines` is the reuse route; Q5 no radicand spelled now, the item going to the next session's
triage of few-ulp divergences; Q6 `best` keeps a NOT JUDGED split variant in its ranking with a note.


- **Q1 The split class as D13 states it**: one bound per precision, judged at the probe's lines only and a
  diagnostic elsewhere. The alternative, a bound applied to every line, cannot be measured (a cut's
  difference is amplified by whatever follows it).
- **Q2 An operation larger than the budget.** A kept-whole sub-line (a misaligned girder) of some hundred
  thick members cannot launch, and D2 refuses it by name. Cutting inside it means tracking its frame's
  entrance and exit as operations of their own around its members, which the runtime has no op for today.
  Refuse (proposed), or build that op in a later batch?
- **Q3 Explicit cuts on a `StrongStrongTask`.** Its two lines share one policy; `SegmentCuts` by name would
  have to say which line each cut is on. Refused by name in this batch (D5); per-line cuts a later row if
  wanted.
- **Q4 `:auto` and compiles.** `:auto` fills greedily, so a machine-sized line compiles one kernel per
  segment, each of several hundred operations (the 1024-operation fixture's first `execute!` took 109 s in
  Float32 and 66 s in Float64, section 3.6), while `SubLines` reuses one kernel for equal cells. Should
  `:auto` prefer sub-line boundaries where the line has them (same count, more reuse), or stay the plain
  greedy fill the owner's wording names?
- **Q5 Spell the plain radicands?** `_patch_map` and `_rot_xz` form `(1 + pz)^2 - px px - py py` plainly,
  where the lattice drift spells it `_ps_radicand` (one fma) after the same kind of accident. Spelling them
  would make the measured mixed context bitwise across its cuts (section 3.2's A/B, with the roll's
  products also spelled), would not remove the solenoid-and-patch residual, and moves today's results of
  every patch and pole face on both backends by about an ulp per pass (the drift's change moved 8 % of
  particles by one ulp on the host). A rounding-class rewrite in unit KR's family; not done here.
- **Q6 `best` and a NOT JUDGED split.** Keep a segment variant whose results differ from the first only by
  the split's measured effect, off the class's point, in `best`'s ranking with a note (proposed), or exclude
  it as any non-matching variant is excluded? The coordinator's engineering default of 2026-12-08 (after
  reviewer R3's lead R3b-3), the owner to confirm: ranked with the note only while its size is within the
  split class's bound for its precision, taken as a guide; beyond it, excluded with its size and the bound.

## 8. Measuring execution policies: `measure_execution` and `best` (unit ME; owner decision 3 of 2026-12-05)

Unit ME's design, implemented in `src/tasks/ExecutionMeasurement.jl` and tested in `test/suite/task_selection.jl` (merged here from its report by the coordinator's word; M10, M12 and the last
item adjusted to D15 as wired by unit SG).

The owner's words: "A separate `measure_execution(task; variants, turns, repeats)` for any policy (GPU segments,
threads, blocks; CPU thread counts) reports compile time, time per turn with its spread, allocations and whether
each variant's results match the first, on copies (with a throwaway in-memory artifact), never from `execute!`;
`best(report; planned_turns)` ranks by compile time plus planned turns times time per turn."

- **M1 (tasks).** `TrackingTask` and `StrongStrongTask` are measured. Any other `AbstractTask` is refused by name
  ("measures a TrackingTask or a StrongStrongTask; got a <T>"), a non-task too. A wrong beam arity is refused with
  the task's own shape (one Beam or Phase6DRep for a TrackingTask; two Beams, `nothing` keeping a slot's default,
  for a strong-strong task).
- **M2 (beams).** The beams are the ones `execute!` would track for the same arguments, resolved by the SAME helper
  (`_with_default_beam`, `_with_strong_strong_beams` with `_refuse_strong_strong_pair`), so a missing default is
  refused in `execute!(task)`'s own text (tested equal), and a resolved attachment is held in flight and released
  as `execute!` holds it. A `TrackingTask` also takes a bare `Phase6DRep`.
- **M3 (variants).** A vector or tuple of policies, or of `"name" => policy` pairs (String or Symbol names). An
  unlabelled policy is named from its fields: `"cpu threads=4"`; `"cuda " * join("f=v" for every field of the
  launch configuration)` (read from `fieldnames(typeof(p.launch))`, so SG's `segments` field names segment variants
  apart with no edit), plus `device=` when given. Duplicate labels are refused naming both indices. The first variant
  is the reference.
- **M4 (admitted policies).** `CPUThreadsExecutionPolicy` and `CUDAExecutionPolicy` with any launch configuration,
  taken unchanged (SG's segments included). Refused by name before anything is copied or run: `nothing`/empty
  variants, a non-collection, a non-policy, `MultiProcessExecutionPolicy` (its copies would live in one process and
  a rank count is fixed by the launcher; the remedy names one launch per rank count), `PlaceholderPolicy` and any
  other policy type no task executes, a CUDA variant when CUDA is not functional. Each admitted variant is resolved
  by `execute!`'s own `_resolve_execution_policy` against a one-particle representation on its storage, so a launch
  the device refuses (threads 4096 > 1024) is refused before anything runs in `execute!`'s words, prefixed with the
  variant's index and label.
- **M5 (storage).** A variant whose backend differs from the caller's storage tracks copies MOVED to its storage
  (`storage_moved = true` in its row). Policies still never migrate storage in `execute!`; the caller's storage
  never moves. A CPU-vs-CUDA comparison in one report is therefore possible; it is not bitwise in general and
  `matches` says so unless a rule is given (M10).
- **M6 (what a copy is).** The task as its constructor would leave it, at the caller's turn: one rule per field in
  `_measure_copy_rules(T)` (`:variant`, `:artifact`, `:share`, `:deepcopy`, `:position`, `:fresh`, `:fresh_owner`);
  a field without a rule, a rule for no field, a rule of no kind are refused at the copy (internal error by name) and
  by the suite's coverage tripwire against `fieldnames(T)` (shown red on three synthetic omissions). Element specs,
  hooks, solvers, line boundaries, the sharing memo, contracts and diagnostics are deep-copied through ONE identity
  table per copy (an object reachable from two fields stays one object; the source lattices and the machine's
  lattices map to themselves, the task's artifact to the throwaway), because hook objects are mutable
  (`MomentObserver` buffers, `artifact_ref`) and live both in the line and in the hooks: a copy that shared them
  mutated the caller's observers (negative control, below). Caches, plans, loss records and owners, timings,
  phase-space-reset and particle-tune state and the guard are fresh (equal to a newly constructed task's, tested);
  the turn is the caller's in a Ref of the copy's own; the machine and source lattices are shared (read, never
  written). Knob references are by name (global table), rng ids are fixed at construction, so a deep copy keeps the
  physics and the streams.
- **M7 (the artifact).** When the task has one, the copy gets `RunArtifact(; storage = :memory, append = false,
  capacity, record_turn_modulation, machine_snapshot)` with the task's options: path-less (cannot be saved to the
  task's path by default), each call discarding the previous image, never on disk (tested: the caller's artifact
  file bytes and directory listing are unchanged, no lock file). A task with `append = true` is measured without
  loading its file. A task without an artifact gets none.
- **M8 (protocol and compile time).** Each variant first runs ONCE on its fresh copy (the first call:
  `first_call_seconds`, `jit_seconds` = `@timed`'s `compile_time + recompile_time`, the receipts into an audit of
  its own, the result every comparison reads). Then `repeats` rounds, each running every variant once on its
  already-compiled copy with fresh beam copies, the order rotated by one per round (ABC, BCA, CAB...). Every call
  runs `turns` turns from `start_turn = task.next_turn[]`; beam copies are built and results gathered OUTSIDE the
  timed window; a CUDA call synchronizes before the clock stops. `compile_seconds = first_call_seconds - median
  steady call` (as measured; may be slightly negative within noise; `best` clamps it at 0). Honesty in one process:
  a variant whose code an earlier variant already compiled pays only the task's own compile (`compile_runtime`, the
  plans), and its `jit_seconds` reads near zero, which shows it; cold costs are compared one fresh process per
  variant. Device code generation may not appear in `jit_seconds` (it is in `compile_seconds`).
- **M9 (time per turn and allocations).** `turn_seconds = (median, min, q25, q75, max)` of the steady calls divided
  by `turns` (linear-interpolated quartiles); the per-call fixed cost (artifact prepare, loss reconciliation) is
  included, as in a run of that length: the entry measured is `execute!`, the run's entry. `allocated_bytes` is the
  least host allocation over the steady calls (`@timed`'s bytes; device allocations are not counted). The steady
  calls run with no execution audit active (as an ordinary run); the caller's audit receives nothing (tested).
- **M10 (results).** Per beam and coordinate against the reference's first call: `bitwise` (`===` per element),
  `max_ulps` (largest |a-b| over pairs finite in both, in units of `eps(T(scale))`, scale = the reference
  coordinate's largest finite magnitude, `T` the coordinate type), `fraction_differing`, `nonfinite_mismatch`
  (finite in one, not the other). `matches` is `true` only when every coordinate is bitwise, unless `match_rule` is
  given: a function of one row answering a Bool (refused by name otherwise), applied to every row; this is the hook
  through which a caller supplies a rounding class. With no rule, a not-bitwise CUDA variant of a `TrackingTask` that differs from the reference only in `segments` is judged by the CUDA split class (D15): a match within its bound at its point, excluded beyond it, NOT JUDGED off the point: not a match, its size in the reason, ranked by `best` with the note. The reference always matches. `repeat_stable`
  (every steady call ended bitwise where the variant's first call did) is reported, not folded into `matches`.
- **M11 (the report).** `ExecutionMeasurement` (task kind, turns, repeats, start turn, particles per beam, eltype,
  match rule, rows, environment: Julia threads, load average before and after, CUDA device name) with a
  `text/plain` table; rows are `ExecutionVariantMeasurement` (label, policy, backend, storage_moved, resolved
  configuration entries, first-call receipts, timings, allocations, repeat_stable, comparison, matches,
  match_reason).
- **M12 (best).** `best(report; planned_turns)`, `planned_turns` an integer >= 1 (refused by name otherwise):
  score = `max(compile_seconds, 0) + planned_turns * turn_seconds.median`, lowest first; equal scores share a rank
  (competition ranking 1, 1, 3) in report order; a non-matching variant is excluded with its reason; a report where
  nothing matches (only constructible synthetically) is refused by name. Every ranked entry carries a `note`: empty, or the
  reason of a NOT JUDGED segment variant within the split class's bound taken as a guide
  (`judged_by = :split_class_not_judged`; D15, Q6), shown in the display. Returns `ExecutionRanking` with `ranked`,
  `excluded`, and the winner's `label` and `policy`.
- **M13 (never from execute!).** No `execute!` method, nor any other definition in `src/`, names
  `measure_execution`: the suite walks every `src/` file through the parser and finds the name only inside the
  methods of `measure_execution` and its export (shown red on two injected callers).
- **M14 (no schema entry).** `measure_execution`'s keywords configure a question, not a run, so they carry no
  `ConfigurationOptionMeta` entry; each is validated and refused by name (M4).
- **M15 (a failing call).** A call that fails on a copy (a launch the device rejects at run time, a refusal of
  execute! on the copy) stops the measurement with its own error, after an `@error` naming the variant's label
  and derived label; the copies are released; the caller's objects are untouched (tested with a TurnTable window
  refusal). Not "excluded with a reason": a failing reference would leave nothing to compare with, and a failure is
  louder as an error. Owner question 1 below.
- **At integration (unit SG).** `CUDALaunchConfig` carries `segments`, and the labels derived from the launch's
  fields name segment variants apart with no edit; the split class reaches the comparison through D15, not
  through a `match_rule`; the segment variants' test is test/suite/cuda.jl's "GPU line segments: measure_execution
  judges a segment variant by the split class (D15) ..." and the selection rule's is task_selection.jl's "Execution
  measurement: a CUDA variant differing from the reference only in its segments ...".

### 8.1 Amendments of fix unit FX-ME (2026-12-08, reviewer R2's leads)

These supersede the text of M8, M10, M11 and M13 above where they differ, and add M16 (the code is the
source of truth for the details: `src/tasks/ExecutionMeasurement.jl`).

- **M8, as landed.** Every call runs on a fresh copy of the task (no Green cache or other runtime state is
  carried from one call to the next, R2-2). The first call runs with no execution audit; the receipts come from
  one extra untimed call. The knob table is saved before the measurement and restored after every call and at
  the end, the error path included (M16). `compile_seconds` is the first call minus the median of like calls,
  the code the process generated for that variant; time per turn includes the per-run setup a run of that length
  pays.
- **M10, M11, as landed.** `repeat_stable` is replaced by `repeat_spread` (per beam and coordinate, the same
  metric as the comparison) and `judged_by` names the rule that judged a variant. When the reference does not
  repeat bitwise (float atomics on CUDA PIC and spectral routes), the default judgement is `:reference_spread`:
  a variant matches when every coordinate is within 4 times the reference's own run-to-run spread (the x4 rule
  of the rounding classes). Measured: on CUDA PIC the reference's own spread reaches 1960 ulps of scale, and a
  threads = 256 variant differing by 1956 matches instead of being excluded (R2-9).
- **M13, as landed.** The never-from-execute! check watches every function the file defines, bare or qualified
  (`Octopus.measure_execution`, the internal `_measure*`), shown red on four injections (R2-5).
- **M16 (global state, new).** The knob table is the one global state `execute!` writes that changes a later
  result; it is restored (R2-1: a ReferenceRamp stepping inside the measured window had left it moved, so a
  second call and the caller's own next `execute!` were refused). The walk of the other globals `execute!` writes
  (caches keyed by type or shape, `maxlog` warnings) found none that changes a result; a caller's hook that writes
  its own global state is not restored, and a `maxlog = 1` warning fired by a copy does not fire again for the
  caller (both documented, not measured further).
- **FX-ME2 (2026-12-08, reviewer R2's second pass).** The spread rule is symmetric: a variant matches when every
  coordinate is within 4 times the larger of the two runs' own spreads (`judged_by = :run_spread`, renamed from
  `:reference_spread`), so the verdict no longer depends on which variant is listed first (R2-11). A threads or
  blocks change beside a segments change goes to the split class, the geometry named in the reason (R2-12). A
  StrongStrongTask's `SegmentCuts` variant is refused before any variant runs, naming it (R2-13). The per-run
  setup inside the time per turn is stated in `best`'s docstring with its measured effect (case L on the CPU,
  53.8 ms per turn at turns = 1 against 42.8 at 25; R2-14, an owner question).
