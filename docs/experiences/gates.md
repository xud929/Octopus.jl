# Test drivers and gate accounting

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L1036 -->
## Nothing that recompiles may run while a gate or a launcher does

Two failures in one session traced to the same thing: a probe that recompiled
Octopus while a long multi-process run was loading it. Sixty-four ranks all
loading the package while another process wrote the precompile cache sat at 0%
CPU for seven minutes and looked exactly like a protocol deadlock -- the same
configuration completed cleanly once the cache was warm and nothing else was
building. And a gate reported a `Core.Box` in `_pic_collide! @ pic_cpu.jl:106`,
a line where that function has never been defined in this tree; its methods sit
at 15, 112 and 116, so the offender came from a cache the run had no business
loading.

The tell for both is a claim that does not typecheck against the source: a line
number that holds nothing of that name, or a hang with no CPU and no message
outstanding that a rerun cannot reproduce. Before believing either, check
whether anything else was writing `~/.julia/compiled` at the time. The rule is
simply that a gate, a launcher child and a rank scan get the depot to
themselves -- `ps` for `Pkg.test`, `runtests.jl` and `mpiexec` before starting
one, and no `julia --project=.` probe of your own until it is done. (A third
consequence, measured 2026-11-28: a recompile that rewrites a package image a
running process has mapped breaks that process's unwinder, below.)

<!-- L1583 -->
## A redundant assertion inside a tripwire's scan is a copy the tripwire counts

The stage 8 contract commit (d5fc720) added six assertions on
`TwissExternalReferenceContract` to "Physics contracts", the sixth
`@test ext.metrics[:worst_ratio] <= 1.0`. The first two-arm gate of the batch
(a351d74, 2026-09-15) was red in both arms after four minutes at the stage 6
pin tripwire `_st6_pin_lines`, which cuts the stage 6 testset and "Physics
contracts" out by title and requires every `@test ... ratio <= ` line in them
to name `_ST6_PIN`: it found four lines, the fourth a literal. Seventeen
top-level rows had passed (the red one the eighteenth); `Pkg.test` stops at
the first red testset, so the rest of the suite never ran and the fixed tree
owes both arms in full.

The assertion was redundant. `passed` requires `failed == 0`, a row fails
when its difference exceeds its class bound, and the ratio is the difference
over the bound, so `worst_ratio <= 1` follows from the rows passing and is
not a second fact. It was written as a sanity line, the kind that costs
nothing, and it cost a gate. The commit's pre-gate check ran the two new
testset bodies as a script and `validate` on the tables; the tripwire lives
in the stage 6 testset, a block the new lines did not touch. The run-437
entry above (a copy that RAN is not a copy that was READ) applied in mirror:
the new line was read by a tripwire the check did not run.

The fixed tree's gate was red again, thirteen minutes into each arm, at the
Core.Box sweep: `_extref_read_wide` built each row's `Dict` from a generator
over `columns`, a local assigned twice (empty, then the column row), so the
generator's closure captured it in a `Core.Box`, the class this file's first
entries record three times over. The sweep reads lowered code and runs in
under two seconds after `using Octopus`; extracted from the suite, it would
have named the method in a minute. A workflow that writes `src/` and runs
its own testset bodies has run none of the suite's sweeps over the tree, and
every sweep it did not run is a gate attempt it may cost: the gate stops at
its first red testset and owes both arms again.

Rules adopted: a new `@test` on a ratio inside "Physics contracts" or the
stage 6 testset reads `_ST6_PIN` or is not written; an assertion that follows
from the ones before it is not written either (it adds a pin to move without
adding a fact to check); a commit that adds lines to a block a tripwire scans
runs the testset that holds the tripwire before the gate, and the checklist
of a workflow's integrator names the tripwires of the blocks it edits
(`_st6_pin_lines` for the two ratio blocks; the snapshot-equality and
docs-index tripwires of "Architecture integrity" for the registry and the
docs); the integrator of a workflow that writes source runs the suite's
source sweeps extracted (the Core.Box sweep, the detached-docstring sweep,
`_st6_pin_lines`) before it commits; a batch whose `src/` or `test/` changed
runs the fast lane on its final tree before the two-arm gate (seventeen
minutes, against ninety owed again after a red); a red gate's logs are kept
under a name that says red and names the tree, and the run on the fixed tree
is the gate of record.

<!-- L2021 -->
## One suite at a time on one machine, whatever the worktree

The sequential-arms rule (2026-10-15) was stated for one worktree's
`result/<seed>/`. On 2026-10-19 two full suites in two different worktrees ran
at once and the second one failed "The multi-process seam runs under an MPI
launcher": the MPI seam child writes fixed names under the shared
`tempdir()` (`octopus_mpi_seam_check_3c.h5` and siblings, F-223 of the
comprehensive audit), so the two children overwrote each other's artifacts.
Worktrees isolate the tree, not `/tmp`. Run one suite per machine; a
diagnosis that needs parallel runs needs per-run `TMPDIR`s first.

<!-- L2032 -->
## A segfault without a trace needs a core before it needs a bisection

The 2026-10-18 comprehensive audit's gate died with `signal 11` and nothing
else, four times in twelve runs at one testset, never in the last six (F-244).
Block-buffered stdout hid the site until the arm ran under a pseudo-terminal;
two environment hypotheses (compiled caches, leftover files) each cost a
full run to exclude; the site alone and its neighbours with forced GC were
green; a bisection of 19,000 suite lines at four threads would have cost a
day and, for an intermittent fault, proved nothing. The cheap instrument is a
core: `ulimit -c unlimited` in the gate script, the core lands in the test
process's cwd (`<worktree>/test/`), and `gdb -batch -ex "thread apply all bt"`
names the library. Arm it first; bisect only with a backtrace in hand.
(2026-11-28: the first core captured named the cause at once, the lesson
"A package image replaced under a running process" below.)

<!-- L2146 -->
## A subprocess under `Pkg.test` does not have the shell's load path

The CUDA arm's testset ran eighteen validation scripts green in every stage-runner
process and failed four of them on its first full gate: `Pkg.test` runs the test
process with `JULIA_LOAD_PATH = @:<test environment>` and no `@stdlib`, a
subprocess inherits that path, and `using Statistics` or `using DelimitedFiles`
-- standard libraries the project does not depend on -- cannot resolve there,
where a terminal's default path has them. A script that passes in a shell has
been measured in the shell's environment, not the gate's; a testset that launches
processes gives them their load path and working directory explicitly, and the
gate is the only run that proves it.

<!-- L2167 -->
## A gate's wall time is not the suite's time; a slow gate is diagnosed, not relaunched

Batch 2's second gate ran its native arm in 4 h 05 min where the first attempt on
the same tree, one testset apart, took 69 min; every testset was green and the
per-testset time column summed to 3.3x the earlier run, the subprocess-heavy
testsets (the examples, the MPI seam, the CUDA arm) 3 to 16x. The cause was outside
the repository: the machine's NFS client to `/cfs/ad`, which holds the worktree and
the Julia depot, was saturated by another user's jobs (about 4,100 WRITE operations
per second at a 2.2 s service time, GETATTR 16 ms against its long-run 0.63 ms, read
from `/proc/self/mountstats`), so package images and CUDA kernel caches queued
behind them. A test process alternating between running and uninterruptible I/O
wait while summary rows keep appearing is slow, not hung; its verdict is as valid
as a fast one, and launching more work on the same mount deepens the queue.
Diagnose from the mount statistics before suspecting the tree or killing the run.

