# Plan step 5b: CI run 515's red and the leftovers of plan steps 4 and 5 (2026-12-06)

**Status (2026-12-06): in progress.** Plan step 5b of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md)), carried out under the handoff the owner approved on
2026-12-06 in one interview (`../HANDOFF.md`, section 8): CI run 515's red first, then the row
"Plan step 4's leftovers" (`../todo.md`), items (a)-(v) less the closed (c) and (d)'s Green code,
with (r)-(u) all carried out (the owner's answer). The setup the owner chose: the coordinator makes
the CI 515 fix first, since it shares the driver's files with item (q), and hands every unit that
commit as its base; then four worktree units by area; then an independent review.

Probes, logs and unit reports are kept untracked under `result/plan5b_2026_12_06/` (the owner's
usefulness rule of 2026-09-15); every number below is quoted with its source there.

## 1. CI run 515 and item (q): the kernel's parent watch

**What was red.** CI run 515 (id 47706628554, on `a3f48a1`, 2026-12-06T22:26Z), shard 5 (job
146262540169): `core.jl` failed after 4.9 min in "The parallel gate's driver reports a failing, a
crashed, a hung and a missing worker, and every testset not run exactly once", at
`test/suite/core.jl:1219` of that tree:

    Expression: timedwait(() -> gone(lpid), 30.0; pollint = 0.2) === :ok
     Evaluated: timed_out === ok

the self-test's worker that never yields (standing in for one loading its packages), its parent
shell killed, was still alive 30 s later. The testset took 53.5 s against 20.2 s locally, which is
the 30 s wait run out. The join's four violations follow from it (`core.jl` ended failed; units 21-23
not run, unit 22 a top-level block with no title). The public check-run annotations named the testset
but not the assertion; the owner downloaded the job log (`result/plan5b_2026_12_06/ci515/`,
`shard5_job146262540169.log`; an excerpt in `evidence/`).

**What the watch did.** `pw_worker_parent_watch` asked the kernel for SIGTERM on the parent's death
(`prctl(PR_SET_PDEATHSIG)`); `pw_worker_housekeeping` withdrew it after the loads. Julia 1.12.7's
signal listener (`src/signals-unix.c`) answers a first SIGTERM with a graceful exit on thread 0: a
backtrace of every thread, then the exit hooks and the event loop's teardown; it waits up to 30 s to
suspend thread 0 before it raises the signal itself, and its own comment says the exit "can get stuck
if it happens at an unfortunate spot in thread 0"; only a second exit request forces it. The kernel
sends the parent-death signal once.

**Not reproduced idle.** The probe (`result/plan5b_2026_12_06/ci515/evidence/probe_pdeathsig.jl`,
the self-test's load case timed from the parent's death to the worker's exit) on the unfixed
driver: 0.12 to 0.15 s (4 runs each,
Julia 1.12.4 and 1.12.7, CI's version, with `Pkg.test`'s flags, idle 128-core host); 0.1 to 0.3 s in
30 runs pinned to 4 CPUs beside 4 spinning shells. Under the load of four units the graceful exit
stalled here too (the first form, below). The fix does not depend on which of Julia's two delays
(the 30 s suspension fallback, a stall) the runner met.

**The fix** (`test/parallel_driver.jl`), with item (q) (the owner's answer of 2026-12-06 to plan step
4's question 10, "keep the parent watch for the worker's whole life, with the exit hook that stops
child process groups"), moved from the test-infrastructure unit to the coordinator because it changes
the same two functions. It took two forms:
- **First form** (`93ecfd4`): SIGKILL during the loads; after them SIGTERM for the rest of the
  worker's life and an exit hook (`_pw_orphan_exit`) that, with the parent gone, stopped the worker's
  process groups. Under the load of four units on this host (unit E's `only=lattice_machine` run, its
  worker log `/tmp/claude-octopus-plan5b/E/tmp/octopus_parallel_gate_JUOYA8/02_core/log.txt`) the
  self-test's whole-life worker, its parent killed, printed Julia's "signal 15: Terminated" backtrace,
  then slept with its main thread in a futex wait (`/proc`: state S, `wchan futex_wait_queue`, no
  signal pending) and never reached the hook: still there after 120 s, its child with it. The
  graceful exit stalls on this host too, before the exit hooks.
- **Second form** (this batch's later commit): the kernel's signal is **SIGKILL for the worker's
  whole life** (`pw_worker_parent_watch`, before the loads; the housekeeping no longer changes it).
  The children are the **group watch**'s (`_pw_start_group_watch`, started by the housekeeping after
  the loads): a POSIX shell process in a session of its own that reads `/proc/<pid>/stat` of the
  worker and the parent once a second and, once the parent is gone, sends SIGKILL to the worker's
  process group. Every child the suite starts runs in that group (no suite file starts one in a group
  of its own; the driver's self-test is the one exception, `rg "detach"`). With the parent alive the
  watch only follows the worker out, so what a worker leaves at an ordinary exit stays for the
  parent's leftover sweep to stop and report; in its own session the watch is not counted there. No
  Julia code is in the path. The owner's wording named an exit hook; the measurement above is why the
  mechanism is a separate process instead. The housekeeping task's own check stays, the watch off
  Linux.
- A unit with no literal title is named by its kind in the exactly-once violations (`core.jl unit 22
  (a block with no literal title)`, where run 515's join printed `""`).

**Loud next time.** `.github/ci_core_report.sh` emits a "Failed assertions (the first three)"
annotation (each `Test Failed at` / `Error During Test at` block to its stack trace, paths cut to the
repository's); on run 515's log it names `test/suite/core.jl:1219`, the expression and its value. A
self-test wait that times out prints the process's `/proc` state (signal masks, threads) and its log.

**Red, then green** (the self-test extracted; logs under `result/plan5b_2026_12_06/ci515/`): against
the unfixed driver (`a3f48a1`, with only the reader `_pw_parent_death_signal_now` appended) 7 failed:
the loading worker outlived its parent past 30 s (an exit hook that never returns stands in for the
stalled graceful exit), the kernel held signal 15 during the load and 0 after it, a worker spinning
after its loads outlived its parent past 120 s with its children, and the unnamed block's label. The
first form passed 58 alone and stalled under load as above. The second form: 59 passed alone and 59 in
each of four concurrent runs (load average 4 to 7), the whole-life worker gone at once and its child
and the group watch within the next second; a worker ending with its parent alive leaves its child and
its watch follows it out; no watch or child left behind afterwards.

**Documents.** `docs/design/testing_lanes.md` section 6 (the worker's watch), `test/runtests.jl`'s
comments, the lesson "Julia's first SIGTERM is a graceful exit that can stall; a kernel watch that
must stop uses SIGKILL" (`docs/experiences.md`).
