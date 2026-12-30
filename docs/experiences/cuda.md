# GPU kernels and backend checks

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0667 -->
## `muladd` is a 1-ulp coin that refactoring flips

### A float atomic is deterministic within a block and not across blocks

The other half of the same investigation, and a different mechanism with a
similar smell. A CIC deposit written as `CUDA.@atomic charge[i, j] += w` is a
FLOAT atomic add, and float addition does not associate, so the order concurrent
threads land in is part of the answer. Measured on 64 particles over a 16x16
grid, 200 repetitions per geometry in one quiet process: `blocks=2` gave FOUR
distinct charge arrays, while `blocks=1` at 64, 128, 256 and 512 threads gave
ONE each -- the same one. Two thousand repetitions at `blocks=1` gave a single
profile.

So the ordering is repeatable while one block owns the contended cell, and stops
being repeatable the moment two blocks do.

But block count was NOT the lever in the case that prompted this. That route
deposits 64 particles at 256 threads, so it runs in one block, and one block had
just measured as deterministic. The lever is ALLOCATION LAYOUT: at that exact
geometry, 400 deposits across ten CUDA memory-pool states produced EXACTLY TWO
distinct charge arrays, 242 and 158 occurrences. Same launch shape, same input,
different addresses, two bit-identical answers.

That is why a standalone probe of such a kernel comes back "20 of 20 bit-exact"
and is believed: a quiet process reuses the same addresses every run, so it
draws the same profile every time. A late-suite process, whose pool has grown
and fragmented, hands the two arms different layouts and straddles. The probe
was not wrong about its own process; it was answering a question about a pool
state the suite never has.

Two things follow, and the second is the expensive one:

- **A launch geometry is part of a bitwise claim.** Anywhere a thread count is
  chosen by ambient configuration rather than fixed -- here
  `_cuda_pic_threads` returns 256 unless a task scope installs a config -- a
  bit-identity pin on an atomically-accumulated quantity is really a pin on
  that configuration too, whether or not it says so.
- **"Bit-exact standalone" is not evidence about the suite** unless the probe
  reproduces the suite's launch shape. Twenty repetitions of the wrong geometry
  is twenty repetitions of the wrong question.

The repair is usually not to make the deposit deterministic -- per-block
partials and an ordered reduction change every result to buy a reproducibility
the physics does not need -- but to derive the tolerance from the measured
spread and say WHY it is there. A tolerance with a mechanism behind it is a
different object from one fitted to the last failure.

### The device flips that coin for you, and only where there is a multiply

The GPU does not need a `muladd` in the source to contract. `acc += (zi - μ) *
(zi - μ)` in a CUDA kernel compiles to a single `fma.rn.f64` on NVPTX -- one
rounding -- while the identical Julia source on the host rounds twice, because
Julia's codegen does not contract by default. Nothing in the source says `fma`,
no `@fastmath` is present, and the two backends still disagree by 1 ulp on
inputs that sit on a rounding boundary. Twelve ledgered observations, three of
them chasing a process-state phantom, cost less than the one measurement that
settled it: emulate the fold on the host BOTH ways and see which reproduces
which backend, to the bit.

The tell is available before any measurement, and it is worth learning to read:
**a reduction that moves has a multiply feeding its accumulator; one that never
moves does not.** In the same family of folds, `acc += zi` (the mean, the
centroid) had never once wobbled across backends, while `acc += (zi-μ)*(zi-μ)`
(sigma, rms) wobbled repeatedly. That asymmetry was recorded as a puzzle for a
month; it was the answer.

So when a cross-backend bit-identity pin fails on ONE statistic and not its
neighbours, look at which of them contains a contractible multiply-add before
looking anywhere else. And when writing a fold that a device twin must match,
choose the contraction explicitly on BOTH sides -- `fma` on the host too -- so
the two agree by construction rather than by luck about codegen.


