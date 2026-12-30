# MPI ranks, collectives and schedules

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0413 -->
## When a quantity acquires a global twin, rename both

- A slice's member count became two numbers under sharding -- how many this
  rank holds, and how many the slice has -- and one name was left doing both
  jobs. The loops kept the global one and ran off the end of a local list;
  with `@inbounds` that is a segmentation fault (2026-09-04, step 4a). It
  survived a green full gate, because at one rank the two counts are equal and
  the gate is a single process, and it survived the divided probe too, because
  that probe's slices were below the size at which the reduction switches to
  its chunked branch. It appeared only when a divided run met a slice big
  enough to chunk.
- Two habits follow. Name both quantities so a use has to choose, rather than
  leaving the old name to mean whichever the reader assumes. And when a change
  only manifests above a size threshold, the probe has to cross that threshold
  -- a divided run at a size the code takes a different path for is a
  different test.
- Third instance (2026-09-05, step 4c): PIC's per-macroparticle kick scale
  divided by `length(beam.rep)`, which had always been the beam and became
  the shard. Every kick scaled by the rank count -- 1.9x at two ranks, 3.5x
  at four -- and the luminosity series drifted with it, while every mesh,
  every deposit and every slice weight was already the beam's. Before
  dividing anything, grep the solver for every `length(` of a beam or a
  slice and decide each one: a denominator is the beam's, a loop bound is
  the shard's.
- The instrument can have the same defect: the first divided-collide arms of
  the launcher check called `collide!` OUTSIDE the policy scope, where the
  collide sees a communicator of one and collides the shard alone as if it
  were the beam, and their luminosity fell as 1/P^2. The 3c lesson -- a
  collective outside its scope is a silent no-op -- applies to test fixtures
  as much as to `execute!`.
- A NaN is not a signal across ranks (2026-09-05, from the 4c review, then
  reproduced): `MPI_MIN`/`MPI_MAX` with a NaN input hand different ranks
  different answers -- the rank holding the NaN got it back, its peer got the
  finite value -- so a rank that decides whether to throw from an exchanged
  bound leaves its peers blocked at the next collective. Take the verdict on
  local data, agree it as an integer count, throw on every rank, and only
  then consume the exchanged bounds.
- Two ranks printing at the same moment merge mid-line in the launcher's
  stdout (2026-09-05: `MPI-PICVAR MPI-PICVARLUM node 1 ...`), and a
  `println` of several arguments is several writes. A line a parent will
  parse is built whole and written once; lines that every rank prints go out
  one rank at a time with a barrier between, inside the policy scope where
  the barrier is a collective.
- A buffer that a divided run rebuilds per call is the first thing to look
  at when a run is slow before it is warm (2026-09-05, step 4e). The
  slice-aligned PIC collide allocated 0.149 GiB per rank per collide and its
  first two collides ran 2-4x the later ones; the heap was the whole of it.
  An allocation profile named three sites in one run -- the one-rank
  passthrough copying every send, the virtual positions rebuilt per pair, the
  migration rebuilding its scratch -- and pooling all three took the collide
  to 0.004-0.011 GiB and removed the warm-up entirely. It also removed a
  2x performance gap that had been attributed to the SCHEDULE: with the
  garbage gone the two loops came within 10% of each other where one had
  looked twice as slow. Measure allocation before drawing a conclusion about
  a schedule.
- An origin is a moving particle (2026-09-05, step 4d). The `:sigma` mesh
  estimator is shifted about a slice's first member, and the per-pair path
  reads that member at each pair -- already kicked by the pairs before it.
  The slice-aligned collide's first cut exchanged the origins once at the
  collide's start and was off by 4e-4 at one rank while thirteen other arms
  were bit for bit; the one-rank pin found it in one run, and the origins
  now travel before every batch. Any value a divided path hoists out of a
  loop must be checked against WHEN the undivided path reads it.