<!-- L2828 -->
## A suite file is addressed through the parser, not through its indentation

The 2026-11-27 split of `test/runtests.jl` into `test/suite/` (record
`history/suite_split_2026_11_27.md`) first cut blocks with a regex over
column 0: a block from its opener to the first column-0 `end`. Measured
against a stack of column-0 openers and closers, 24 places disagreed: the
17 lane-gated testsets sit at column 0 INSIDE their `if _lane_gate(...)`,
so the `if` would have closed at the testset's `end` and the
`end # _lane_gate` line become an orphan, and several column-0 `end`s close
indented openers (`const X = let ... end`, a testset whose body is
outdented). `Meta.parseall` gives every top-level expression with its line,
the comment run above it is the only thing to add, and a parse `:error` or
`:incomplete` is loud. **Why:** indentation is a convention nobody checks,
and a cut that trusts it moves half a block and reports success. **How to
apply:** `test/suite_structure.jl` is the one reader of a suite file (the
driver's layout tripwire, `test/move_testsets.jl`, the extracted runner and
`validation/twiss_dispersion_acceptance_windows.jl` go through it); a tool
that cuts code out of a file parses the file and re-parses both results
before anything runs (the mover does). And a file that moves is grepped for
by NAME across the whole tree, scripts included, before the move is called
done: the acceptance-windows script read `test/runtests.jl` by path for its
fixture helpers, nothing in the suite runs that script, and only the grep
found it.

