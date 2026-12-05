# The parallel gate, stage 1: the same checks, side by side (2026-12-05)

**Status (2026-12-05).** Implemented in two commits: the work (`69b1c1f`), and the fixes of
the independent review that followed it (`ac447de`, section 2b). The gates on the second
commit's tree -- the sequential full gate and three parallel full gates, CUDA active, all green,
each parallel log equivalent to the sequential one -- are section 4, filled by the gate-record
commit from the logs. That commit also fixes the log comparator, whose first version misread a
merged log (section 4), so the pushed tree has a parallel full gate of its own, recorded by the
commit after it. Plan step 1 of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md), decision 2), carried out under the handoff the
owner approved as written on 2026-12-05 (`../HANDOFF.md`, section 8): the parallel mode opt-in
until stage 2, four workers with the MPI seam's launches and the example scripts side by side
inside them, this batch's push carrying the ledger commit `f55c385`. The owner approved the
`AGENTS.md` text in the same session: the parallel form is the full gate when its accounting
testset is green. Design: [`../design/testing_lanes.md`](../design/testing_lanes.md), section 6.

## 1. What landed

**The peels.** A helper agent (high effort, an isolated worktree, structural checks only, no
suite run) moved three groups out of `test/suite/legacy.jl` with `test/move_testsets.jl`, the
lists of [`suite_split_2026_11_27_peels.md`](suite_split_2026_11_27_peels.md) refreshed
against the file (all 21 titles present exactly once):

| file | units moved | lines | helpers moved with them |
|---|---|---|---|
| `test/suite/mpi.jl` | 16 testsets (2 lane-gated) | 2489 | `_clock_callee` (four methods), `_clock_defs!`, `_clock_calls!` |
| `test/suite/examples_validation.jl` | 4 testsets (1 lane-gated) | 368 | none |
| `test/suite/cuda_validation.jl` | the CUDA arm (lane-gated), its 42-line comment with it | 231 | none |

The CUDA arm, one testset of the `examples_validation` area in the peel lists, became a file of
its own so that it is a worker of its own (the handoff's four workers). The mover's first dry
run for `mpi.jl` reported `_clock_callee` as used "AND by the remaining file": its other users
were its own sibling methods and `_clock_defs!`, all moving (every use sits in old lines
31321-31397); the report is computed before the named helpers move, so a helper family moved
together reads as shared until the dry run that names it. Checks: the layout rule (directory =
include list, no cross-file helper, unique titles) holds; 669 titles before and after, the
multisets equal; `legacy.jl` 468 titles to 447 (434 testsets and 13 lane-gated blocks); the
non-blank lines of the old file equal those of the four files without the new headers, as
multisets (42153). The three files are appended to `_SUITE_FILES`, so the sequential suite runs
them last, the CUDA arm still the last section. The three `artifact_observers` testsets the
peel lists owe to that file stay in `legacy.jl` for stage 2 (the approved scope is the two
areas).

**The driver** ([`test/parallel_driver.jl`](../../test/parallel_driver.jl), no dependency on
Octopus) and its modes in `test/runtests.jl`:

- `parallel=<N>`: the parent runs the layout tripwire, then every selected file as a worker,
  at most N at a time, slowest first by a derived order (a file's lane-gated blocks, then its
  size), each worker in a process group of its own with a directory (log, report) and `TMPDIR`
  of its own; it prints the logs whole in include order, a summary row per worker, and asserts
  the accounting (below). `core.jl` is a worker like the others, so nothing runs twice.
- A worker (`worker=<file> report=<path> parent=<pid>`, the parent's own arguments) is the
  sequential run of its one file: `Base.julia_cmd()` plus the settings it does not reproduce,
  read from the parent's own options (`--warn-overwrite=yes` and the thread layout, which
  `Pkg.test` sets; the GC threads, the heap hint and a project, which a caller's `julia_args`
  may); the test process's environment and working directory. It includes its file through a
  `mapexpr` that makes every testset unit -- a top-level `@testset`, a lane-gated block, or any
  top-level block that runs a `@testset` -- three top-level statements: a `start` line in its
  report, the unit itself, evaluated exactly as `include` evaluates it, and the outcome line.
  Only each `@testset` call inside a unit is wrapped, in a counting call, and a lane gate's
  condition, in a call recording its answer; a red unit's error is recorded from the
  `LoadError` `include` throws and rethrown (so a worker stops where the sequential suite
  stops). It counts every top-level expression, records its process facts, writes the lane's
  skipped sections (nested gates included) before its last line, and runs a housekeeping task
  that flushes its output every five seconds and stops its own group if its parent dies.
- The accounting: each worker's verdict (`ok`; `failed`; `crashed`, a signal the driver did not
  send; `hung`, stopped after `idle_limit` seconds with no change to its log or report, or past
  the six-hour wall limit, SIGTERM to the group and SIGKILL after 30 s; `missing`, exit 0
  without its complete report); what a worker leaves in its group when it ends, stopped and
  reported; its
  facts equal to the parent's (every integer field of `Base.JLOptions`, the threads, the load
  and depot paths, the active project, the working directory, `pathof(Octopus)`, whether CUDA
  is active); each testset unit of the selected files reported exactly once by the worker of
  its file under its title and kind; each finished file's count of top-level expressions equal
  to the parser's; every file the workers read unchanged on disk from start to end.
