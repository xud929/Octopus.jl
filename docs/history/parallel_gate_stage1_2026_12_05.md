# The parallel gate, stage 1: the same checks, side by side (2026-12-05)

**Status (2026-12-05).** Implemented; the commit that carries this record also carries the
work. The gates on that commit's tree -- the sequential full gate and three parallel full
gates, CUDA active, with their comparison -- are section 4, filled by the gate-record commit
from the logs. Plan step 1 of the owner's decisions of 2026-12-04/05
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
- A worker (`worker=<file> report=<path>`, the parent's own arguments) is the sequential run of
  its one file: `Base.julia_cmd()` plus `--warn-overwrite=yes` and the thread layout, which
  `julia_cmd` does not reproduce and `Pkg.test` gives the test process; the test process's
  environment and working directory. It includes its file through a `mapexpr` that brackets
  every testset unit -- a top-level `@testset`, a lane-gated block, or any top-level block that
  runs a `@testset` -- with `start` and outcome lines in its report, sums the counts of every
  testset the unit runs at the top of the stack, rethrows a red unit's `TestSetException` (so a
  worker stops where the sequential suite stops), counts every top-level expression, and
  records its process facts.
- The accounting: each worker's verdict (`ok`; `failed`; `crashed`, a signal the driver did not
  send; `hung`, stopped after `idle_limit` seconds with no change to its log or report, SIGTERM
  to the group and SIGKILL after 30 s; `missing`, exit 0 without its complete report); its
  facts equal to the parent's (every integer field of `Base.JLOptions`, the threads, the load
  and depot paths, the active project, the working directory, `pathof(Octopus)`, whether CUDA
  is active); each testset unit of the selected files reported exactly once by the worker of
  its file under its title and kind; each finished file's count of top-level expressions equal
  to the parser's.
- `idle_limit=<seconds>` (a demonstration's shorter stop; default two hours, the silence a
  healthy worker never reaches: the longest silent stretch is one MPI launch or one CUDA-arm
  script under its own watchdog, 1800 and 900 s) and `keep_going=true` (a diagnostic: each
  worker records its red units and runs on; the worker still exits 1; never a gate).

**The self-test** in `core.jl`, "The parallel gate's driver reports a failing, a crashed, a hung
and a missing worker, and every testset not run exactly once" (30 assertions, about 12 s): real
julia workers run three small suite files through the driver's own include (one passing, with a
gated block, a `for` testset and a loop block holding two testsets; one failing its second
testset; one killing itself inside a testset) and the failing file again with `keep_going`;
shell workers fall silent (one leaving a background child that must die with it, one ignoring
SIGTERM) or exit 0 without a report; fabricated reports break each exactly-once and settings
rule; a title with a tab, a newline, a backslash, quotes and a non-ASCII letter survives the
report, and a torn last line is counted, not dropped.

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

## 3. Red first

- **The driver's self-test**, eight defects injected one at a time into a scratch copy of the
  driver, the self-test's body run standalone against it (no package load), the failing line
  read: a crash read as a failure (`pw_verdict` ignoring the signal) red at the verdict row; a
  stop that reaches the leader only (the signal to the pid, not the group) red at the child's
  survival; a duplicate counted once red at the fabricated duplicate; a torn last line kept red
  at the torn-line row; a red unit that does not stop its worker (no rethrow) red at
  exactly-once ("fail three" ran); a keep-going unit given two outcome lines red at the
  keep-going row; a block's testsets not counted (the unit unwrapped) red at the summed counts;
  the totals rule removed red at the short file. The control, the driver as written, green.
  Writing the keep-going row first found that very defect in the new keep-going path (a failed
  unit's catch returned `nothing`, and the closing bracket wrote a second outcome line).
- **The gate-level run** (07:28:28 to 07:34:53 UTC, `parallel=5` over four small files with one
  injection each, `idle_limit=300`, the four files restored from copies and checked equal to
  `HEAD` after): exit 1; `madx_ptc.jl` (an `exit(0)` before its testsets) `missing` after
  0.2 min; `madx_geometry.jl` (a self-kill inside a testset) `crashed`, signal 9, named inside
  "RED DEMO: a worker that dies"; `madx_expressions.jl` (`@test 1 == 2`) `failed`, exit 1;
  `madx_reference.jl` (a testset that never returns) stopped after 5.0 min without progress
  inside "RED DEMO: a testset that never returns", `hung`, signal 15; `core.jl` `ok`. The
  accounting testset 14 passed and 5 failed (the four verdicts and exactly-once, whose four
  violations named the crashed, the missing worker's two and the hung units), the run
  directory kept.
- **The two regrouping findings** of section 2 were red before their fixes, in the runs named
  there.

## 4. Equivalence, repeats and time

[the sequential full gate and three parallel full gates on the tree of the commit that carries
this record, CUDA active: each log's exit, rows, passes, failures, errors, broken marks and wall
time; `test/compare_gate_logs.jl` on the sequential log against each parallel log; filled by
the gate-record commit from the logs.]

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
- The driver's self-test, standalone after every driver edit: 30 of 30.

## 6. Not verified, and what remains

- [the gates: section 4.]
- CI runs the sequential form only; nothing here changes it before stage 2.
- The worker order is a derived proxy; measured per-file times would order better (stage 2,
  where every file is a worker).
- A testset inside a block that a gated unit holds is counted into its unit; exactly once is
  checked per top-level expression, and only the log comparison sees the inner rows.
- Stage 2 (plan step 3): the other eight peels and the three owed artifact testsets in one
  batch, CI as parallel jobs, the suite's RNG save and restore (U33-5), the default flipped.