<!-- L2950 -->
## A leftover tripwire compares against what is already there

The examples testset lists `result/<seed>/` before it runs the examples,
removes the files each run declared on its `artifact = ` line, and fails on
anything new that remains. On 2026-11-28 CI run 502 failed on the
machine-description example's snapshot file, declared on a `snapshot = ` line
the cleanup did not read; the full gate on this machine had passed twice,
because the same file already sat in `result/123456789/` from the day's
manual runs and so was in the listing taken before. The strong-strong
example's snapshot had passed the same tripwire since 2026-11-25 for another
accident: an earlier testset writes it first. **Why:** a check that compares
against a prior state is only as strong as that state is clean; a developer
who runs the example by hand before the suite, or a testset that runs it
earlier, hands the tripwire the very file it should catch, and a green that
depends on what was already there is the vacuous pass AGENTS.md names.
**How to apply:** before the gate that precedes a push carrying a new or
changed example, clear `result/<seed>/` of that example's outputs (or move
the directory aside) so the examples testset meets CI's empty tree; when an
example writes any file beside its artifact, declare it on the line the
testset reads (`machine snapshot = <path>` since this fix); and when a
tripwire passes locally and fails on CI, ask first what state the local tree
carried that CI's did not.

<!-- L2973 -->
## A package image replaced under a running process breaks its unwinder, silently

The intermittent signal 11 of CI and of F-244 (record
`history/ci_segfault_root_cause_2026_11_28.md`) was the suite's own
precompile probe: `Base.compilecache(Octopus)` in a child with the test
process's binary, flags and project wrote the cache file name the test process
had loaded its image from, and renamed a new build over it. Julia 1.12's
package images carry no `.eh_frame_hdr` and only JIT code is registered with
libunwind, so libunwind 1.8.1 looks up a package image's `.eh_frame` by
re-opening the image FILE by path, on every lookup, with every signal
blocked. Two builds of one source are not laid out alike, so every later
backtrace through Octopus code walked the old image's bytes at the new
build's offset: 398 of 400 lookups right before the rebuild, 0 after. Most
walks returned garbage; one that met unmapped memory could not be delivered to
Julia's handler, and the kernel killed the process with no banner, at whatever
testset threw next. Open from August to November across three Julia
versions, it was suspected of HDF5 finalizers, a runtime regression, GPU
state, compiled caches and leftover files, because nothing about it printed.

**Why:** a process's compiled code is not only in its memory; its unwinder
reads it back from the disk by name, so a file a running process loaded is
part of that process's state, and a process that rewrites it, a child or a
neighbour, corrupts the parent without touching it.

**How to apply:** a probe or child that compiles (`Base.compilecache`,
`Pkg.precompile`, a load that finds its cache stale) gets a `DEPOT_PATH[1]`
of its own (the probe's fix: a `mktempdir()` ahead of the parent's depots);
the driver's last testset pins every image the test process mapped by inode
and size, not mtime, since loading `touch`es a `.ji`; and a death that prints
no Julia banner is read from the core before it is re-run: `p $_siginfo`, the
faulting thread's `sighold` (`eu-readelf -n`), and gdb's `(deleted)` and
"not at the expected address" warnings, which named this one in its first
capture.

<!-- L3007 -->
## A rare fault is reproduced by many isolated copies, each with a depot of its own