- A cache of buffers typed `Vector` (abstract) made the seam's all-sum 40x
  slower than the MPI calls inside it (2026-09-05, step 4c performance
  phase): the rank-ordered fold dispatched per element, 42 ms per 512 KB
  plane against 0.09 ms of MPI, and the divided PIC collide at two ranks
  took 9.4 s against 2.5 s serial -- while a standalone probe of the same
  algorithm with concretely typed locals had measured 0.25 ms. Two lessons:
  a Dict-held buffer is returned through a type assertion (or a function
  barrier), and a probe that reproduces the algorithm is not a measurement
  of the code -- the extension's per-kind collective clocks
  (`_mp_collective_times`, printed by the benchmark) are what found it, in
  one run. And a profile hook that calls the collide OUTSIDE the policy
  scope profiles an undivided collide of one shard: the 3c lesson met by the
  instrument.

<!-- L0490 -->
## A scope that holds one of something is a one-beam assumption

- The shard scope stored one `(offset, global_n)` and every fold read it
  whatever beam it was folding. Harmless through three steps that each held
  one beam; wrong the moment a strong-strong task held two of different
  sizes, when the second beam was handed the first beam's offset -- its
  radiating elements keyed on the wrong global indices and its collide looked
  for the slice's first member on the wrong rank (2026-09-05, step 4b). The
  obvious repair, keying by local count, is ambiguous in principle: beams of
  256 and 257 particles give rank 1 of 2 the same 128-particle shard at
  different offsets, and a rank that guessed would guess silently. Key it by
  the object every consumer already holds, and let the count-keyed form throw
  on the ambiguous case rather than guess.
- The general shape: when a run first holds TWO of what every earlier run
  held one of, every scoped singleton and every "the beam's" accessor is a
  decision that was never made. Enumerate them before the run, not after the
  numbers disagree.

<!-- L0508 -->
## A global quantity does not make what is derived from it global

- The longitudinal statistics of a divided beam were summed across the ranks
  and agreed to the bit, and the slice boundaries derived from them were still
  wrong at two and four ranks -- because equal-area boundaries are cut from a
  HISTOGRAM of the beam, a different reduction that had to be found separately
  (2026-09-04, step 4a). The luminosity came out 2% and 11% out and whole
  slices were empty. What made it findable in minutes rather than hours was
  printing the statistics AND the boundaries: the first pair agreed, so the
  fault had to lie between them.
- The corollary when dividing anything: enumerate the reductions, not the
  quantities. Two numbers that look like one derived from the other may come
  from two independent passes over the data.

<!-- L0522 -->
## A collective outside its scope is a silent no-op

- The post-run accounting in `execute!` ran after the execution-policy block
  closed, where every collective sees a communicator of one and quietly does
  nothing. Each rank therefore reported and wrote its own shard's answer as
  the beam's (2026-09-04, found in step 3c, present in committed step 3b).
  Nothing errored, nothing warned, and each wrong number looked plausible --
  42 loss rows became 42, 17 and 9 at one, two and four ranks. The shape to
  watch for: an operation whose correctness depends on ambient scope, called
  from a place that has left it.
- The test that should have caught it did not, because it called the reduction
  INSIDE a scope it established itself. A test that sets up the context the
  code under test is supposed to inherit is testing the function, not the
  route to it. The fix was to assert on the artifact the run WROTE rather than
  on a value computed beside it -- the same "assert what the run recorded"
  rule, applied to a reduction rather than to a configuration.

### The same scope rule makes a TEST vacuous, not only a collective

`_mp_nranks()` and `_mp_is_root()` read the policy in force, so outside an
execution scope they correctly report a single process. A launcher-child arm
written outside the scope therefore computes `expected = _mp_nranks() > 1` as
`false` on every rank, asserts `false == false`, and prints its receipt once
per rank because every rank thinks it is rank 0. That is exactly what the
first draft of step 4g's deny-by-default arm did at four ranks: it passed,
four times, and proved nothing. The fixture already carried the warning for
`_mp_rank` in a comment about LABELLING; the lesson is that the rule applies to
the assertion's premise too. A count of the receipt lines is the cheap tell --
one line per run means the scope was there, `P` lines mean it was not.

It bit twice in one session. Step 4h's in-process loop pin called `collide!`
outside the scope as well, so both arms took the UNDIVIDED route and the pin
compared that path with itself -- and this time it FAILED rather than passing
vacuously, only because the arms also asserted which loop each had run. That is
the shape to copy: whenever a test claims two paths agree, make it assert that
each arm really took its path. Here the receipt already carried it
(`exchange = :sliced`, `schedule = :batched`/`:dataflow`), so the check cost one
line and turned a silent tautology into a loud failure.