- `muladd(x, y, z)` is defined as "fuse if the compiler thinks it profitable",
  so which of two last bits a call site returns is a CODEGEN decision, not a
  property of the source. Splitting `_slice_transverse_moments`'s finalize into
  its own function so a batched caller could share it -- same source text, same
  input bits, verified by dumping the raw shifted sums -- flipped
  `_shifted_second_moment` from fused to unfused and moved a coupled collide's
  coordinates by 1 ulp (2026-09-04). Uncoupled was unaffected: ten accumulators
  fit where fourteen did not, which is how a register-pressure decision reaches
  a physics result.
- The fix is to spell the choice out. `fma` where fusion is what the tree
  already does -- measured first, 400 of 400 sampled shifted moments came back
  fused -- so the arithmetic is pinned instead of left to the inliner. Both
  backends have the instruction.
- The general shape: a bit-identity posture and `muladd` are in tension. Every
  remaining `muladd` is a coin that any refactor touching its caller can flip,
  and the tree's recorded near-identity wobbles have this shape. When a
  bit-identity pin fails after a pure code MOVE, suspect this before suspecting
  the move was not pure.
- Diagnosis order that worked, and would have worked faster taken first:
  compare the pre-change tree at the SAME commit (a stale worktree from earlier
  in the session sent the first comparison chasing an unrelated campaign's
  changes), then bisect by dumping the intermediate the two paths share -- the
  raw sums matched, which localised the flip to the finalize in one step.

### An `@simd` sum rounds by the process's flags: a stored coordinate digest is not portable