- `idle_limit=<seconds>` (a demonstration's shorter stop; default two hours, the silence a
  healthy worker never reaches: the longest silent stretch is one MPI launch or one CUDA-arm
  script under its own watchdog, 1800 and 900 s) and `keep_going=true` (a diagnostic: each
  worker records its red units and runs on; the worker still exits 1; never a gate).

**The self-test** in `core.jl`, "The parallel gate's driver reports a failing, a crashed, a hung
and a missing worker, and every testset not run exactly once" (41 assertions, about 17 s): real
julia workers run three small suite files through the driver's own include -- one passing, its
units the forms a wrapper could change (a gated block, a `for` testset, a loop block holding two
testsets, a block assigning a global, a block defining a function and a `const` used after it,
a `let` with a `return`, a lane gate that opens on nothing); one failing its second testset; one
killing itself inside a testset -- the failing file again with `keep_going` and the passing one
with every lane gate closed; shell workers fall silent (one leaving a background child that must
die with it, one ignoring SIGTERM), keep printing past the wall limit, exit 0 without a report,
or exit 0 leaving a child in their group; a julia worker whose parent dies stops itself after
its housekeeping flushed its line; fabricated reports break each exactly-once and settings rule;
a title with a tab, a newline, a backslash, quotes and a non-ASCII letter survives the report,
and a torn last line is counted, not dropped.

**Inside the workers, side by side.** The MPI seam's six launches (1, 2, 4, 3 balanced, 2
balanced and 3 default ranks: each its own launcher, receipt directory and artifact directory
since F-223) run through `asyncmap`, each launch's exit and wall time printed, the assertions
after them unchanged. The example scripts and harnesses run `_subprocess_slots()` at a time --
the CUDA arm's rule, `clamp(Sys.CPU_THREADS ÷ (4 nthreads), 1, 4)`, now one function in
`common.jl` that both arms call -- with an 1800 s watchdog per script, which the examples
lacked, the `@test`s after every process ends.

**Shared state.** Every worker has its own `TMPDIR`, which its children inherit. The
repository's `result/<seed>/` keeps one writer, the examples worker: the `legacy.jl` testset
that includes `examples/strong_strong_tracking.jl` in-process now maps the `result_dir` of the
example's `input` block to a directory of its own (asserting the rewrite happened once and that
the artifact path it read lies there), which also removes the "passes by ordering" state CI run
502 exposed in the examples testset's leftover tripwire.

