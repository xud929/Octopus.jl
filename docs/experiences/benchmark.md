# Measurements and controls

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0079 -->
## Measure before designing, and record the negatives

- Price conversion at the actual call boundary. On a 300-entry line,
  passing the original tuple to the occupancy query converted it again
  even with a warm occupancy cache. An indexed walk and a query on the
  ready argument cut preparation from 14,960,192 to 262,184 B without
  retaining a beam or loss record across windows. Test whole-tuple
  extensions on both Adapt entry points. An outer Octopus wrapper can
  hide the operation that makes a tuple method applicable.
  [CUDA setup, 2026-12-29](../history/audit_cuda_device_2026_12_29.md#3-short-cuda-windows-and-host-setup).
- Bracket the profiler with ordinary windows. Tracing a million-particle
  PIC run left device activity near 42 ms per turn but increased the
  observed span from about 86 to 148 ms. Even a device-only trace added
  gaps. In a separate experiment, removing all reported spills from a
  repeated patch changed its numerical fingerprint with little change
  in turn time. Compare complete calls and both endpoints before acting
  on one hardware metric.
  [CUDA measurements, 2026-12-29](../history/audit_cuda_device_2026_12_29.md#4-float32-pic-on-float64-beams).
- Check the source actually loaded, including absolute and relative
  paths and a preloaded package. Git run in a source directory can
  report a clean nonexistent subdirectory or the commit enclosing an
  untracked export. Verify the entry file is tracked before using HEAD.
  [Survey correction, 2026-12-29](../history/audit_cuda_device_2026_12_29.md#survey-provenance-correction).
- The F16 velocity-slip closure shipped only on its third design; the first
  two were plausible and measurably wrong, and both dead ends are recorded in
  the theory note so nobody rediscovers them (arc_survey_and_velocity_slip.md §4).
- The `tune()` "physics discrepancy" was an FFT interpolation bias growing as
  1/ν — instrument error masquerading as physics until measured down.
- Node-solve caching / the ~1e-4 interpolation floor closed NEGATIVE twice: it
  introduces more error than it removes. Standing decision; reopen only with
  new evidence.
- The CPU-threading campaign mis-attributed its ceiling twice before measuring
  it (CPU-time inflation was GC threads, a red herring; the wall ceiling is
  memory bandwidth, established by three independent tests including a
  cache-resident positive control).
- The curved-magnet-vs-patches question (2026-08-16) split exactly along
  measurement lines: free-space patches stall at the field-free wedge
  aggregate; the pole-face wedge maps converge like 1/N to the Ψ₂ floor. The
  wrong construction's stall value is pinned in the suite as a negative
  control.
- The machine-description design (2026-11-24, `design/machine_description.md`)
  was about to specify a TOML emitter of its own because the standard
  library's printer "is basic", a claim made in conversation and never
  measured. A ten-line probe run before the note showed `TOML.print` takes
  `sorted`, `by` and `inline_tables` keywords and prints shortest round-trip
  floats, so the emitter is a thin wrapper choosing the inline set and the
  key order; the same probe confirmed the parser handles mixed arrays, nested
  inline tables and quoted dotted keys. The probe cost less than the paragraph
  it replaced; a library's limits are measured, not remembered.

<!-- L0373 -->
## Measure the machine you are on, and only that

- A rank-scaling table came out non-monotonic with a peak at sixteen ranks,
  which the owner spotted as suspicious because the beam had fifteen slices.
  It was two artifacts and one real effect. The first table bound each rank to
  a core, which confines all of that rank's threads there, so every cell with
  more than one thread per rank was oversubscribed and the numbers described
  the binding flag. The second ran two repeats on a box that was not idle --
  and one of the runs was contaminated by a test suite this session started
  itself while the sweep was going. At five repeats the run-to-run spread was
  176% at sixteen ranks and 1760% at sixty-four, which is the real effect:
  1874 synchronisation points per collide amplify any one rank's jitter
  (2026-09-04).
- So: vary one axis at a time, check the load average at each launch and
  record it, use enough repeats to see the spread rather than a point, and do
  not run anything else on the box -- including this project's own suite --
  while measuring. A spread column would have caught all three sooner than a
  median column did.
- An A/B run names the tree each arm loaded. The first measurement of the
  spectral luminosity fold change reported "bit-identical at every size", and
  it was pre against pre: a `cd` into the pre-change worktree earlier in the
  same shell command made the post arm's `--project=.` resolve to the worktree
  as well (2026-09-04). What caught it was not the numbers but a synthetic
  check that the two associations must differ on random data of the same
  shape. Print `pathof(Octopus)` from both arms, run each arm from its own
  directory in its own command, and distrust a null result that a synthetic
  model says cannot be null.

<!-- L0986 -->
## Keep a structural fix that measures flat, and say that it measured flat

Two changes in this campaign were correct and bought nothing: one migration
exchange instead of two per direction (4,096 messages to 2,048, 15.11 -> 14.80
ms, noise), and an owner deal that actually rotates (solve spread 2.9x -> 1.33x,
wall 41.2 against 39.5, noise). Both stayed in -- fewer messages and an even
deal are right on a machine where those terms bind, and neither costs
complexity worth removing.

What must not happen is the write-up quietly inheriting the motivation as a
result. The commit message and the design note say the change is in and the
clock did not move, and they say what that REFUTES: the migration is not
latency-bound, and the solve imbalance was not the binding one. A flat
measurement on a change you believed in is the most informative kind, and it
is the one most easily lost.

<!-- L1058 -->
## Benchmark the entry the RUN uses, not the one that is convenient

`collide!(solver, b1, b2, backend)` and a `StrongStrongTask` do not run the
same thing. The task holds the collide's scratch, migration and pool refs in
its runtime cache across turns; the bare entry defaults them to fresh `Ref`s,
so every call rebuilds every buffer the collide owns. Step 4g's rank scan used
the bare entry and measured buffer construction as physics -- harmless at low
rank counts, where the collide's own work dominates, and decisive at high ones,
where each rank's share is small: 209 ms at sixty-four ranks against 40.8 ms
for the identical collide with the refs a task holds. A whole conclusion ("the
curve turns up past thirty-two ranks") rested on it, was written into two
documents and pushed, and had to be withdrawn.

Two habits fall out. Benchmark through the entry the run actually uses, or pass
the persistent refs explicitly and say in the harness that you did. And when a
scaling curve turns UP, suspect the harness before the design: the per-call
overheads that are invisible at one rank are exactly the ones that dominate at
sixty-four.

<!-- L1077 -->
## Interleave the arms of an A/B, do not run all of A then all of B

The same campaign measured its two loops by running the whole rank ladder for
one and then the whole ladder for the other, on a box carrying other work. The
arms then differ by the box's mood as much as by the code, and best-of-five
does not save you: the 16-rank comparison came out "batched wins by 26%" that
way and "dataflow wins by 25%" when the two were interleaved in ONE process,
alternating rep by rep. Interleaving costs nothing and removes the confound;
the spread between an arm's own reps (54.8 best against 123.2 median, in the
contended run) is the tell that the numbers are not yet about the code.

Placement is a second confound of the same kind, and interleaving does not
remove it. The derived-scale campaign's per-turn A/B (2026-11-28,
`history/strong_beam_derived_scales_2026_11_28.md`, addendum 6) ran the
weak-strong production point at 16 threads ABAB on the idle two-socket box and
read a 20% win for the arm that had changed nothing per turn: 0.19-0.20
against 0.15-0.16 s/turn, twice. The CPU-seconds per turn were equal within a
few percent and the utilisation column was not (75% against 94%): the OS had
placed the arms' threads differently across the sockets, a per-process coin
that fell the same way in both pairs. Bound to one NUMA node (`numactl
--cpunodebind=0 --membind=0`, both arms) the arms sat within 2% of each
other, inside one arm's own spread. So: pin both arms of a threaded A/B to
the same cores and memory, and read equal CPU time at unequal wall time as
placement before reading it as code.

<!-- L2235 -->
## A performance fix is proven bitwise before it is timed

The fused CPU moment row (F-78) and the host-side counter draw of a CUDA beam (F-189) were
pinned equal to the folds they replaced -- sixteen committed `/moments` fixtures
byte-identical, every CPU beam bit unmoved, a CUDA beam now the CPU beam of the same seed
bit for bit -- before any timing was quoted, and the timings (15.6x on the row at N = 1e5)
are ratios against baselines measured in the same process under the same load (43 to 48
on the shared box). A speed-up whose output moved is a different computation; one proven
identical first can be timed with a plain number.

<!-- L2255 -->
## A cost pin is a neighbour of every path it measures

Batch 3's first two-arm gate was red in both arms at one assertion: the 2026-10-16 cost pin
that holds every once-per-execute! walk under 256 bytes measured 352 for
`prepare_line_observers!`, because unit G's repeated-observer refusal counted a line's
placements inside that walk with a vector and an `IdDict`. The unit had run eight new
testsets and ten neighbours green; the pin's testset was not among them, because nothing
in the walk's name or file points at it. The fix moved the count to the once-per-compile
path, where the hook entries are already resolved. The rule: a change to a function that
a cost or allocation pin measures re-runs that pin before the gate, and the pins are found
by grepping `test/` for the function's name, not by reading the function's file.

Again on 2026-12-06 (plan step 4, record [`history/hygiene_batch_2026_12_06.md`](../history/hygiene_batch_2026_12_06.md),
section 5): the review's fix R2-4 made `count_live` reduce on the device, and the first full gate was
red in `beam_core.jl` at a spy's POSITIVE CONTROL, which proved the host-copy spy active by expecting
`count_dead(device)` to hit it. The fix's own tests and the five neighbouring testsets the integrator
ran were green; the grep of `test/` for `count_dead`, the rule above, was not run. A positive control
names a path, and a fix that removes the path removes the control.

<!-- L2771 -->
## An allocation equality between two runtime shapes is not a cost pin

Unit U6 of the same batch cached the accelerating-cavity flag at task
construction (the 416 bytes per `execute!` of audit item C-3) and first pinned
the fix as "a single-turn `execute!` allocates the same on the tuple and the
lattice spelling". It did not (17520 against 17488 bytes): a `TrackingTask`
built from a `Lattice` compiles the whole line as one runtime and the tuple
spelling compiles the elements one by one, two shapes whose per-call
bookkeeping differs by one small object for reasons unrelated to the walk the
fix removed. A cost pin must measure the quantity the fix changed on one
shape (here: the executor's text names the field and no per-call survey; the
before/after bytes of one spelling in the record), not the equality of two
shapes that were never promised equal.

<!-- L3562 -->
## `@allocated` reads the whole process, so a pin reads the least of several measurements

On Julia 1.12 `@allocated` is a process-wide counter: an allocation-free loop read 1.5 MB while
another thread allocated (measured 2026-12-06). A CUDA luminosity pin (`< 200_000` bytes per
call) read 3.58 MB once in the stage 2 batch's repeat gate, in a worker that passed it on the same
tree twice and in 151 earlier gate logs: a collection's finalizers or another task landed in the
window. **How to apply:** an allocation pin takes the least of a few readings (the defect it names,
a per-call copy, is in every reading; background noise is not), and a pin's red reading is
reproduced before it is believed; repeat runs exist to find exactly this.

<!-- L3853 -->
## A study's baseline names its cache setting, or the comparison measures the cache

The 2026-11-05 node assessment's "+14 to +22 % node penalty" compared a slice-pair baseline that ran
with the Green cache (hard-coded in the harness then) against node arms without it; plan step 6's study
(unit QC) found the cache solves on cells 1.35x the requested size, and uncached, node equals slice pair
at every point. **How to apply:** a comparison's arms record every solver setting that differs between
them, read back off the solver (the harness's meta row does so now), and an arm whose configuration a
default changed later is re-run before it is compared.

<!-- L3998 -->
## A measurement that runs a task restores what the task writes outside it

`measure_execution` ran each variant on copies and told the caller "untouched", but a ReferenceRamp inside the
window moved the global knob table, so the second variant and the caller's own next `execute!` were refused
(reviewer lead R2-1); the timed repeats also reused a copy carrying its Green cache (R2-2). **How to apply:** a
function that runs a task on the caller's behalf walks every global the task writes (knobs, registries, id
counters, caches, warn-once state), restores what changes a later result, on the error path too, and runs each
timed call on a fresh copy.

<!-- L5171 -->
## Time a mixed-precision idea on the real kernel, at the real size

BBSCL computes in single precision on double coordinates, and the plan was to
do the same. On the real PIC kick at 10 million particles it gained nothing
([record](../history/float32_solver_on_float64_beams_2026_12_24.md)). The kernel waited for particles scattered through memory,
not for arithmetic. Ordering them by slice gave 3.4 times, and Float32 on top
of that 3 times more. Measure what a kernel waits for before choosing how it
computes, and do it at the size that motivated the question. At one million
particles the same kernel showed a different ratio.

<!-- L5230 -->
## A clean heartbeat verdict still needs its timing spread (2026-12-26)

In the [two-node Perlmutter run](../history/perlmutter_heartbeat_2026_12_26.md)
the watcher refreshed once in each enabled run. The median turn time
rose 6.62% while the disabled runs spanned 24.20% of their median.
The harness accepted that ratio. Report both numbers and the number of
refreshes when deciding whether the evidence supports a default change.

<!-- L5238 -->
## Preserve the solver revision in a hardware comparison (2026-12-26)

The [A100 repeat](../history/perlmutter_a100_2026_12_26.md) kept the
original Float64 PIC baseline by exporting the old solver. Matching
precision CUDA ordering had since sped up that baseline on the RTX.
The timing driver keeps Float64 beams while the kick probe changes
both beams and solver. Each result needs its own precision labels.

<!-- L5278 -->
## Replay what the diagnostic consumed (2026-12-26)

The [repeatability controls](../history/audit_numerical_2026_12_27.md#diagnostic-reproducibility)
recovered every recorded CPU mesh mean in lock order. The same
contributions sorted into a common order gave a repeatable mean.
On CUDA, a fixed reduction order reproduced both moment discrepancies
because the coordinates had already moved. Capture the input at the
turn of the discrepancy. A final snapshot cannot recover an earlier
maximum.

<!-- L5391 -->
## A GPU census at launch covers only that instant (2026-12-28)

The [closure gate](https://github.com/xud929/Octopus.jl/commit/d21f202e2c165abb7de51af359022748bef2d565)
hit the 1,800 s tracking watchdog on a shared host. A retry on the same
tree finished that script in 1,605.6 s after both the worker count and
CPU placement changed. The initial GPU process list cannot establish
whether another job used the GPU later. Record host load, CPU affinity
and GPU processes during the timed interval before attributing a timeout.
