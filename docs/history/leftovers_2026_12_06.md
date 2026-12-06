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

**Not reproduced here.** The probe (`evidence/probe_pdeathsig.jl`, the self-test's load case timed
from the parent's death to the worker's exit) on the unfixed driver: 0.12 to 0.15 s (4 runs each,
Julia 1.12.4 and 1.12.7, CI's version, with `Pkg.test`'s flags, idle 128-core host); 0.1 to 0.3 s in
30 runs pinned to 4 CPUs beside 4 spinning shells. The cause on the runner is not confirmed: the
30 s suspension fallback (an exit just after the test's 30 s wait) and a stalled graceful exit both
fit the evidence. The fix does not depend on which.

**The fix** (`test/parallel_driver.jl`), with item (q) (the owner's answer of 2026-12-06 to plan step
4's question 10, "keep the parent watch for the worker's whole life, with the exit hook that stops
child process groups"), moved from the test-infrastructure unit to this stage because it changes the
same two functions:
- During the package loads the kernel's signal is **SIGKILL**: it needs nothing from Julia's runtime,
  and a loading worker has no children to clean up. Fixed probe: 0.02 to 0.05 s.
- After the loads the watch is kept for the worker's whole life with **SIGTERM**, and the
  housekeeping registers, before the switch, an exit hook (`_pw_orphan_exit`) that, when the parent
  is gone, sends SIGKILL to the process group of each child the worker started in a group of its own,
  then to its own group, itself included. Registered after the loads, it runs before every exit hook
  a package load registered (Julia runs them last registered first), so such a hook cannot stall the
  stop. With the parent alive it does nothing: what a worker leaves at an ordinary exit stays for the
  parent's leftover sweep to stop and report.
- The housekeeping task's own check stays the backstop: its SIGTERM to the group is a second exit
  request, which Julia turns into an exit at once. Not covered: a worker whose graceful exit stalls
  before the hooks while its main task never yields.
- A unit with no literal title is named by its kind in the exactly-once violations (`core.jl unit 22
  (a block with no literal title)`, where run 515's join printed `""`).

**Loud next time.** `.github/ci_core_report.sh` emits a "Failed assertions (the first three)"
annotation (each `Test Failed at` / `Error During Test at` block to its stack trace, paths cut to the
repository's); on run 515's log it names `test/suite/core.jl:1219`, the expression and its value. A
self-test wait that times out prints the process's `/proc` state (signal masks, threads) and its log.

**Red, then green** (the self-test extracted, `evidence/selftest_*.log`): against the unfixed driver
(with only the reader `_pw_parent_death_signal_now` appended) 7 failed: the loading worker outlived its
parent past 30 s (an exit hook that never returns stands in for the stalled graceful exit), the
kernel held signal 15 during the load and 0 after it, a worker spinning after its loads outlived its
parent past 120 s with both its children, its hook never ran, and the unnamed block's label. Against
the fix: 58 passed.

**Documents.** `docs/design/testing_lanes.md` section 6 (the worker's watch), `test/runtests.jl`'s
comments, the lesson "Julia's first SIGTERM is a graceful exit that can stall; a kernel watch that
must stop uses SIGKILL" (`docs/experiences.md`).