<!-- L0561 -->
## A guard that reads the scheduler is a guard on how you launched the process

The `:funneled` tripwire asked `Threads.threadid() != 1` and its comment said it
caught "a collective reached from a worker task". Those are different questions,
and which way the difference falls depends on the command line. Measured on
Julia 1.12.4, 256 spawned tasks:

- `--threads=4`, `--threads=auto`, `JULIA_NUM_THREADS=4` — one INTERACTIVE
  thread, the driver on id 1, spawned tasks on ids 2 and up. Zero land on the
  driver's thread, so the guard happens to be right.
- `--threads=4,0` — no interactive thread, so the default pool contains id 1.
  104 of 256 spawned tasks run there, read `threadid() == 1`, and walk through
  the guard.

Both are ordinary invocations. The guard was correct under the one the gate
uses and wrong under the other, which is exactly why it survived: the check that
would have failed was never run in the configuration that fails it.

The repair is to ask a question the runtime cannot answer differently on
different days: a `ScopedValue` bound where the property actually begins is
inherited by spawned tasks and does not know what thread it is on. The shape to
watch for is any guard whose condition is a fact about the SCHEDULER --
a thread id, a task count, a pool size, `nprocs()` -- standing in for a fact
about the PROGRAM. Write the program fact down.

Two corollaries, both paid for here:

- **State the predicate precisely before implementing it.** "Inside a worker
  body" and "on a task that is not the driver's" sound like the same thing and
  are not: the divided PIC collide deliberately runs its collectives through a
  ONE-worker grid whose body executes inline on the main thread, where they are
  legal. The first draft used the lexical predicate and would have refused that
  path at every rank count.
- **A guard that cannot be shown failing has not been tested.** The in-process
  pin cannot demonstrate this one, because under the suite's own invocation the
  old guard also passes. Demonstrating it took a subprocess launched the other
  way, which first asserts the premise -- that workers really do land on the
  driver's thread there -- and only then asserts the refusal.

<!-- L0600 -->
## A weak dependency's extension does not exist for an `include`d module

