# Unit FXCI report: CI run 522's hang (the MPI seam's SIGTERM watchdog, its oversubscription)

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a37d7c79913197d08
Branch: fxci-s9b, created at the brief's base c9d57f8 (the worktree started at 76e8c4a on
worktree-agent-a37d7c79913197d08; c9d57f8 is a descendant on REPO's main, so a new branch was made there,
no reset/merge).

## Log (appended as work goes)

### 01:36-01:55 setup, probe, implementation
- Probe of the hypothesis (scratch /tmp/claude-octopus-s9b/FXCI/probe/stall_parent.jl, stall_child.jl,
  stall_child2.jl; logs sigterm_20.log, sigterm_compile_4r.log): MPICH 5.0.1 (MPI.jl's MPICH_jll artifact
  8bd6881e, the binary the suite's MPICH_jll.mpiexec() names), the CURRENT watchdog (Timer(20) -> kill(proc),
  SIGTERM) on a launch whose rank 0 blocks in MPI.Barrier: NO stall reproduced. 2 ranks, rank 1 sleeping:
  watchdog 20.2 s, mpiexec exit 20.4 s, wait(proc) returned 20.4 s. 4 ranks, ranks 1-3 compiling without end,
  pinned (taskset 0,1,64,65, 20 s only; NOTE: that overlapped the coordinator's pinned evidence run for ~25 s,
  later probes use other CPUs): returned 21.6 s. Hydra forwards SIGTERM to the ranks, the first rank to die
  (exit code 15, Julia's graceful exit, backtraces printed) makes hydra "CLEAN UP REMAINING PROCESSES".
  The ranks run in sessions of their own (sid = pid), children of hydra_pmi_proxy (its own session too).
- Mechanism found by reading Base (julia 1.12.4 base/process.jl:685): wait(proc) waits for the exit AND for
  the tasks copying the child's output into the IOBuffer (`syncd`), which end only when every holder of the
  pipe's write end (the proxy, the ranks) has closed it. So the old pattern is unbounded on two counts: SIGTERM
  that a process ignores or stalls on, and an output pipe held by descendants after the launcher exits.

### Item 1: the stall, reproduced red (status: done; the MPI form NOT reproduced, the class reproduced)
- MPI form, the coordinator's hypothesis (SIGTERM -> hydra -> ranks' graceful exit stalls): NOT reproduced in
  three probes (above: 2 ranks idle, 4 ranks compiling, both returned within 1.4 s of the 20 s bound). Hydra
  (MPICH 5.0.1) forwards SIGTERM, the first rank to exit (code 15) makes it clean up the rest.
- The coordinator's pinned run (taskset 0,1,64,65, 76e8c4a) observed read-only across the bound
  (/tmp/claude-octopus-s9b/FXCI/watch_ranks_2coreht.log, probe/watch_ranks.sh): the seam's launches started
  01:30:08; the 1- and 2-rank launches ended before 1719 s, the 3-rank balanced one between 1718 and 1732 s and
  the 4-rank one between 1742 and 1753 s: all six UNDER the 1800 s bound, so the watchdog never fired there (no
  SIGTERM state to read). Ranks at 1732 s: State R, 9 threads, nothing pending; mpiexec and proxy in do_poll.
- What CI 522's timing says (inference, stated as such): the driver stopped mpi.jl at 126.8 min = its 120 min
  idle limit + 6.8 min, i.e. the worker's log stopped moving about when the seam testset started (in the
  local pinned run the seam was running by 8-10 min). The seam prints its launch lines once all six launches
  return, so on the runner the six-launch asyncmap did not return within 120 min although each launch had an
  1800 s watchdog: the watchdog did not bound. (Discriminator, not available to this unit: CI 522's mpi.jl
  worker log; if it shows "MPI seam launch at ..." lines, the silence was in the PIC contract's legs
  instead, four legs of up to 1800 s each, which the old structure also allowed to exceed 7200 s.)