The 2026-11-28 capture ran 20 CI-like full suites at once on the 128-thread
box, each pinned to two cores, and caught the 1-in-160 death twice about two
hours in. Four traps cost time first, two of them a relaunch. An empty entry in
`JULIA_DEPOT_PATH` expands to the bundled depots WITHOUT the user depot, so
`"<slot>:"` installed 143 packages and a registry per slot: write
`"<slot>:$HOME/.julia:"`. Worktrees at different paths all contend for one
cache-file name per package, so twenty slots recompiled over one another,
exactly the hazard the rule above forbids: give each slot its own first depot.
`Pkg.test` hands `julia_args` such as a `-L` preload to its precompile
workers, where defining a module in `Main` fails incremental compilation:
guard the preload with `ccall(:jl_generating_output, Cint, ()) == 0`. And
`pkill -f <pattern>` matches the shell that runs it, so a stop command that
names its own pattern kills itself halfway (exit 144): put it in a script, or
write the pattern so it cannot match itself (`farm_dead[l]ine`). Two
measurement facts made the capture readable: child stdout through a pipe (the
CI runner's case) survives a crash while stdout to a file is block-buffered
and lost, and an allocation-free watchdog was needed beside the suite's
`@allocated` pins, which read a process-wide counter.

The CI core report the capture left behind (`.github/ci_core_report.sh`) runs
only after a failed test step, so no green run executes it. Its first test on
a farm core counted three annotations of plausible size; read line by line on
both cores before the push, the fault annotation held frame #0 alone, because
gdb prints the faulting frame once when it loads a core and the script took
that line for the backtrace (fixed in `5a13035`). A failure-path instrument is
read on a real failure, each line against the claim it makes, before it ships.

<!-- L3315 -->
## A frame inside an extracted block names the block, not the line

The stage-7 run-time `sigma` census logged each construction's site from the stack, intending to join the
records to the static table by `file:line`. Under `test/run_extracted_testsets.jl` a block is evaluated as
one top-level thunk from the pseudo-file `<file>[<title>]`, and every frame of its body carries the body's
first statement's line, so the records named the testset and nothing finer; a mapping by statement range
attached nothing. The merge was re-keyed by block: one unvalued site in a block takes every record of its
type; several take them only when the records agree on one `(beta, sigma)` pair per type, and otherwise stay
unvalued and say so.

How to apply: when a hook attributes run-time facts to source sites under the extracted runner, key by the
block title and treat the line as noise; where finer attribution matters, record it from the call itself (a
keyword the hook can read, or a value the site alone produces) rather than from the stack.

<!-- L3400 -->
## A file run alone is an order the suite never had

The parallel gate's stage 1 (2026-12-05, record
[`history/parallel_gate_stage1_2026_12_05.md`](../history/parallel_gate_stage1_2026_12_05.md))
runs each suite file as a worker of its own, so `legacy.jl` ran for the first time without
`core.jl` in front of it. Its first full run stopped at a stream-id pin that took "the counter
plus 100" as an id nobody holds: after `core.jl`'s claims the counter sat above every literal id
the suite claims, alone it sat lower, and plus 100 landed on one an earlier testset of the same
file claims. The 2026-10-16 lesson above ("A 'fresh id above the counter' is a hand-copy of the
counter's semantics") had moved five sites to `_unheld_rng_id`; this was a sixth, green in every
order the suite had run in. **Why:** a pin that reads process-wide state (a counter, a registry,
a cache) reads what the code before it left, and a split moves that code into another process.
**How to apply:** when a split changes what runs before a file, run the file alone with
`keep_going=true` before the gate, so one pass names every such pin (here it named this one and
nothing else); fix each to ask for what it needs rather than to compute it from where the
process happens to be.

<!-- L3417 -->
## `Base.julia_cmd()` is not the test process's command line

`Base.julia_cmd()` rebuilds the flags it knows from `Base.JLOptions()` (bounds checks,
deprecation warnings, debug level, image, CPU target, coverage), and not `--warn-overwrite`,
which `Pkg.test` sets, nor the thread layout (measured on Julia 1.12.4, `base/util.jl`). A child
built from it alone is a different run of the suite: one without the overwrite warnings, on one
thread. The parallel gate's workers add both, and each records every integer field of its
`JLOptions` with its threads, load and depot paths, project and working directory, which the
parent holds equal to its own. **How to apply:** a child that must BE the test process again
adds `--warn-overwrite` and `--threads` to `julia_cmd()` and proves the match by recording its
settings for the parent to compare; a child that is only a script under the gate's flags
(the examples, the CUDA arm) says which flags it takes.

<!-- L3430 -->
## A wrapper around top-level code is a scope

The parallel gate's first worker (stage 1, 2026-12-05, record
[`history/parallel_gate_stage1_2026_12_05.md`](../history/parallel_gate_stage1_2026_12_05.md),
section 2b) recorded each top-level unit's outcome by evaluating it inside a `try` inside a call
argument. In a file, a top-level `if` or `begin` block has no scope of its own; inside a `try`
it has a soft local one, so an assignment to a global became a new local (Julia warns, and the
suite reads warnings as noise), a function the block defined became a closure, and a `const`
became a syntax error. The independent review built a suite that is red in order and green in
the worker; `legacy.jl`'s CUDA block already ran its helpers as closures, green only because
every use sat inside the block. Every run of the gate had been green. **Why:** recording an
outcome by wrapping the code that produces it changes the code. **How to apply:** record
around top-level code with separate top-level statements (`Expr(:toplevel, before, code,
after)` from a `mapexpr`), catch its failure outside (around `include`), and wrap only what is
already its own scope (here each `@testset` call); test the wrapper with the forms it could
change (a global assigned in a block, a definition and a `const` used after it, a `return`).