Both `test/examples` harnesses load Octopus with
`include(joinpath(@__DIR__, "..", "..", "src", "Octopus.jl"))`. That is
convenient -- no precompilation, the working tree runs as it stands -- and it
also means `Base.PkgId(Main.Octopus)` is `Base.PkgId(nothing, "Main")`. Package
extensions are keyed on a package's id, so they never attach. Measured
2026-09-06, one probe, both loads: `Base.get_extension(Main.Octopus,
:OctopusMPIExt)` is `nothing` under the include and `OctopusMPIExt` under
`using Octopus` followed by `using MPI` -- a `[weakdeps]` extension attaches
only once both the package and the weak dependency are loaded, so `using
Octopus` alone also gives `nothing` (this sentence said "under `using
Octopus`" until 2026-10-22; corrected after the comprehensive audit's U55-4
probe measured `nothing` under `using Octopus` alone and `OctopusMPIExt`
after `using MPI`, `history/comprehensive_audit_2026_10_18_unit_reports/U55_report.md`).

Nothing warns. The extension simply is not there, every method it would have
added is missing, and the core fallback answers instead. When that fallback is
a legitimate degenerate case -- here the collective seam's serial passthrough,
"this process is a communicator of one" -- the result is not an error but a
wrong answer at scale: a multi-process branch bolted onto those files as they
stood would have made `mpiexec -n 8` eight identical whole simulations racing
on one artifact path, exit 0, with timings a reader would believe.

And the sharpest part of it: THE RULE WAS ALREADY WRITTEN DOWN.
`docs/guides/development_workflow.md`, "Two load modes", says it exactly --
"Only package mode activates the `ext/` extensions ... for `MPI` that is the
collective seam's serial passthrough, a communicator of one", and even closes
with "A probe that passes in one mode has not verified the other". The guide was
right, and the two harnesses that needed it were in another file and did not
apply it. A rule stated in a guide does not enforce itself; what closed this was
an assertion at the site, in the code that would otherwise have been wrong.
Prose teaches the reader who already went looking.

The shape to watch for: a script that includes a package's SOURCE rather than
loading the package, in a repository that has `[weakdeps]`. Every behaviour
that lives in an extension is silently absent there, and a degenerate fallback
cannot tell you it is degenerate. Two guards, and the cheap one is not the
assertion:

- Assert the extension by name where the script asks for the behaviour:
  `Base.get_extension(M, :Ext) !== nothing`, with an error that names the
  consequence rather than the condition.
- Ask for an explicit COUNT rather than accepting whatever is there.
  `ranks = :auto` accepts a communicator of one as legitimate; `ranks = 2`
  makes the policy reject it. A default that accepts anything cannot fail, so
  a pin built on one proves nothing -- the same reason the launcher pin in
  `test/runtests.jl` passes `OCTOPUS_RANKS=2` rather than letting it default.

<!-- L0855 -->
## The attractive uniformity is sometimes the wrong one

- Making a reduction uniform across rank counts looked strictly good: fold the
  moment observer on the fixed chunk grid the rest of the stack uses, and a
  divided beam's moments become the undivided beam's moments bit for bit. It
  was implemented, and the suite refused it: a chunk grid partitions SLOTS,
  and a masked beam has more slots than survivors, so "a lost particle is
  excluded from every reduction, exactly" stopped holding (2026-09-04, step
  3b). Two invariants wanted the same code and only one could have it; the one
  about physics won over the one about reproducibility, and the loser is
  priced and recorded rather than quietly dropped.
- The corollary for a campaign: when a step's own posture already prices
  something at a tolerance, check that price before paying more for the bit.

<!-- L0869 -->
## Derive a run's shape from what it holds, not from what it was told

- A rank's slice of a divided beam is derived at the run's entry -- sum the
  ranks' counts, re-derive the rule, check the local count against it -- rather
  than stored in the representation (2026-09-04, step 3a). A stored field can
  disagree with the array beside it; a derivation cannot disagree with itself,
  and a beam split some other way then fails loudly instead of tracking with
  the wrong random streams.
- Two properties that look like they compose often do not. A beam's
  standardization is a mean and variance over the WHOLE array, so a rank that
  standardizes its own slice does not produce a slice of the standardized beam,
  and no ordering of collectives recovers Julia's pairwise sum. Drawing the
  whole beam on every rank and slicing costs one transient allocation and is
  bit-identical by construction; the clever version is wrong.
- A per-particle random stream keyed on an index makes sharding visible: the
  divided run is identical everywhere until an element DRAWS, and then it is
  different everywhere. Any test of a divided run should contain a drawing
  element for that reason, with an anti-vacuity arm showing the comparison
  fails without the offset.

<!-- L0944 -->
## A synchronising collective's clock is mostly the skew it absorbs

The divided spectral collide issued 91 all-sums, 72 of them from
`longitudinal_slices` taking two per slice. Folding them into one all-sum over
a length-`ns` vector cut the count to 35 and the wall by under a millisecond --
because the remaining 35 calls then cost 141 us each where 91 had cost 65. The
time was never the calls' own latency; it was the ranks arriving at different
moments, and the first collective after the imbalance charges for all of it.
Removing calls concentrates the same waiting into fewer of them.

So a per-kind clock answers "where does a rank wait", not "what costs time",
and a call COUNT is the thing to reason about for a bigger machine while the
clock is the thing to reason about for imbalance. Read them as two different
measurements. The corollary for optimisation: cutting collectives is worth
doing on its own terms -- latency a wider machine will pay for real -- but do
not expect the wall to move unless the skew moves too, and do not let a clock
that dropped convince you the term is gone.

<!-- L0962 -->
## Vary the CHAIN, not the rank count, to find what a parallel wall tracks

A divided collide that stopped scaling past thirty-two ranks took three
attempts at the wrong term -- merge the migration's four exchanges into two
(no change), balance the solve deal from a 2.9x spread to 1.33x (no change),
strip the luminosity (13%). Each was a defensible reading of a per-kind clock
and each was structurally right; none of them was the wall.

What settled it took one experiment: hold the rank count and the particle
count and vary the SLICE count, because the number of sequential batches is
`2 * nslices - 1`. Halving the slices halves the work per rank, so a work-bound
collide predicts one number and a chain-bound one predicts another, and they
differ enough to tell apart -- 21 ms against 27, measured 27.1. The wall was
the batch count times a roughly constant per-batch cost that was ten times the
compute inside it.

The general move: when a parallel wall will not scale, find the parameter that
changes the LENGTH of the dependency chain without changing the total work, and
sweep that. Rank scans cannot separate the two -- more ranks shrink the work
per rank and leave the chain alone, so both hypotheses predict the same
flattening. And note the failure mode of the alternative: three plausible
attributions, each confirmed by a clock, all wrong, because a per-kind clock
tells you where a rank waits and not what the run is waiting ON.

<!-- L1002 -->
## A launcher's merged stdout is not a data channel, and a pin built on it lies

The multi-process suite reads its receipts by capturing the MPI child's stdout
and stderr into ONE buffer and parsing fields off lines that start with a
marker. On 2026-09-06 the luminosity bit-identity pin
(`runtests.jl`, `all(==(reference_lum), reported)`) failed on a tree that had
passed the same gate an hour earlier and passed it again straight after.

Twenty child runs settled it. Three came back corrupted and every luminosity
value that survived was the correct one:

    MPI-LUM 2 MPI-LUM 35.02448981514298e9          rank 2 truncated, a space dropped
    MPI-LUM 0 5.02448981514298e9MPI-LUM 1 5.02...  the newline between two ranks lost
    MPI-LUM MPI-LUM 3 5.02448981514298e9           a rank id lost

So `split(line)[3]` returns `"MPI-LUM"`, or `"5.02448981514298e9MPI-LUM"`, or
`"3"`, and the test reports a broken bit-identity claim. The bits were never
wrong. The launcher forwards several processes' output through one stream and
under load it interleaves AND drops bytes -- the third case is missing
characters, not merely reordered ones, which is why no cleverer parse of that
stream can be trusted either.

Two things this teaches beyond the one bug. A pin that fails ~10% of the time
on correct code is worse than no pin: it trains everyone to re-run, and the
day it means something nobody believes it. And the anti-vacuity guard chosen
here could not catch it -- `!isempty(reported)` still passed while the receipt
COUNT silently fell from four to three, so the guard proved only that the
channel had said something. Where N processes each owe one receipt, assert that
N arrived.

The fix is to stop using the merged stream as a data channel: each rank writes
its receipts to its own file and the suite reads the files, leaving stdout for
what it is good at, which is diagnosing a rank that died.

<!-- L2123 -->
## A verdict taken on one rank's data is a deadlock in waiting

`_mp_resolve_shard` judged this rank's particle count against the rule and threw
or proceeded on its own; four ranks holding (256, 256, 255, 257) split two and
two, and the proceeding pair sat in the next collective until the launcher was
killed (F-170). At two ranks a mismatch is always mutual by arithmetic, which is
why the launcher testset never saw it. A collective decision is taken on the
all-summed data every rank holds alike, so every rank throws or none does; the
probe that shows it is a hand `mpiexec -n 4` with per-rank verdict files, not the
merged stdout.

<!-- L3344 -->
## A refusal check followed by a per-rank write needs a collective between them

Stage 7A of the API migration (2026-12-03) made the preservation instrument's environment file a record a used
`out=` refuses (the stage-0 review's R1-4): `record_stems` lists `environment_rank<r>` for every rank, `main()`
refuses when any listed file exists and then writes this rank's environment file. Shown red and green in one
process (two runs into one directory, the second refused by name) and committed. The first MPI arm of 7B
(2026-12-04) refused all five launches within thirty seconds: under a launcher the first rank through the check
writes its environment file at once, and a sibling rank reaching the check a moment later finds a record "this
run would write" already there. Stage 0's stems were the case records, written minutes after the check, so the
same check had never raced; the single-process control could not race either, because a race between ranks needs
ranks. The fix is one collective, `barrier()`, between the check and the write, so every rank's refusal completes
before any rank writes (`validation/api_migration_preservation.jl`, `main()`).

How to apply: a check that reads a shared directory and is followed by a write into it is rank-sensitive the
moment the write comes soon after the check; put a collective between them, and run the MPI arm before calling
a divided-run surface verified, because it is the only control that can see a rank race (the stage-7 record,
"7B", rows 6-10).

<!-- L3629 -->
## A verdict taken before a widening is not a verdict on what is built

A2 made the PIC mesh sizing refuse, by name, an extent whose Green table its type cannot represent,
and the slice-aligned collide's joint verdict takes the same judgement for both directions, so every
rank agrees before any throw. Gaussian-PIC's owner then widens the source extent by its margin box,
AFTER the verdict, and builds through the checked sizing: a table unrepresentable only with the margin
threw on that owner alone, its peers waiting at P > 1 (review lead R2-1). Now judged on the owner
without a throw, the pair flagged bad in the message every member reads. **How to apply:** a
collective verdict judges the object each rank will build, after every rank-local adjustment; a check
added inside a builder is a new throw site, and every builder reached after the verdict is walked for
it (the 2026-10 lesson "A verdict taken on one rank's data is a deadlock in waiting" names the other
half).

<!-- L3706 -->
## An extracted MPI block without its launcher is a pass that launched nothing

Unit N1's first "red" for the MPI node cache was a run of the launcher testset through the extracted
runner: `10 pass, 1 broken` in one second. `MPICH_jll`, imported by `test/runtests.jl`, is not in the
extracted runner's `Main`, so the testset took its `@test_broken` branch and launched no rank. **How to
apply:** an MPI block runs extracted only with a prelude that loads `MPI`, binds `MPICH_jll` and imports
`Logging`, and the run is read by its launch lines ("MPI seam launch at N ranks: exited 0"); a "Broken"
count there means NOT RUN.

<!-- L3931 -->
## A recorded count must not depend on how many ranks ran

`/pic_mesh_cells` summed its solve counts over the ranks, right on the slice-aligned routes where each rank
solves its share and P-fold on `:node` and `:source_slice`, where every rank solves every mesh (96, 144, 192
solves at P = 2, 3, 4 against the undivided 48; review lead R2-7). **How to apply:** a reduction of a counter
asks whether the work it counts is divided or repeated across the ranks, and the test compares the divided
row with the undivided run's at several rank counts, on every route.

<!-- L5010 -->
## Check MPI agreement on the whole row the run actually fills

One rank reversed a cavity phase in the [same review](../history/audit_turn_values_stage4_2026_12_21.md).
The existing disagreement check caught that change until the phase
also drove the placement offset. Both signs then reversed together,
and the old comparison treated the rows as equal. Test one source
in several fields, the last partially filled chunk and the valid
prefix before a mismatch. A nominal compile can also fail on one
rank before the first fill. Agree on that outcome before continuing.

<!-- L5092 -->
## Empty shards can share an allocation identifier

In the [same review](../history/audit_turn_values_stage7_2026_12_22.md)
one and two ranks passed. Four aligned ranks and three balanced ranks
refused two independent beams. A rank holding zero slots of both beams
got the same data identifier for all twelve empty host arrays. Check
the empty root by identity. Keep the allocation check on a nonempty
root, including for views. Test a rank that owns neither beam as well
as one that owns just one of them.

<!-- L5211 -->
## Local memory pressure can change a collective's schedule (2026-12-25)

A task can hold most of the automatic turn buffer on just one MPI rank.
Sizing the next window independently then changes which turns vote on
whole chunks. The [two-rank probe](../history/audit_turn_buffer_2026_12_25.md)
holds memory on the last rank only. Compare the requested policies and
plan layouts first, choose the smallest local capacity, then allocate.
A zero capacity still leaves the live row available for tracking.

<!-- L5246 -->
## A saved image and a timing series outlive policy scope (2026-12-26)

The [artifact and MPI review](../history/audit_artifact_mpi_2026_12_26.md)
called the same save from both ranks in an observer and after execution.
Rank one returned `nothing` during tracking but tried to access the
absent image later. Record the writing role when the artifact is prepared.
Keep the activated communicator with the completed timing window and
test the accessors outside the scope using the launcher's actual rank.
A reduction on a defensive copy can use its storage directly. Caching
three scratch vectors for each distinct length from 1 through 1000
retained 12,012,000 bytes per process.

<!-- L5298 -->
## A shared deadline needs the serial schedule (2026-12-27)

In [CI 552](../history/audit_numerical_2026_12_27.md#incoming-ci-failure-and-regression)
the six independent MPI launches ran serially on four CPUs. Four
completed launches consumed 4,511.2 seconds. Only 888.8 remained
for a two-rank child when the earlier two-rank child had needed
918.3 seconds. The concurrent local gate could never measure that
margin. Replay the cumulative clock at admission as well as testing
a hung child. Retain a cap per launch and stop the queue on timeout.