- The mechanism class, reproduced in Base and in the suite: `wait(proc)` (julia 1.12.4 base/process.jl:685)
  waits for the exit AND the output-copy tasks; the old watchdog only sends SIGTERM to the launcher, which a
  process may ignore or stall on, and nothing bounds the copy if a descendant holds the pipe.
  * Red, suite form (the control arm of the new core.jl testset "The bounded wait stops a launched process
    that ignores SIGTERM, ..."): a launcher `sh -c "trap '' TERM; setsid sleep 600 & ...; wait"` (its child
    in a session of its own holding the pipe, as a rank under hydra), SIGTERM as the old watchdog sent:
    the wait has not returned 5 s later, the launcher and its child alive (asserted, passes = the old
    pattern is unbounded); then `Octopus._wait_or_kill(proc, 2.0)`: back at 2.0 s + under 1 s, killed,
    `stopped == 2`, child gone (asserted).
  * Red, the PIC contract's leg on the BASE tree c9d57f8 (scratch probe/contract_timeout_probe.jl, log
    /tmp/claude-octopus-s9b/FXCI/contract_timeout_red_base.log): `_mpi_pic_contract_launch` with
    timeout=3.0 and the SIGTERM-ignoring launcher: still blocked at 36.4 s, the launcher (pid 743756) and its
    `sleep 600` (743757) alive, killed by the outer `timeout -s KILL 45`. Green on FXCI's tree
    (contract_timeout_green_fxci.log): "the leg's launch returned after 3.9 s: ok = false; ... killed by the
    watchdog after 3.0 s (SIGKILL to the launcher and 1 descendant(s))".

### Item 2: one bounded wait, every watchdog through it (status: done)
- `Octopus._wait_or_kill(proc, limit; grace=30.0)` and `_process_descendants(root)`, src/contracts/Contracts.jl
  (above `_mpi_pic_contract_launch`): waits on `wait(proc)` (exit + output copy) raced with a Timer; past
  the bound it reads the launcher's descendant tree from /proc by parent id BEFORE anything dies (hydra's
  proxy and ranks run in sessions of their own, so a process-group signal would miss them; the driver's own
  comment near parallel_driver.jl:420 relies on the proxy SIGKILLing ranks once mpiexec dies, this does not
  rely on it), SIGKILLs the launcher and every descendant, then waits at most `grace` more for the output
  copy. Never SIGTERM. Returns (; ok, killed, ended, seconds, stopped, message); callers read `ok`, never
  `success(proc)` (which waits again). Off Linux the tree is the launcher alone (stated).
- The suite's helper `wait_or_kill(proc, limit; label, out)` (test/suite/common.jl): prints
  "    WATCHDOG: <label>: killed by the watchdog after N s (SIGKILL to the launcher and k descendant(s))"
  and appends the same line to the capture buffer, so every caller's existing `@info ... out=last(raw)`
  failure report carries it, and the caller's existing `@test ok` fails.