**The equivalence instrument**, [`test/compare_gate_logs.jl`](../../test/compare_gate_logs.jl):
two gate logs, read only (not the driver's reports); every top-level testset of the suite prints
exactly once in each, and the printed rows, as a multiset of title with pass, fail, error and
broken counts, are equal; the driver's own testsets are listed and left out.

**Pointers.** `AGENTS.md` (the source-map bullet and the matrix, owner-approved text),
`design/testing_lanes.md` (status, section 1, the CUDA-arm paragraph, section 5, section 6),
`guides/development_workflow.md` (the commands, the lanes and the gate, the one-suite rule),
`validation/README.md` (the CUDA arm's file), `test/run_extracted_testsets.jl` (includes the
driver, so the self-test extracts), `todo.md` (the rows of this step).

## 2. What the regrouping found

A worker runs its file without `core.jl` in front of it, an order the sequential suite never
had. Two findings, both fixed and re-run:

- **A stream-id pin that read the counter plus an offset.** The first full parallel run
  (working tree, 07:35:45 to 07:57:29 UTC, `parallel=4`, 20.9 min) stopped `legacy.jl` after
  10.4 min at "Turn modulation: rules, wrapper and the pure hook", 584 passed and 2 failed, both
  `!Octopus._rng_id_held(before_refused + 100)`: the pin took the counter's position plus 100
  as an id nobody holds, and alone in its worker the counter sat lower than after `core.jl`'s
  claims, so plus 100 landed on an id an earlier `legacy.jl` testset claims by literal. The block
  now asks the registry for each id it claims or probes (`_unheld_rng_id`, the remedy the lesson
  "A 'fresh id above the counter' is a hand-copy of the counter's semantics" recorded); a grep of
  the suite for counter-plus-offset ids found no other that can land below the suite's literals
  (the two `+ 3_000_000` sites of `artifact_observers.jl` cannot). The other twenty workers of
  that run were green.
- **A redirect that missed its block.** A keep-going run of `legacy.jl` alone (`parallel=2
  only=legacy keep_going=true`, 07:59:09 to 08:53:48 UTC, 53.9 min) reported all 449 units,
  one red: the strong-strong example testset, 2 failures, both the redirect's own read-back
  assertions (`redirected[] == 1` evaluated `0 == 1`; the artifact path under
  `examples/../result/123456789/`): the rewrite looked for `result_dir` in the example's
  `config` block, and it lives in `input`. Fixed; the testset extracted, 18 of 18, `result/`
  untouched. The stray `pic_hcc.h5` and its machine snapshot that run left under
  `result/123456789/` were removed before any gate.

The run also measured the side-by-side launches inside their workers (07:35 run): the six MPI
launches 234.5, 244.4, 250.0, 235.2 and 242.6 s, the 3-rank default launch 10.8 s (it exits
non-zero by design), 250.7 s of wall against 1217.5 s one after another; `mpi.jl` 16.0 min
in all; the ten example scripts 342.9 s wall against 1195.3 s summed; the CUDA arm's 24 scripts
668.1 s against 2429.5 s; `examples_validation.jl` 6.3 min, `cuda_validation.jl` 11.3 min.
`legacy.jl` alone ran 53.9 min in the keep-going run (its own wall, not the gate's), so it is
the parallel gate's critical path, as the decision record's section 5.1 predicted (about 45
minutes of testset time in what stays in `legacy.jl`).

## 2b. The independent review, and what it changed

The approved setup ended with an independent review of the driver's failure handling (xhigh,
read-only, no package load, synthetic workers only). It ran while the first gate chain ran on
`69b1c1f`; its findings changed the worker's mechanism, so the chain was stopped after its first
gate (P1, below) and the gates moved to the fixed tree. Each finding, its disposition:

- **F1, a wrapper is a scope** (high impact, latent). The worker had put each unit inside a
  `try` inside a call argument, which made a top-level block a soft local scope: in the worker
  an assignment to a global became a new local (with Julia's own soft-scope warning), a function
  a block defined became a closure, a `const` or `module` in a block a syntax error. A suite red
  in order could read green in parallel (the review's repro), and `legacy.jl`'s CUDA block (old
  lines 36329-37376) already ran its three helper functions as closures, green only because
  every use sits inside the block. Fixed: a unit is three top-level statements (`start`, the
  unit itself, the outcome), the unit never wrapped; its error is recorded from the `LoadError`
  around `include`. Red first: the self-test's new passing file through the committed driver
  failed "ok reads the global after the block" with the soft-scope warning, while the same file
  included in order passed (`/tmp` scratch, quoted in section 3).
- **F2, a `return` in a unit** lost its outcome line; fixed by F1's form (the outcome is its
  own statement).
- **F3, F4, F5, processes left behind.** A worker's group was signalled only while its leader
  lived, so what the leader left (a child ignoring SIGTERM, a crashed worker's child) ran on; a
  parent killed without its hooks (SIGKILL, SIGHUP) orphaned every worker, each in a session of
  its own; the exit-time stops were immediate SIGKILLs. Fixed: the group of a reaped worker is
  swept (SIGTERM, SIGKILL after the grace; reported), the exit and interrupt paths stop every
  group SIGTERM first, and each worker's housekeeping stops its own group when its parent pid
  changes.
- **F6, a crash loses the buffered log.** A worker's stdout and stderr are block-buffered to
  its log file (32 KiB measured), so a SIGKILL or a segfault lost up to that much of what
  explains it, and the log did not move with prints. Fixed: the housekeeping flushes both every
  five seconds.
- **F7, a hang that keeps printing** was never stopped. Fixed: a six-hour wall limit per worker.
- **F8, nested lane skips** (the turn-modulation probe's two-rank arm) reached only the worker's
  log, so the parent's fast-lane banner counted one fewer than the sequential one. Fixed: each
  worker writes its lane's skipped sections as `lane-skip` events; checked end to end by a
  fast-lane parallel run (section 5).
- **F9, a gate's skip was guessed** from what the block returned; a lane-gated block that opens
  on an empty loop read as skipped. Fixed: the gate's condition records its answer.
- **F10, `julia_args` that `julia_cmd` drops** (`--heap-size-hint`, `--gcthreads`,
  `--project`) would have made every worker's facts differ, loudly but wrongly. Fixed: forwarded
  from the parent's own options.
- **F11, smaller.** Keep-going names every red unit; an untitled unit is named by position and
  kind; a nested `@testset` is counted only at the top of the stack; a worker that completed
  without its `file-complete` line is a violation; the run directory is kept when a tmpdir check
  fails; every file the workers read is held unchanged on disk from start to end. Left as
  display-only (recorded, not fixed): a red `@testset for` loses its earlier iterations' counts
  in the summary row, and a `ts = @testset ...` assignment is a definition, not a unit (none in
  the suite); a launch-time interrupt (interactive only).

## 3. Red first

- **The driver's self-test**, fifteen defects injected one at a time into a scratch copy of the
  final driver, the self-test's body run standalone against it in a fresh process (no package
  load, killed at 240 s), the failing line read (`result/gates/pgate1/run_red_driver.jl`, its
  text below): a crash read as a failure (`pw_verdict` ignoring the signal) red at the verdict
  row; a stop that reaches the leader only with no sweep after it red at the children's
  survival (either alone is covered by the other, so the pinned property is that nothing
  survives); a duplicate counted once red at the fabricated duplicate; a torn last line kept
  red at the torn-line row; a stopped file reported as ended (the include's error not
  rethrown) red at exactly-once and the totals; a keep-going red testset read as done red at
  the keep-going rows; a block's testsets not counted red at the summed counts; the totals rule
  removed red at the short and the incomplete file; F1, the unit inside a `try` and a call as
  `69b1c1f` had it, red at the verdict, the counts and the kinds; F9, the gate's answer not
  recorded, red at the fast-lane `skip` row; F3, no sweep, red at the leftover child; F4, no
  parent check, red at the orphaned worker; F6, no flush, red at the flushed line (after its
  120 s wait); F7, no wall limit, red by hanging until killed. The control, the driver as
  written, green, 41 of 41. Before the review, writing the keep-going row first had found a
  defect in the new keep-going path (a failed unit's catch returned `nothing`, and the closing
  bracket wrote a second outcome line).
- **F1 against the committed driver.** The new passing file run through `69b1c1f`'s driver: exit
  1, "ok reads the global after the block" failed (`ok_x == 2`), the log carrying Julia's
  "Assignment to `ok_x` in soft scope is ambiguous ... will be treated as a new local"; the same
  file included in order: exit 0, 11 summaries.
- **The gate-level run** (07:28:28 to 07:34:53 UTC, `parallel=5` over four small files with one
  injection each, `idle_limit=300`, the four files restored from copies and checked equal to
  `HEAD` after): exit 1; `madx_ptc.jl` (an `exit(0)` before its testsets) `missing` after
  0.2 min; `madx_geometry.jl` (a self-kill inside a testset) `crashed`, signal 9, named inside
  "RED DEMO: a worker that dies"; `madx_expressions.jl` (`@test 1 == 2`) `failed`, exit 1;
  `madx_reference.jl` (a testset that never returns) stopped after 5.0 min without progress
  inside "RED DEMO: a testset that never returns", `hung`, signal 15; `core.jl` `ok`. The
  accounting testset 14 passed and 5 failed (the four verdicts and exactly-once, whose four
  violations named the crashed, the missing worker's two and the hung units), the run
  directory kept. Repeated with the final driver (13:18:01 to 13:24:31 UTC): the same four
  verdicts, the failed worker now named by its red testset, the hung one's stop reason
  ("silence"), the accounting 14 passed and 5 failed, exit 1, the files restored.
- **The two regrouping findings** of section 2 were red before their fixes, in the runs named
  there.

## 4. Equivalence, repeats and time

All four on `ac447de` (tree `0db73ea8`, the working tree clean at each start by the chain's
own `git status --porcelain` count), the full lane at CI settings (four threads), CUDA active,
one after another on the GPU node with no other suite running, by
`result/gates/pgate1/chain_c2.sh`; logs `gate2_{P1,S1,P2,P3}.log` under the git-ignored
`result/gates/pgate1/`.

| Run | Form | UTC | Wall | `legacy.jl` | `mpi.jl` | `cuda_validation.jl` | `examples_validation.jl` | `core.jl` |
|---|---|---|---|---|---|---|---|---|
| P1 | `parallel=4` | 13:30:51 to 14:26:23 | 55.5 | 54.8 | 17.4 | 11.2 | 5.8 | 3.7 |
| S1 | sequential | 14:26:23 to 15:59:06 | 92.7 | | | | | |
| P2 | `parallel=4` | 15:59:06 to 16:51:36 | 52.5 | 51.8 | 16.3 | 11.6 | 6.1 | 3.8 |
| P3 | `parallel=4` | 16:51:36 to 17:43:40 | 52.1 | 51.3 | 16.3 | 11.7 | 5.9 | 3.8 |

Minutes. The wall is the log's clock from the `Pkg.test` launch to its exit; the file columns
are the driver's table, each worker's own clock.

- **Each log:** exit 0, "tests passed"; no `LANE SKIP` line and no section skipped by name; the
  CUDA arm 247 of 247, the multi-process seam under the MPI launcher 2688 of 2688, the example
  scripts 28 of 28.
- **Each parallel run:** the 21 workers `ok`, 672 testset units expected, 0 exactly-once
  violations, the accounting testset 67 of 67, the run directory removed.
- **Equivalence.** `julia --startup-file=no test/compare_gate_logs.jl gate2_S1.log gate2_Pn.log`
  for n = 1, 2, 3: EQUIVALENT each time, exit 0. The 670 top-level suite titles each print once
  in each log; 693 distinct printed titles, 693 rows against 693, the summed (pass, fail, error,
  broken) (167,763, 0, 0, 3) on both sides. The driver's own testsets are left out: the layout
  tripwire prints once in every log, the image pin once in S1 and 22 times in each parallel log
  (the parent and its 21 workers), the accounting once in each parallel log. Each parallel run
  being equivalent to S1, the three are equivalent to each other: the repeats found no flaky
  row.
- **The instrument's own defect.** Its first version took the line after each summary header as
  the row. S1's log holds stderr lines between two headers and their rows (stdout is
  block-buffered, stderr is not): a logged `[ Info:` line above "Every collective the MPI
  extension implements is clocked under its receipt kind", and a Julia 1.12 world-age warning
  above "Machine description: read_lattice reads a one-lattice snapshot and read_machine
  assembles a machine from several files". It missed both rows and named S1 and P1 different.
  The parallel logs held no such line. Fixed in the commit that carries this section: the row is
  the first line after the header with a `|` in the header's column and counts after it, before
  the next header; the file runs `main` only as a program, so the suite can include it. Red then
  green: a check at the end of `core.jl`'s driver self-test returns one row of two on the first
  version and passes on the fix; and the fixed comparator, given a copy of P1's log with one
  row's pass count lowered by one and another row removed, prints DIFFERENCES (3), naming both,
  exit 1. Receipts: `cmp_S1_P1.txt`, `cmp_S1_P2.txt`, `cmp_S1_P3.txt`, `cmp_red_tampered.txt`,
  `cmp_regression_red_green.txt` beside the logs.
- **Time.** The parallel gate took 52.1 to 55.5 min against the sequential 92.7 on the same tree,
  `legacy.jl` the critical path (51.3 to 54.8 min in its worker); the stage's target was about
  50. The sequential form itself fell from the 119 min of `ed448cb` (owner decisions record,
  section 5.1) to 92.7, mostly because the MPI seam's six launches and the example scripts now
  run side by side inside their files in either form (about 30 min between them, section 1's
  measurements), on a tree that also grew.
- **The pushed tree.** The comparator's fix and its check change `test/compare_gate_logs.jl` and
  `test/suite/core.jl`, so the tree of the commit carrying this section is not the one gated
  above; its gate is P4, a parallel full gate on that tree, recorded below by the commit after
  it.

**P4**, `parallel=4`, the full lane at CI settings, CUDA active, on `e560932` (tree `1d957d60`,
clean; 17:48:27 to 18:40:53 UTC, 52.4 min): exit 0, "tests passed"; the 21 workers `ok`, 672
testset units expected and 0 exactly-once violations, the accounting 67 of 67, `legacy.jl` 51.7
min, the driver self-test 42 of 42; the CUDA arm 247 of 247, the MPI seam 2688 of 2688, the
example scripts 28 of 28, no `LANE SKIP` line. The comparator, S1 against P4 (two trees): one
difference, exit 1, the driver self-test's row, 41 against 42 passes, the check `e560932` added
(receipt `cmp_S1_P4.txt`). The commit carrying this paragraph differs from P4's tree by markdown
only; P4 is the gate of the push that carries `f55c385` to it.

## 5. Checkpoints

All on the GPU node (`sapphirerapids`, 128 hardware threads, one RTX 4500 Ada), four threads,
logs under the git-ignored `result/gates/pgate1/`.

- `only=core`, the sequential driver (07:08:57 to 07:12:56 UTC): exit 0, 16 rows (the layout
  tripwire, the 14 testsets of `core.jl` with the self-test at 25 of 25 then, the image pin), the
  banner naming the 20 files not run.
- The first parallel run, `parallel=5 only=madx_expressions,madx_geometry,madx_reference,madx_ptc`
  (07:16:44 to 07:20:53 UTC): exit 0, five workers `ok`, 24 units expected and none violated,
  the accounting 19 of 19, wall 3.5 min (`core.jl`'s). It also showed that three top-level units
  hold several testsets (a lane-gated block of `madx_ptc.jl` with eight, a CUDA block of
  `legacy.jl` with sixteen, a loop of two): the driver sums every testset a unit runs, and the
  comparator matches printed rows rather than units.
- The driver's self-test, standalone after every driver edit: 30 of 30 before the review, 41
  of 41 after.
- P1 of the first gate chain, `parallel=4`, the full lane, CUDA active, on `69b1c1f` (tree
  `fd54e282`, clean; 12:13:08 to 13:08:30 UTC): every one of the 21 workers `ok`, 672 testset
  units each reported once, `legacy.jl` 54.7 min (449 units, 156,333 passes, 3 broken marks),
  `mpi.jl` 16.9, `cuda_validation.jl` 11.4, `examples_validation.jl` 5.8, wall 54.7 min, "tests
  passed". The suite passes run apart; the gate of record is on the fixed tree (section 4),
  since F1 changed how a worker evaluates its file.
- After the review's fixes: `only=core` (13:09:14 to 13:13:21 UTC) exit 0, "Architecture
  integrity" 50 of 50, the self-test 41 of 41; `parallel=5 lane=fast` over the four small files
  (13:13:33 to 13:17:52 UTC) exit 0, the accounting 19 of 19, the banner naming the skipped
  `madx_ptc.jl` section from its worker's `lane-skip` event (F8).

## 6. Not verified, and what remains

- The four runs of section 4 establish the equivalence on `ac447de`; the pushed tree's gate is
  P4, at the end of section 4.
- Found in the logs, outside this stage: `legacy.jl`'s testset "The standalone theory script's
  constants match the framework's" reads a binding its sandbox module defined after the
  testset's world began (`getfield(sandbox, fname)`), and Julia 1.12 warns twice per run that
  this "will error in future versions of Julia"; a fix in the hygiene row of `todo.md`.
- CI runs the sequential form only; nothing here changes it before stage 2.
- The worker order is a derived proxy; measured per-file times would order better (stage 2,
  where every file is a worker).
- A testset inside a block that a gated unit holds is counted into its unit; exactly once is
  checked per top-level expression, and only the log comparison sees the inner rows.
- Stage 2 (plan step 3): the other eight peels and the three owed artifact testsets in one
  batch, CI as parallel jobs, the suite's RNG save and restore (U33-5), the default flipped.

## 7. The red-run harnesses

The driver's red cases, run as `julia --startup-file=no run_red_driver.jl <repo>/test
<repo>/test/suite/core.jl` from a scratch directory (no package load):

```julia
# Red demonstrations of the parallel driver's self-test (stage 1, after the
# 2026-12-05 review): each case copies the driver and the parser into a scratch
# test dir, injects one defect into the driver copy, and runs the core.jl
# self-test body (its test dir pointed at the scratch copy) in a fresh process,
# killed after 240 s. A case is red when that process does not exit 0.
const BASE = ARGS[1]      # the directory holding parallel_driver.jl and suite_structure.jl
const BODY = ARGS[2]      # a file holding the self-test (the core.jl section)
src = read(BODY, String)
body = src[findfirst("@testset \"The parallel gate's driver reports", src).start:end]
driver = read(joinpath(BASE, "parallel_driver.jl"), String)
cases = [
    ("control: the driver as written", nothing => nothing),
    ("a crash read as a failure: pw_verdict ignores the signal",
     "    r.termsignal != 0 && return :crashed\n" => ""),
    ("a stop that reaches the leader only and no sweep after it (either alone is covered by the other)",
     ["return ccall(:kill, Cint, (Cint, Cint), -getpid(p), sig) == 0" => "return ccall(:kill, Cint, (Cint, Cint), getpid(p), sig) == 0",
      "                    r.leftover = _pw_sweep_group(r.pid; grace=grace)\n" => "                    r.leftover = false\n"]),
    ("a duplicate counted once: exactly-once without its duplicate rule",
     "        elseif length(recs) > 1\n            push!(violations, \"reported \$(length(recs)) times: \$(label), by \$(join(first.(recs), \", \"))\")\n" => ""),
    ("a torn last line kept as a line: the cut check removed",
     "    cut === nothing || push!(out, [\"torn\", String(cut)])\n" => ""),
    ("a stopped file reported as ended: the include's error not rethrown",
     "        _pw_unit_failed(rep, err)\n        rethrow()\n" => "        _pw_unit_failed(rep, err)\n"),
    ("a keep-going red testset read as done: the red count dropped",
     "    rep.red += 1\n" => ""),
    ("a block's testsets not counted: the unit left unwrapped",
     "            unit = _pw_wrap_testsets(ex, rep, keep_going)\n" => "            unit = ex\n"),
    ("a file that stopped short reads as complete: the totals rule removed",
     "    if totals !== nothing\n" => "    if false\n"),
    ("F1: the unit inside a try and a call, as 69b1c1f wrapped it",
     "                        unit,\n" => "                        :(identity(try; \$unit; catch _e; rethrow(); end)),\n"),
    ("F9: a lane gate's answer guessed from the unit, not recorded",
     "                unit = Expr(:if, :(\$(_pw_gate)(\$rep, \$(unit.args[1]))), unit.args[2:end]...)\n" => ""),
    ("F3: what a worker leaves in its group not swept",
     "                    r.leftover = _pw_sweep_group(r.pid; grace=grace)\n" => "                    r.leftover = false\n"),
    ("F4: a worker that outlives its parent: the parent check removed",
     "        if ccall(:getppid, Cint, ()) != parent\n" => "        if false\n"),
    ("F6: a worker's prints held in its buffer: the flush removed",
     "            flush(stdout)\n            flush(stderr)\n" => ""),
    ("F7: a hang that keeps printing: the wall limit removed",
     "idle > idle_limit || wall > max_wall" => "idle > idle_limit"),
]
for (name, spec) in cases
    old, new = spec isa Pair ? (spec.first, spec.second) : (spec, nothing)
    dir = mktempdir()
    cp(joinpath(BASE, "suite_structure.jl"), joinpath(dir, "suite_structure.jl"))
    d = driver
    for (o, n) in (old === nothing ? Pair[] : old isa Vector ? old : [old => new])
        occursin(o, d) || error("injection anchor not found for: $name")
        d = replace(d, o => n; count=1)
    end
    write(joinpath(dir, "parallel_driver.jl"), d)
    script = joinpath(dir, "selftest.jl")
    write(script, "using Test\ninclude($(repr(joinpath(dir, "suite_structure.jl"))))\ninclude($(repr(joinpath(dir, "parallel_driver.jl"))))\n" *
                  replace(body, "joinpath(pkgdir(Octopus), \"test\")" => repr(dir)))
    buf = IOBuffer()
    t0 = time()
    p = run(pipeline(ignorestatus(Cmd(`$(Base.julia_cmd()) --startup-file=no $(script)`; detach=true)); stdout=buf, stderr=buf); wait=false)
    timer = Timer(240) do _
        process_running(p) && ccall(:kill, Cint, (Cint, Cint), -getpid(p), 9)
    end
    wait(p)
    close(timer)
    out = String(take!(buf))
    fails = unique([strip(replace(l, r"^.*driver reports[^:]*: " => "")) for l in split(out, '\n') if occursin(r"(Test Failed|Error During Test) at", l)])
    verdict = p.exitcode == 0 && p.termsignal == 0 ? "green" : (p.termsignal != 0 ? "RED (killed at 240 s: it hung)" : "RED")
    println("== ", name, ": ", verdict, ", ", round(time() - t0; digits=1), " s")
    foreach(l -> println("   ", l), first(fails, 4))
    rm(dir; recursive=true, force=true)
end
```

The gate-level demonstration, run from the repository with nothing else on the machine:

```bash
#!/bin/bash
# Gate-level red demonstration of the parallel driver (stage 1, 2026-12-05):
# four small suite files each get one temporary injection -- a failing testset,
# a worker that kills itself, a testset that never returns, a file that exits 0
# before its testsets -- and ONE parallel run over them must end red, naming
# each worker's verdict. The files are restored from copies taken first, and
# the restore is checked against git.
set -u
R=/cfs/ad/dxu/Library/Julia/Octopus
cd "$R"
OUT=result/gates/pgate1
BK=$(mktemp -d /tmp/octopus_red_demo_backup.XXXX)
for f in madx_expressions madx_geometry madx_reference madx_ptc; do cp test/suite/$f.jl "$BK/"; done
printf '\n@testset "RED DEMO: a failing testset" begin\n    @test 1 == 2\nend\n' >> test/suite/madx_expressions.jl
printf '\n@testset "RED DEMO: a worker that dies" begin\n    ccall(:kill, Cint, (Cint, Cint), getpid(), 9)\nend\n' >> test/suite/madx_geometry.jl
printf '\n@testset "RED DEMO: a testset that never returns" begin\n    sleep(10^6)\nend\n' >> test/suite/madx_reference.jl
{ printf 'exit(0)   # RED DEMO: a worker that ends before its testsets\n'; cat "$BK/madx_ptc.jl"; } > test/suite/madx_ptc.jl
date -u +%FT%TZ > $OUT/red_gate_demo_v2.start
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["parallel=5", "only=madx_expressions,madx_geometry,madx_reference,madx_ptc", "idle_limit=300"], julia_args=["--threads=4"])' > $OUT/red_gate_demo_v2.log 2>&1
echo "EXIT=$?" >> $OUT/red_gate_demo_v2.log
date -u +%FT%TZ >> $OUT/red_gate_demo_v2.log
for f in madx_expressions madx_geometry madx_reference madx_ptc; do cp "$BK/$f.jl" test/suite/$f.jl; done
git diff --quiet -- test/suite/madx_expressions.jl test/suite/madx_geometry.jl test/suite/madx_reference.jl test/suite/madx_ptc.jl && echo "RESTORED: the four files equal HEAD" >> $OUT/red_gate_demo_v2.log || echo "RESTORE MISMATCH" >> $OUT/red_gate_demo_v2.log
rm -rf "$BK"
```