API migration stage 3 (2026-12-02) pinned seven legacy `Beam` spellings by the
SHA-256 of their coordinates, taken in a plain `julia` process, and its first
`Pkg.test` run missed all seven. The draw standardizes each coordinate with
`sum(values) / N` and `sum(abs2, values) / N`, and Base's `sum` is an `@simd`
loop over `@inbounds` reads: without `--check-bounds=yes` LLVM vectorizes it and
reassociates the sum; with it (Pkg.test's setting, so the suite's and CI's) the
bounds checks keep the loop in order. Measured on the unchanged tree (a
`git archive` copy of `ae2c764`, one host, two processes): 7 of 7 beam digests
differed between the two settings, while 7 of 7 compiled radiation-element pins,
formed from stored numbers with no reduction, did not. A vectorized sum also
reassociates at the CPU's vector width, so a digest taken without bounds checks
is a property of the machine as well (inferred, not measured). Pin a coordinate
set against an in-process recomputation instead -- the beam against its own
standardized draw put through the reference formula (`_ei_expected_beam` in
`test/suite/emittance_interface.jl`) -- and leave the identity across trees to a
comparison that runs both trees in one setting (the stage-0 preservation
instrument). (2026-12-08, plan step 8: the same mechanism across processes: a profiling driver under the gate's `--check-bounds=yes` recomputed a harness child's `sum(values) / n` and demanded bit-for-bit equality; it had held by accident until the batch moved the values, then the gate went red twice; a reduction compared across processes is held to its rounding, here 8 eps.)

<!-- L1712 -->
## A conversion defined on a type is not reached through a container that has none

The turn-modulation design named one untested step: that the CUDA launch
applies the wrapper's device conversion through the fused tuple. Tested, it
did, for a wrapper placed directly in the tuple. One level down, inside
`MisalignedElement`, `RefTilted` or `CompositeLine`, the same wrapper reached
the launch unconverted and the kernel refused it with "passing non-bitstype
argument ... .rule is of type TurnTable", a field named three levels deep.
`Adapt` descends a tuple element-wise, but for a struct it does not know its
`adapt_structure` is the identity, so the recursion stops at the first
container without a method and never sees what is inside.

The rule: when adding a device conversion for a type, enumerate every
container that can hold the type, give each a descending method, and test
the nested placement, not only the flat one. A probe that passes on the flat
tuple has tested the recursion into tuples, which Adapt already owned, and
nothing about the containers the code actually builds.

The same descent fixed a defect nobody was looking for: on the base tree a
recording aperture inside a kept-whole `BeamLine` never launched on CUDA, its
device record reaching the kernel unconverted through the same identity
default (the base-tree run is described in
`history/turn_modulation_stage1_2026_10_12.md`, section 3; the regression
test is the neighbour probe in "Turn modulation: CPU/CUDA identity and the
device conversion"). A conversion added for one type is owed to every type
the container can hold.

<!-- L1996 -->
## A validation script CI cannot run must be run by the gate's CUDA arm or it rots

Three committed scripts died on the 2026-08-18 retirement of the standalone
`MomentObserver(path)` writer and nothing executing noticed for two months:
`validation/moment_observer_backend_consistency.jl` (A-4, the README still
presents it as live; the check it wraps passes through the current
constructor), `profiling/benchmark_strong_strong_pic.jl` (F-200) and
`validation/coherent_beam_beam_modes.jl` (F-236, the "community-standard
physics acceptance test"). CI has no GPU and the gate's heavyweight sections
do not include them. A constructor's acceptance change has a blast radius
across `validation/` and `profiling/` (invariant 2), and a script only the
GPU machine can run belongs in that machine's gate.

<!-- L2070 -->
## A tie decided by a rounding residual is decided by the backend

`_pic_align_grid_origins` chose a half-cell offset by the sign of a fractional
separation that the slice-pair cache's expansion put exactly on zero for every
`k = 2 (mod 5)`; the device's fused `x + px s` and the host's two roundings
fell on opposite sides and the `:standard` kernel solved on grids a whole cell
apart (F-3, 7.8e-3 CPU/CUDA, 1e-2 run to run). Fix I's fusion rule (match the
device's arithmetic) would have kept the knife edge for atomic-order noise;
unit Q resolved the tie by rule inside a band whose two bounds were measured
(noise below 1e-10 cells, the nearest non-tie residual 0.2) and left every
non-tie input bit-identical. A decision that physics does not care about must
still be the same on every backend and every run, and a sign test on a
representable boundary never is.

<!-- L2084 -->
## The suite compiles kernels with bounds checks on, so it measures a stricter ceiling

The fix batch's launch-site tripwire passed in every plain process (the
unit's census, the stage runner) and failed on the first full gate:
`_cuda_gaussian_build_moments_kernel!` compiles to 56 and 64 registers
(uncoupled, coupled) and launches 1024 threads in a production process, but
`Pkg.test` runs the test process with `--check-bounds=yes`, `@inbounds` is
void there, and the same kernel compiles to 66 and 76 registers with ceilings
of 896 and 768, so a legal `threads = 1024` failed the raw launch on the gate
and nowhere else. A device property measured in a plain process is not the
property the suite asserts; measure it inside the suite (the tripwire's device
half does), and treat the bounds-checked ceiling as the one to fit under, since
a kernel that fits there fits without. The remedy was the same cap the batch
already had.

<!-- L2134 -->
## A script that only a GPU can run is run by nobody until the gate runs it

CI has no GPU; three committed validation scripts died on a constructor retirement
and stayed dead for two months because nothing executing ever loaded them (A-4,
F-200, F-236). The class fix is a suite testset that DERIVES the CUDA-capable
scripts from the refusals in their own code, requires each to declare its reduced
size and verdict token in one machine-readable header line, runs them in
subprocesses with the gate's own flags when the process has a device (18 scripts,
370 s, four at a time), and records a visible skip naming them when it has none.
Both directions are tripwires: a new CUDA script cannot join unrun, and a stale
declaration fails as stale. A list of scripts in a README is not a gate.

<!-- L2299 -->
## A bitwise cross-backend agreement is only as explained as its last accident

The straight drift was bitwise across CPU and CUDA at L = 0.5, and its class text said
why: scaling by a power of two is exact. It was also bitwise because the device happened
not to contract `(1 + pz)^2` into the radicand's first subtraction in that kernel --
unmeasured, and gone the moment the F-167 guard changed the kernel around it (gate b3b2
of batch 3b: one ulp in x for 52 of 478 recorded losses, 1165 of 20000 particles through
one drift; a standalone kernel of the same plain shape contracts it on either tree).
Which product the device fuses is the compiler's choice in the surrounding kernel, so an
agreement that must hold is spelled on both sides: `_ps_radicand` is one `fma`, as
`_pt2_fused` already was, and the aperture-identity test rests on construction, not
luck. When a test asserts bitwise agreement across backends, name every operation whose
rounding it depends on and spell each one the compiler cannot change.

<!-- L3548 -->
## A check whose coverage is "what this process has done" shrinks when its file runs alone

The CUDA raw-launch ceiling check measured "every pinned raw kernel this process has compiled":
40 of 41 at the end of the sequential suite, 34 of 41 inside `legacy.jl`'s worker in every stage 1
gate, 24 of 41 once the stage 2 peel ran `cuda.jl` alone in a worker. Green in every form; the
parallel gate had quietly stopped measuring ten kernels, and one kernel no gate had ever measured.
Only the comparison of a sequential and a parallel log of one tree showed it (112 assertions
against 96, record [`history/parallel_gate_stage2_2026_12_05.md`](../history/parallel_gate_stage2_2026_12_05.md),
section 4). **Why:** a check that enumerates what the process happens to hold (compiled kernels,
registered ids, cached plans) inherits its coverage from the order. **How to apply:** such a check
produces what it checks (here, nine routes that compile every pinned kernel) and requires all of
it, naming what is missing; and every regrouping of a suite gets one comparison of the two forms'
logs, row by row, before its gate counts.

<!-- L3598 -->
## A bitwise before/after on a CUDA route needs the same tree run twice first

Units A1 and A2 were asked to show their CUDA refactors bitwise neutral. The CUDA PIC and spectral
deposits accumulate with atomics, so two runs of the UNCHANGED tree already differ (up to 9e-14 in
coordinates); a before/after diff read on its own reported "differences" the refactor did not cause.
What worked: pin structurally the values the change could alter (the deposit codes' Int32 values),
compare each coordinate within a stated multiple of the run-to-run floor each tree measures, and show
the comparison's sensitivity (CIC against TSC differs by 5.4e-3, 10^10 times the bound); for a
host-side refactor, compare the host values at the call sites instead (A2's 180 mesh calls, none
different). **How to apply:** before promising bitwise on a device route, read the file's
reproducibility note and measure two runs of the unchanged tree.

<!-- L3782 -->
## A bitwise claim names its precisions

Two headers said a one-rank multi-process slice-aligned collide is the in-process one bit for bit; the
pin ran Float64 only. On Float32 beams both differ at 2e-7 to 3e-7 (plan step 5b, item (e)): one route
rounds to the storage type after each pair, the other holds the working type. **How to apply:** a
bitwise claim states the precisions it was measured in, and its pin runs every precision the API
accepts.

<!-- L3877 -->
## Removing an untaken branch is not arithmetic-neutral on the device

Plan step 7 (a) (2026-12-07, record [`history/thick_magnets_sad_fringe_2026_12_07.md`](../history/thick_magnets_sad_fringe_2026_12_07.md))
moved `LatticeMagnet`'s `b0 == 0` test from run time to the type, so a straight magnet's kernel no longer
compiled the bend arm it never took. The CPU stayed bitwise on every case; 47 of 132 CUDA fingerprint arrays
moved by up to 46.5 ulps of scale, deterministically, including magnets that take the same arm on both trees.
The untaken branch had been a block boundary that kept the drift's `x + px/ps0 L` as two roundings on the
device; without it the device fused them. Spelling that one rounding (`_mul_rn`, `llvm.nvvm.mul.rn` on the
device) restored the arrays named, the review found more (an order-4 straight-frame bend body, 61 ulps), and
the set stayed open because the device contracts across the whole kernel. What closed it was construction,
not search: a bend now runs the base's body step verbatim, so its kernel is the recorded one, and only the
straight path, whose speed-up was the point, is new code with its rounding spelled; even so one large fused
kernel (81 elements) moved at 1e-14 relative. **How to apply:** a "bitwise on every existing result" claim for a
control-flow change is a CUDA measurement with a fingerprint over every route, never an argument from the
source; where the result must not move, keep the code the base compiled and change only the path the change
is for, and state any residual a large kernel still shows. (2026-12-08, plan step 8: the bends no longer run the base's body verbatim; unit KR's face rewrites and the abort fixes moved the faced magnets deliberately, toward the exact result, the fingerprint re-recorded with every move.)

<!-- L4007 -->
## A refusal after the first launch is a mutation

The thread-limit refusal fired per kernel: earlier kernels of the turn had moved the beam before a later one was
refused (R3-13), on a strong-strong turn the collision had run (R3b-1), and a tracking task's turn actions ran
before the check, so a retry applied them twice (R3b-2). A printed remedy was refused by the very route that
printed it (R3-6, R1b-1). **How to apply:** check every kernel a turn will launch, and every action it will
run, before the first one runs ("Validate before you mutate"), through the walker the launch itself uses; and
build every remedy a refusal prints, as printed, and run it through the same check on the same route in the test.

<!-- L4243 -->
## A fused kernel's registers are its heaviest member's, so a per-element cost is a per-segment cost

Units DK and WB measured their rewrites per body step on the CPU (x1.5 to x2). The review measured whole lattices per
turn: on CUDA a fused line is one kernel whose register count is the maximum over its members, and both rewrites raised
it past an occupancy step (the drift-kick DBA ring Float64 162 -> 255 registers, the hardware's maximum, with spills;
Float32 111 -> 133), slowing every element of the segment: the `:exact` DBA ring x1.14 / x1.71 (Float64 / Float32), the
drift-kick ring x1.50 / x3.11, the MAD-X-translated cell x1.26 / x2.33, against x1.06 to x1.34 on the CPU (review lead
R1-7). **How to apply:** the cost of a kernel change is measured per turn on a whole lattice on both backends, both
precisions, with the fused kernel's `ptxas -v` registers and stack frame before and after; a per-element micro-benchmark
does not bound it.

<!-- L4591 -->
## A check that reads a CUDA quantity needs a run without CUDA before the push

Unit F2's declared-bounds tripwire held each cause's CPU-against-CUDA bound to twice the rule computed from the suite's
own CPU-against-CUDA readings. Every run of the session, the units' and the gate's, had CUDA active; CI's runners have
none, so the readings were absent, the rule 0, and the assertion `32768 <= 0` turned CI run 528 red and stopped both
rounding files there (13 later testset units unrun). The local gate is green on the CUDA path only, CI on the CPU path
only: a new testset that reads a CUDA result is covered by neither until both have run. **How to apply:** when a session
adds or changes a check whose inputs come from the CUDA arm, run its suite file whole with `CUDA_VISIBLE_DEVICES=`
(CUDA.functional() false, as on CI) before the push, and give the check a named, visible skip where its reading cannot
exist, never a comparison against an empty reading.

<!-- L5041 -->
## A sign guard can change rounding on valid particles

A negative-energy check in the [same stage](../history/turn_values_stage5_2026_12_22.md#preservation)
changed 127 repeatable CUDA keys on valid inputs. The guard reused
a product that also enters the longitudinal conversion. Comparing
the momentum variable directly with the negative reciprocal of the
reference speed restored every key. Measure both the refusal and the
unchanged non-triggering cases on the device.

<!-- L5429 -->
## A device view can have a different call interface (2026-12-28)

A [wrapped strong beam](../history/audit_correctness_2026_12_28.md#cuda-adaptation)
became a view with a luminosity method after host validation. Running
the host constructor again rejected the device argument before launch.
Test both parts of the rule. Adapt a valid line through both conversions
and require its device argument to be isbits. Hand the same views to
the public host constructor and require a refusal.