- Sites routed (the parser sweep below found exactly these 7 on c9d57f8, /tmp/claude-octopus-s9b/FXCI/
  sweep_on_base_c9d57f8.log; 0 on FXCI's tree, sweep_on_fxci.log):
  src/contracts/Contracts.jl:3683 (PIC multi-process contract's leg; `timeout` keeps its meaning, the killed
  leg's output ends with the watchdog's line), test/suite/mpi.jl:1394 (the seam) and :2682 (the harnesses),
  test/suite/turn_modulation.jl:3966, test/suite/examples_validation.jl:105, test/suite/cuda_validation.jl:195,
  profiling/crab_cavity_noise_backends.jl:383 (now `import Octopus` and `Octopus._wait_or_kill`; its
  `timed_out` is `killed`). Also bounded (no watchdog before): examples_validation.jl's OCTOPUS_MP refusal
  launches (a bare `wait(p)`; now 600 s, `@test !waited.killed && !waited.ok`).
- Left as is, and why: `_ra_stop_watcher` (src/tasks/RunArtifact.jl:2286) already escalates SIGTERM ->
  SIGKILL with bounded waits, and its SIGTERM is the documented stop of a shell watcher whose trap reaps its
  `sleep`; `_ra_await_watcher`'s Timer only notifies. mpi.jl's polling launches (the SIGTERM-in-a-collective
  test ~2883, the prepare broadcast ~3077 `hung && kill(proc, SIGKILL)`, the heartbeat test ~3201/3217) already
  bound by polling and SIGKILL. Unbounded bare `wait(proc)` on short subprocesses remain in files this unit
  did not otherwise touch (core.jl:485, contracts_metadata.jl:879/976/1019, beam_core.jl:2602/2705,
  artifact_observers.jl:3471); the parallel driver's idle limit is their only bound (proposed row below).
- Tripwire, core.jl "No watchdog sends a launched process SIGTERM: a Timer callback that kills uses SIGKILL
  (CI run 522)": every .jl under src, ext, test, validation, profiling, examples (248 files) through
  Meta.parseall; a `Timer` with a `do` callback or a `->` argument whose body calls `kill(p)`,
  `kill(p, SIGTERM|Base.SIGTERM|15)` or `ccall(:kill, ..., SIGTERM|15)` fails by file:line. Floors: >= 200
  files, >= 2 Timer sites in Contracts.jl (the helper's own, which kill nothing). Synthetic: 5 soft-kill
  spellings flagged, SIGKILL and a notify-only timer not, a kill outside a Timer not this sweep's.
  Red on a synthetic reintroduction in the tree (the old watchdog re-added at turn_modulation.jl after the
  routed call, then restored): `Evaluated: ["test/suite/turn_modulation.jl:3967"] == String[]`
  (/tmp/claude-octopus-s9b/FXCI/extract_sweep_red_reintroduced.log); green 11/11 (extract_sweep_green.log).
  Stated limit: a callback passed by name is not followed (the tree has none).
- The contract's `timeout` at its consumer: new contracts_metadata.jl testset "The multi-process PIC
  contract's timeout bounds a leg whose launcher ignores SIGTERM, and the leg fails by the watchdog's line
  (plan step 9b)": validate(n_particles=256, turns=1, ranks=(1,), timeout=3.0, mpiexec=`sh -c "trap '' TERM;
  sleep 600"`): status :failed, mpi_1_status :failed, message contains "killed by the watchdog after 3.0 s";
  5/5 extracted in 62 s (extract_contract_timeout_green.log). Red on c9d57f8: the leg never returns (item 1).
  The contract's fields have no ConfigurationOptionMeta entry (contracts are not in the public-configuration
  registry: grep finds `timeout` only in Contracts.jl), so there is no metadata to update; this testset is
  the first test that the field is effective.
- The new wait on a real MPICH launch (scratch probe/mpi_bounded.jl, log /tmp/claude-octopus-s9b/FXCI/
  mpi_bounded_fxci.log): 4 ranks, rank 0 in Barrier, ranks 1-3 compiling without end, bound 20 s: back at
  20.09 s, killed, stopped = 6 (mpiexec, hydra_pmi_proxy, 4 ranks), nothing left 2 s later.
- The coordinator's 2-core+SMT run of 76e8c4a finished (its log): no hang; launches 1662.6 / 1691.6 /
  1749.5 / 1725.2 / 1704.1 s (3-rank default 58 s, non-zero by design), seam wall 1750 s, 50 s under the
  1800 s bound; mpi.jl 52.1 min, the seam testset 37m13s. On CI's runner (slower cores) a launch crossing
  1800 s is expected, after which the old watchdog's SIGTERM is all that bounds it. This unit did NOT
  reproduce a stall after that SIGTERM with MPICH (three probes, all exited within 1.4 s): the post-SIGTERM
  mechanism on the runner stays unshown (see "not verified"); the fix does not depend on which mechanism
  it was, because SIGKILL to the whole tree plus a bounded output wait covers SIGTERM ignored, a graceful
  exit stalled, and a pipe held open, and the launches no longer oversubscribe.

### Item 3: the seam's concurrency from the CPUs this process may use (status: done)
- `_available_cpus()` (common.jl) = libuv's `uv_available_parallelism` (honours the affinity mask; prints 4
  under taskset 2,3,66,67 where Sys.CPU_THREADS = 128); `_subprocess_slots()` now reads it too (examples and
  CUDA-arm scripts: unchanged on the unpinned gate host, one at a time when pinned to 4).