<!-- L3447 -->
## Exactly once is a property of what the parser can see

The parallel gate holds every testset to running exactly once, and the parser sees top-level
expressions, not testsets: three of the suite's units hold several (a lane-gated block of
`madx_ptc.jl` with eight, an `if CUDA_TESTS_ACTIVE` block of `legacy.jl` with sixteen, a loop of
two), and a testset inside a block may run zero times (no device) or several (a loop). A rule
stated per testset would have been false on CI and on every loop. **How to apply:** state the
rule over the units the parser enumerates (each reported once, by its own worker, and each file's
count of top-level expressions evaluated), count a unit's inner testsets into it, and compare
two runs' printed rows one for one for what the units hide; the first small parallel run, whose
rows did not all match a unit, is what showed the gap.

<!-- L3459 -->
## A merged log interleaves its streams

The equivalence comparator's first version took the line after each "Test Summary:" header as
the row. A gate log holds stdout and stderr in one file; stdout is block-buffered and stderr is
not, so a line written to stderr while a summary block was open lands between the header and its
row. The sequential log of 2026-12-05 held two (a logged `[ Info:` line, a Julia 1.12 world-age
warning): the comparator missed both rows and named two equivalent runs different, while the
three parallel logs held none. **How to apply:** a reader of a merged log keys on the content it
wants (here the header's column, counts after it, before the next header), never on line
adjacency; and an instrument's first disagreement is checked against the raw log before it is
read as a finding about the runs.

<!-- L3530 -->
## A bitwise twin that passes on one draw is a claim about that draw

The stage 2 peel moved a strong-strong testset behind other testsets of its area, which drew
three more automatic stream ids before it, so the counter-relative id it builds its beams from
changed (1000004 for 1000001), and so did its beams. With the new beams one particle of 64 came
back one ulp off in `y` between a `TrackingTask` and its `StrongStrongTask` twin through a
zero-strength collision: the collision drifts each particle to the collision point and back
(`y + S py - S py`), the identity to rounding only, and every earlier gate had drawn beams that
happened to round back exactly. Green alone and in every order the suite had run in; red in the
one the peel made. **Why:** a test whose data come from where the process is (the stream-id
counter) gets new data when its order changes, so a bitwise comparison that is not argued
operation by operation holds only for the data it happened to see. **How to apply:** before
pinning two code paths bitwise, name every operation each applies; where one has an operation the
other lacks (a drift and its reverse, a zero kick that still rounds), compare at a derived ulp
bound stated in the test, with the defect the pin names many orders above it. When a bitwise pin
fails after a pure move, bisect what changed the DATA (ids, seeds, counters) before suspecting
the code.

<!-- L3662 -->
## A recompile anywhere during a suite run can delete the image its workers mapped

Julia keeps a bounded number of package images per package in the depot and deletes the oldest when it
writes a new one. During plan step 5's keep-going diagnostic the coordinator ran extracted testsets on
the edited tree beside it; each run recompiled Octopus into the same depot slot set, and eight suite
files went red at "The run left every package image this process mapped in place" (the 2026-11-28
signal-11 mechanism, caught this time by the check written after it). The diagnostic was stopped and
recorded as contaminated. A unit's worktree, a `/tmp` copy of the tree and a reviewer's probe compile
into the same slots. **How to apply:** while a suite or gate runs, no Julia process anywhere on the
machine loads an Octopus whose source differs from the one the suite compiled: edits wait, probes wait,
units and reviewers are told. A stopped coordinator also leaves its workers running (their parent watch
covers only the load, plan step 4's question 10): kill them by PID, since `pkill -f` on the run
directory's name matches the shell that runs it.

<!-- L3715 -->
## A tripwire that pins a block's line count makes a comment edit red

"CUDA and CPU PIC cache keys cannot drift apart" pins the CUDA workspace-key block to exactly 30 source
lines (its guard against capturing too much); unit N2's one-line comment correction inside the block
turned it red. **How to apply:** before editing a comment inside a block a suite test parses, grep
`test/` for the block's marker (here `:cuda_pic_workspace,`), the rule for docstring pins extended to
pinned source blocks.

<!-- L3799 -->
## Units in depots of their own can compile while others run suites

Plan step 5b ran six implementation units and two reviewers at once on one host, each with its compiled
images in a depot of its own placed first in `JULIA_DEPOT_PATH` (packages, registries, artifacts and
the dependencies' images still read from the shared depot). No unit's compile evicted an image another
unit's or the coordinator's suite run had mapped, the hazard of "A recompile anywhere during a suite
run can delete the image its workers mapped". The units' own suite runs, on a host loaded by the
others, were also what caught the first form of the CI run 515 fix stalling. **How to apply:** give
every agent that compiles Octopus a wrapper that sets its own first depot; keep the gate in the
default depot, with no agent running.

<!-- L3862 -->
## A unit's green script is a measurement of its tree, not of the batch

Unit JC ran `validation/tracking_backend_consistency.jl` green at the gate's settings; unit QE, in
another worktree, made the reference chain refuse PTC cavities at a gamma0 other than the line's, which the
script's composed line had; merged, the script died at its first `validate`, and with it the gate's CUDA
arm (review leads R1-7 = R2-3, found by both reviewers, not by a unit). The sequel of "Two fixes that are
each green alone can leave a seam between them". **How to apply:** a refusal's blast radius includes
the validation scripts of every other unit in flight; after an integration, run the gate's CUDA-arm
scripts on the merged tree before the review, not only the suite files the units share.

Second instance, a timing (plan step 9, 2026-12-08): unit LK measured its lock's heartbeat watcher at 1.005 of
the turn time on its own tree; on the integrated tree, the same harness, the watcher cost 8.5 % at a 1 s period and
3.8 % at 30 s (the libuv lesson below). A performance claim a unit makes is re-measured on the batch's tree before
the record repeats it.

<!-- L4413 -->
## A test's cost includes its first compile

The note's gate estimate priced the new instances by their runs. Its reviewer timed the first CUDA call of the case-L
lines the note added: 50 to 63 s at 8 cells and 270 to 374 s at 32 cells per precision (the second call 0.004 to 0.075
s), enough to make the new worker the gate's critical path and to bring `validation/tracking_backend_consistency.jl`
within a few minutes of its 1800 s guard. **How to apply:** price a new instance with its first call on every backend
it runs on (a fused CUDA line compiles once per shape and precision), and give the estimate as compile plus runs.

<!-- L4491 -->
## A file that stops at its first failing unit hides every unit after it

The rounding simplification batch's second session (2026-12-11 and 12, record
[`history/simplification_batch_s2_2026_12_11.md`](../history/simplification_batch_s2_2026_12_11.md)) had three units' "green" rest on testsets that never ran. A suite file
stops at its first failing top-level testset, and the accounting names the rest "not run": unit U3 ran both rounding
files on its tree, saw them red only on the misaligned-marker rows (a known red, another unit's), and reported the
declarations' witness and outside rows green; that testset sat after the red one and never ran, and it held a
hand-copied count (`length(regimes) >= 12`) that U3's own removal of a declaration had just made false. The same early
stop hid 81 of 156 `elements_tracking.jl` units for most of the session behind four announced reds of a testset
another unit was about to remove. The reviewer found both (lead RV-1). **How to apply:** a known red in a file is not a
license to read its later units as green: read the accounting's "exactly-once violations" and name the units it lists
as not run; when a unit's change touches a testset placed after a known red, run that testset extracted; and a
tripwire's floor is derived from what it checks (here the witness table already tied every regime), never a count.

<!-- L4602 -->
## Small lessons of the rounding simplification batch's third session

- **A one-sided large step mis-reads a phase-sensitive genuine map.** Unit F1's per-coordinate nudge first stepped one
  way at 2^-40: a genuine thin crab cavity at 50 THz read 1.04e-6 against a tolerance of 2^-20 and was called narrowed;
  the central difference reads genuine RF and crab cavities from 1 GHz to 100 THz at most 8.0e-11.
- **A compile in the unit's own depot while a suite's `core.jl` runs turns core red.** Unit F6's probes recompiled
  Octopus in its depot during a suite run: core's "The module precompiles without overwriting its own methods" went red
  and its 19 later units did not run. One process per depot compiles at a time.
- **A commit or a rebase in a worktree voids the suite run reading it.** Unit F1 lost two runs: a commit mid-run (the
  accounting's commit mismatch) and a rebase mid-run (two exactly-once violations). Run suites from a detached worktree of
  a commit, or change nothing until they end.
- **A validation script run as a script has no package directory.** Unit F3's backend-script change read a source file
  through `pkgdir(Octopus)`, which is `nothing` when the script includes `src/` itself; its synthetic runs had loaded the
  package and missed it. Read files beside the script through `@__DIR__`, and run the script the way the gate runs it.
- **A unit rebased onto the coordinator's commit fast-forwards.** Unit F3 rebased onto the coordinator's ledger commit;
  cherry-picking its range from the old base began with that commit and stopped empty. Check `git merge-base
  --is-ancestor main <branch>` first and fast-forward when it holds.
- **A declared bound is absolute while X scales with envX.** Unit F7 found a strong translated quadrupole at 0.83 of
  C_A max(envX, 1) (envX about 400) beyond the translation declaration's 4096: a declaration can be stricter than the
  undeclared rule. A row records it; read a declaration's bound against X's on large-envX instances.
- **A limit justified by the critical path expires as the suite grows.** The parallel gate's cap of 8 workers was set
  when the suite summed to less than 8 times its slowest file; at 292.6 worker-minutes against 27.5 the gate waited on
  it (37.3 min at 8, 29.5 at 11, 27.9 at 16 on one tree). Derive such a limit from the measured minutes it rests on, and
  print the derivation, rather than writing its value.
- **The harness refuses a subagent's report file in its worktree too.** Every unit's report but one came back as its
  final message only; the coordinator saved each from the unit's transcript beside its evidence.

<!-- L5288 -->
## One name can have many defining expressions (2026-12-26)

The [scale test](../history/audit_numerical_2026_12_27.md#extraction-and-girder-checks)
used a helper with methods on tasks and runtime maps. Loading by
name left just the first method. Track definitions by file and parsed
unit, and select a test twice to check that neither method is redefined.
A related counting mistake hid a girder's checks. Keep its three spec
passes for the error budget, and inspect which operation actually
declares the bound, even through a design roll.

<!-- L5438 -->
## A refused analysis input still belongs to the census (2026-12-28)

The [runtime-entry test](../history/audit_correctness_2026_12_28.md#first-gate-and-correction)
calls `analyze` with invalid inputs. No dispersion graph should form,
yet the census selects blocks by their calls. Run its by-title selection
check when adding any such test. The first gate caught the missing title
after 38 targeted blocks had passed.