- `_side_by_side(f, items, weights; budget)` (mpi.jl, file level, with its own testset "Side-by-side
  launches keep the running weight within the CPU budget, one at a time when each fills it", 8/8): an item
  starts in list order once the running weights plus its own fit the budget, or alone when nothing runs.
  The seam's weights are ranks x threads (`threads_per_rank = 2`, now the one variable the child's
  `--threads` reads too), the budget `_available_cpus()`. The plan is printed first; each launch prints a
  line when it ends (the worker's log moves during a slow seam); each PIC contract validate prints a line
  before and after (its four legs were up to 4 x 1800 s silent).
- Measured, CUDA hidden, pinned to 2 cores + SMT (CI's shape):
  | tree | pinning | 1 | 2 | 4 | 3b | 2b | 3d | seam wall | max launch / bound |
  |---|---|---|---|---|---|---|---|---|---|
  | 76e8c4a (coordinator) | 0,1,64,65 | 1662.6 | 1691.6 | 1749.5 | 1725.2 | 1704.1 | 58 | 1750 s | 0.97 |
  | FXCI | 2,3,66,67 | 334.4 | 340.2 | 533.4 | 505.4 | 332.0 | 13.2 | 2059.0 s | 0.30 |
  (seconds; FXCI log: /tmp/claude-octopus-s9b/FXCI/only_mpi_pinned_2coreht.log, worker log in its run
  directory). The plan line read: "6 launches of 2, 4, 8, 6, 4, 6 rank threads (30 in all); 4 CPUs
  available to this process (Sys.CPU_THREADS = 128): at most 4 rank threads at once".
  The seam's wall grew 18 % on four CPUs (the launches now run one at a time: no pair fits a budget of 4
  besides none), but every launch sits at 30 % of its bound instead of 97 %; on a slower runner the old
  shape crossed the bound, the new one has a factor of 3.4 left.
- The pinned only=mpi run, CI's shape (2,3,66,67, CUDA hidden), on c9d57f8 + this unit's changes (the
  committed tree): EXIT 0 at 08:13:32Z; mpi.jl ended ok after 56.7 min (coordinator's 76e8c4a pinned: 52.1);
  the accounting testset "Parallel gate: every worker ran its file ..." 10/10; "The multi-process seam runs
  under an MPI launcher" 2882/2882 in 42m08.5s (76e8c4a: 37m13s), its PIC contract validates 198.6 s
  (ranks 1,2) and 227.8 s (ranks 1,3 balanced); harnesses 13/13, SIGTERM-in-collective 8/8, prepare refusal
  25/25, heartbeat ok; core.jl ok 5.8 min with both new core testsets (11/11, 10/10) and the driver's
  self-test (60/60, 93/93). No WATCHDOG line but the synthetic one of core.jl's own test.

### Neighbours re-walked
- Every `Timer(` and `kill(` in src, ext, test, validation, profiling, examples (grep, then the parser sweep):
  the 7 watchdogs routed; `_ra_stop_watcher`/`_ra_await_watcher` (RunArtifact.jl) left, already escalating
  to SIGKILL; core.jl's driver self-test kills (fixtures, deliberate signals) and artifact_observers.jl's
  deliberate SIGTERM/SIGKILL tests are not watchdogs; mpi.jl's polling launches already SIGKILL.
- Name sharing in the seam testset: the closure `run_ranks` runs in six concurrent tasks; its new local is
  named `waited` (a `w` is assigned elsewhere in the testset's scope, which would have made it one shared,
  boxed variable across the tasks). The pre-existing locals (proc, out, dir, receipts...) checked: none is
  assigned in the testset's own scope.
- `Sys.CPU_THREADS` elsewhere: test/runtests.jl:137/356 derive the parallel driver's default workers from
  it, so a pinned run oversubscribes (both pinned runs printed "128 threads ... = 8" workers on 4 CPUs).
  Not changed (the driver's printed derivation and docs/design/testing_lanes.md 6.1 state the formula);
  proposed row below.
- The parallel driver's group sweep and group watch (parallel_driver.jl ~420, ~590) rely on hydra's proxy
  SIGKILLing ranks once mpiexec dies; `_wait_or_kill` does not rely on it (tree by ppid); the driver's
  reliance stands, measured in plan step 5b (R2-1).
- `_wait_or_kill` edge: past the bound with the launcher already exited but its output held by a re-parented
  process, nothing is killed (the tree is gone), the wait gives up after `grace` with the message saying so
  and `ended = false`; callers then read `ok` and never `success(proc)`. Not exercised by a test (stated).

### Checks run (all on c9d57f8 + the unit's changes)
- Extracted (/tmp/claude-octopus-s9b/FXCI/extract_sweeps1.log): "No method grows a Core.Box outside the
  argued allowlist" 5/5, "No docstring is detached by comment lines" 11/11, "Every export is documented" 1/1,
  "Architecture integrity" 49/49, the sweep 11/11, the bounded wait 10/10, side-by-side 8/8; the contract's
  timeout testset 5/5 (extract_contract_timeout_green.log).
- Parse check (`Meta.parseall`, no :incomplete/:error) of every edited file.
- only=mpi pinned, CUDA hidden: green (above).

### What was NOT verified
- The post-SIGTERM stall on CI's runner itself: three MPICH probes here exited within 1.4 s of the SIGTERM,
  and the coordinator's pinned run never reached the bound. Which of (a) a rank's graceful exit stalling
  under load, (b) the output pipe held by a descendant, (c) something else kept CI 522's seam from returning
  is inferred from the timing, not shown. CI 522's mpi.jl worker log (token-gated) would discriminate.
- The new code on CI's runner (only on this host, pinned to 2 cores + SMT; CI's cores are slower).
- `_wait_or_kill` off Linux (the tree is the launcher alone; no non-Linux host here).
- The profiling driver end to end (parse-checked and swept only; it is opt-in and hours long).
- The full gate (not this unit's; the coordinator's).

### Proposed text (the coordinator decides; this unit edits none of these files)
- docs/todo.md, the row "CI run 522: the MPI seam hung on the runner": close as "fixed (plan step 9b, unit
  FXCI): every watchdog (seven sites, the PIC multi-process contract's leg included) now goes through
  `Octopus._wait_or_kill`, SIGKILL to the launcher and its descendant tree past the bound and a bounded wait
  for the output copy, never SIGTERM; a parser tripwire in core.jl forbids a Timer that kills with SIGTERM.
  The seam's launches run as many side by side as their ranks' threads fit the CPUs the process may use
  (`uv_available_parallelism`): six at once on the gate host, one at a time on four CPUs. Pinned to 2 cores
  + SMT: every launch 332-533 s (30 % of the 1800 s bound; 76e8c4a: 1662-1750 s, 97 %), seam 2059 s (1750),
  mpi.jl 56.7 min (52.1), green. The post-SIGTERM mechanism on the runner was not reproduced (three MPICH
  probes exited within 1.4 s); the fix covers SIGTERM ignored, a stalled graceful exit and a held pipe."
- New todo row, "The parallel driver's default workers ignore the CPU affinity": test/runtests.jl:137 derives
  the workers from `Sys.CPU_THREADS` (128 under `taskset -c 0-3`), so a pinned or cgroup-limited run starts
  8 workers on 4 CPUs; `uv_available_parallelism` (the suite's `_available_cpus()`) is the count. On CI both
  are 4 today. (The printed derivation and docs/design/testing_lanes.md 6.1 name the formula: change together.)
- New todo row, "Short subprocesses waited on without a bound": core.jl:485, contracts_metadata.jl:879/976/
  1019, beam_core.jl:2602/2705, artifact_observers.jl:3471 call a bare `wait(proc)`; the parallel driver's
  2 h idle limit is their only bound; route them through `wait_or_kill` with a stated bound.
- New todo row (owner's choice, measured): on four CPUs the seam now runs its launches one at a time (seam
  +18 %, mpi.jl +4.6 min pinned here, probably more on CI where mpi.jl is shard 1's long pole). The weight is
  ranks x threads as briefed; ranks alone (a rank busy-polls on one thread while its peer works) would let
  the 1-rank and 2-rank launches overlap on four CPUs. Not applied: no measurement of that rule.
- docs/design/testing_lanes.md section 6, "Inside the workers, side by side" (as landed): "The MPI seam's six
  launches (each its own launcher, receipt directory and artifact directory, F-223) run side by side as far
  as their ranks' threads fit the CPUs the worker may use (`_available_cpus()`, the affinity mask's count;
  plan step 9b): all six on the gate host, one at a time on a four-CPU runner; and the example scripts and
  harnesses (`_subprocess_slots()` at a time, from the same count; an 1800 s bound per script, SIGKILL to the
  script and its tree past it, `wait_or_kill`)."
- Batch record: the table of item 3 with its sources (FXCI: /tmp/claude-octopus-s9b/FXCI/only_mpi_pinned_
  2coreht.log and the worker log; 76e8c4a: result/step9b_2026_12_09/gates/only_mpi_2coreht_76e8c4a.log;
  unpinned before: result/step9c_2026_12_09/gates/full_gate_b6c80f2.log, seam 481.9 s wall, CUDA active,
  8 workers) and item 1's red/green (copy the scratch logs named above into the record's evidence directory).

### Lessons for experiences.md (only what this work taught)
- "`wait(proc)` waits for the output too": a process run with its output into an IOBuffer is waited on until
  every holder of the pipe's write end has closed it (Base.process.jl, `syncd`), so a watchdog that ends the
  launcher does not bound the wait while a descendant (an MPI rank in a session of its own) lives. How to
  apply: bound a launch with `_wait_or_kill`, which SIGKILLs the launcher's whole tree read from /proc and
  bounds the output copy; read `ok` from it, never `success(proc)` after a kill.
- "A count of CPUs is the affinity mask's, not the machine's": `Sys.CPU_THREADS` printed 128 under
  `taskset -c 2,3,66,67`; libuv's `uv_available_parallelism` printed 4. How to apply: derive any
  side-by-side count from `_available_cpus()`; a pinned reproduction of a small runner is only faithful if
  the code under test reads the mask.
- "A silent testset is bounded by the sum of its bounds": the seam testset could be silent for its launches
  plus four contract legs of 1800 s each, more than the driver's 2 h idle limit with no hang at all. How to
  apply: a testset that waits on several bounded launches prints a line as each ends.

### Questions for the owner
- The seam's weight rule on small machines (ranks x threads, as briefed, gives one launch at a time on four
  CPUs; ranks alone would overlap more): keep, or measure the alternative?
- Combined run, unpinned, CUDA active, under the suite and GPU locks:
  `only=core,contracts_metadata,turn_modulation,examples_validation,cuda_validation,mpi`
  (/tmp/claude-octopus-s9b/FXCI/only_changed_files_cuda.log): EXIT 0 at 08:43:17Z; every worker ok (core 5.7,
  examples_validation 8.1, turn_modulation 13.6, contracts_metadata 21.9, cuda_validation 28.4, mpi 29.0 min);
  accounting 22/22. New/changed: the contract-timeout testset 5/5 (3.7 s), the sweep 11/11, the bounded wait
  10/10, side-by-side 8/8, the seam 2883/2883 in 14m46s, harnesses 13/13, examples 28/28 ("10 scripts, 4 at a
  time"), OCTOPUS_MP refusals 13/13, CUDA arm 275/275 ("27 scripts, 4 at a time"), the turn-modulation probe's
  MPI arm green (its worker ok). Unpinned seam: plan "128 CPUs available ... at most 128 rank threads at
  once", all six at once, launches 350.7/359.1/381.2/380.5/365.2/12.9 s, 382.1 s wall (b6c80f2's full gate,
  8 workers, CUDA active: 481.9 s): no slowdown on the big machine. PIC contract validates 269.6 s and 190.9 s.

### Commit
- bd2c355 on branch fxci-s9b (parent c9d57f8), "fix(tests): every watchdog sigkills the launcher and its tree,
  and the mpi seam runs as many launches as the cpus hold"; `git status --porcelain` empty afterwards
  (LocalPreferences.toml untracked and ignored). The suite runs above read exactly this tree (no edit after
  they started; the core.jl race fix landed before the pinned run took the lock).
- Scratch kept: probe/ (stall_*, contract_timeout_probe.jl, mpi_bounded.jl, sweep_fns.jl, watch_*.sh), all
  logs named above. The base tree copy used for the red was deleted (66 MB). No background loops left.

## Second task: R2-2, R2-4 (base f362710, branch fxci-s9b moved there with `git checkout -B fxci-s9b f362710`)

### R2-2: the launcher already exited, an orphan holds the output pipe (status: done)
- Change, src/contracts/Contracts.jl: `_wait_or_kill` now reads the output pipes at its start
  (`_process_output_pipes`: the read ends of the copy tasks Base keeps on the Process, `proc.syncd`, as
  `pipe:[inode]` links of /proc/self/fd, plus the launcher's fd 1/2 while it runs) and past the bound calls the
  new `_kill_and_wait(proc; grace, pipes)`: SIGKILL to the launcher's tree if it runs (as before), then SIGKILL
  to every process of THIS user (uid from /proc/<pid> ownership), other than this one and the tree just killed,
  whose /proc/<pid>/fd holds one of those pipes (`_pipe_holders`): no group, no name. Then the bounded grace.
  Results now `(; ok, timed_out, killed, ended, seconds, stopped, holders, message)`: `timed_out` = the bound
  passed; `killed` = a SIGKILL was actually sent. The message is worded by what happened, e.g. "killed by the
  watchdog after 2.0 s: the launcher had exited (code 0); its output was held open by pid(s) N, SIGKILLed", or
  "... the launcher (pid P) was running, SIGKILL to it and k descendant(s)", or "stopped by the watchdog ..."
  with "its output was still open G s later (...)" when nothing could be stopped.
  Callers moved to `timed_out` where they meant "the watchdog fired": common.jl `wait_or_kill`, the contract's
  leg, the profiling driver, examples_validation.jl's refusal launches; cuda_validation.jl's status line keeps
  `killed` (its words are "killed by the watchdog", now exact).
- Red on f362710 (the reviewer's probe /tmp/claude-octopus-s9b/R2/probes/held.jl, copied to
  /tmp/claude-octopus-s9b/FXCI/probe/held.jl; log r2_2_held_base_f362710.log): returned after 5.34 s,
  killed = true, stopped = 0, ended = false, "SIGKILL to the launcher and 0 descendant(s) ...", holder still
  alive. Green on this tree (r2_2_held_fxci.log): 2.55 s, timed_out, killed, ended, stopped = 1,
  holders = [pid], "the launcher had exited (code 0); its output was held open by pid(s) ..., SIGKILLed",
  holder gone.
- Suite test (core.jl, inside "The bounded wait stops a launched process that ignores SIGTERM, ..."; 20/20
  extracted, r2_extract1.log): the held-pipe case (the holder writes its own pid; `finally` SIGKILLs it whatever
  the assertions read): exact message, holders == [holder], stopped == 1, under 7.5 s, holder gone; and a
  `_kill_and_wait` case (stop on purpose: launcher + child in its own session, both gone).

### R2-4: the four hand-written kill-then-wait stops of mpi.jl (status: done)
- Routed: the prepare broadcast's poll-to-900-s + `kill(proc, SIGKILL)` + `wait(proc)` is now
  `wait_or_kill(proc, 900; label, out)` (`hung = waited.timed_out`, `waited.ok` for `success(proc)`); the three
  deliberate stops (the SIGTERM-in-a-collective test's `stop_launch()`, the heartbeat test's two) call
  `Octopus._kill_and_wait(proc)` (bounded; the launcher's tree and any holder of the output).
- New core.jl tripwire "No scope waits bare on a process it killed: a stop goes through
  Octopus._kill_and_wait, or is exempt by name with its reason (plan step 9b, review lead R2-4)": every .jl of
  src, ext, test, validation, profiling, examples through the parser; a function, `->` or top-level unit that
  calls `kill(x, ...)` and a one-argument `wait(x)` on the same expression fails, unless the unit is on the
  argued exemption list (5 units: the bounded-wait testset's control arm; four artifact_observers.jl lock
  testsets whose killed processes are single Julia children or sleeps with devnull or no descendants; each
  exemption must still match a site, with a reason over 60 characters). Census on f362710 before the routing
  (/tmp/claude-octopus-s9b/FXCI/killwait_census_f362710.log): the three mpi.jl units plus those five.
  Synthetic: three spellings flagged, a wait on another process and the helper not. Red on a synthetic
  reintroduction (one heartbeat-test stop reverted, then restored; r2_4_red_reintroduced.log): `Evaluated:
  ["test/suite/mpi.jl | Under the internal MPI heartbeat switch ... | proc"]`. Green 12/12 (r2_extract1.log).
  Stated limits: spelling match within one scope; a bare wait with no kill (short subprocesses) is not
  this sweep's (the earlier proposed todo row stands).
- Extracted green on this tree: the two new/changed core testsets, the SIGTERM sweep 11/11, Core.Box 5/5,
  detached docstrings 11/11, exports 1/1, the contract-timeout testset 5/5.
- Suite run (/tmp/claude-octopus-s9b/FXCI/only_r2_changed.log): `only=core,mpi,examples_validation,
  contracts_metadata`, unpinned, CUDA hidden (the GPU lock was the coordinator's), suite lock: EXIT 0 at
  12:02:01Z; core 5.7, examples_validation 7.1, contracts_metadata 18.2, mpi.jl 27.2 min, all ok; accounting
  16/16; the seam 2882/2882, harnesses 13/13, SIGTERM-in-collective 8/8 (release 0.2 s after the signal),
  prepare broadcast and heartbeat testsets green ("launch at 3 ranks exited after 78.8 s"), the new tripwire
  12/12, the bounded wait 20/20, the contract timeout 5/5, OCTOPUS_MP refusals 13/13.
- Not run this time: only=cuda_validation and only=turn_modulation (files not changed by this task;
  cuda_validation.jl's `waited.killed` status line now means "a SIGKILL was sent", which is what it prints).
- Commit: e07aea0 on fxci-s9b (parent f362710); `git status --porcelain` empty. Scratch: probe/held.jl,
  probe/killwait_scan.jl, killwait_census_f362710.log, r2_* logs. No background loops left.
