# Processes, locks and recovery

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L3383 -->
## A cancelled Julia process runs `atexit` hooks, not `finally` blocks

Measured 2026-12-05 on Julia 1.12.4 ([`history/owner_decisions_2026_12_05.md`](../history/owner_decisions_2026_12_05.md),
section 5.4): under SIGTERM, which `kill`, `timeout`, SLURM's `scancel` and its wall-time
limit send first, Julia prints "signal 15: Terminated", runs the `atexit` hooks and exits
without unwinding the stack, so no `finally` block runs; under SIGKILL nothing runs. The run
artifact releases its sidecar lock in a `finally`, so every cancelled job had left its lock
behind and the next run on that path was refused, a cost that looked like a locking defect
and was a cleanup placed where a cancellation never reaches.

**How to apply:** cleanup that must survive a cancellation (a lock, a temporary file, a
cursor) registers an `atexit` hook as well as its `finally`; nothing survives SIGKILL, so a
resource a dead process can leave behind also needs a liveness test (pid and start time on
the same host, a heartbeat across hosts). The measurement was taken with the process idle in
`sleep`: before relying on the hook, measure the busy states too (a CPU turn in progress, a
CUDA kernel, an MPI wait).

<!-- L3610 -->
## A task's timer does not fire while the main task does not yield

The parallel gate's worker watched its parent from a housekeeping task (`sleep` in a loop). Started
before a package load, it flushed nothing in 120 s and stopped nothing 30 s after its parent died
(measured, plan step 4): `sleep` waits on the event loop, which outside a threaded region runs only
when the main task yields, and a load does not. The same starved a noise probe's `sleep`-paced
allocating thread. **How to apply:** a watchdog that must act during a load or a long kernel uses the
kernel (`prctl(PR_SET_PDEATHSIG)`, a signal) or a spinning thread, never `sleep` in a task.

<!-- L3723 -->
## Julia's first SIGTERM is a graceful exit that can stall; a kernel watch that must stop uses SIGKILL

CI run 515 (2026-12-06) went red in the driver's self-test: a worker that never yields, its parent
killed, was still alive 30 s later under `prctl(PR_SET_PDEATHSIG, SIGTERM)`; on an idle host it died in
0.1 to 0.3 s in 38 tries (Julia 1.12.4 and 1.12.7, idle and on four contended CPUs). Julia's signal
listener (`src/signals-unix.c`, 1.12.7) answers a first SIGTERM with a graceful exit on thread 0 (a
backtrace of every thread, the exit hooks, the event loop's teardown), waits up to 30 s to suspend
thread 0 before it raises the signal itself, and says the exit "can get stuck"; only a second request
forces it. The kernel sends the parent-death signal once. The first fix kept SIGTERM after the loads
with an exit hook to stop the worker's children; under the load of four units on this host it stalled
too: the worker printed "signal 15: Terminated", its main thread then slept in a futex wait, and the
hook never ran (120 s). The red was read only from the token-gated job log, which the owner fetched.
**How to apply:** a watch that must stop a process uses SIGKILL and puts whatever must run afterwards
(stopping the children) in a process that does not depend on the dying one's runtime (here a shell
group watch in a session of its own); never an exit hook reached through Julia's SIGTERM path. A red
CI assertion reaches the public annotations (`.github/ci_core_report.sh`, "Failed assertions"), and a
wait that times out prints the process's `/proc` state and log, which is how the stall was read.

<!-- L4064 -->
## A live child process keeps the event loop alive, and every threaded turn pays for it

Plan step 9 (2026-12-08) gave the run artifact's lock a heartbeat: a `sh` watcher started with `run(...;
wait=false)`, which touches the lock once a period. It cannot be a Julia `Timer`, which does not fire while the main
task runs a turn that never yields (0 ticks in 10 s at 1, 2 and 4 threads). Measured on four pinned cores with ABBA
pairs, the watcher cost 8.5 % of the turn at a 1 s period and 3.8 % at 30 s, where no refresh fell inside an arm: a
cost of the child existing, not of its work. An external loop doing the same work on the same cores cost nothing; a
bare `sleep` child of the Julia process cost 1.9 to 4.0 %, the same child with its libuv handle unreferenced -2.6 to
0.3 %. A referenced process handle keeps libuv's loop alive, and while it is alive an idle Julia thread waits in the
event loop instead of on its futex, so each threaded region wakes it more slowly. With `uv_unref` on the watcher's
handle the cost fell inside the noise (1.008 at 30 s, 0.984 at 1 s); the exit is still reported whenever the loop
runs. **How to apply:** a helper process a run keeps for its whole length (a watcher, a monitor, a logger) is
unreferenced after it starts (`ccall(:uv_unref, Cvoid, (Ptr{Cvoid},), proc.handle)`) and pinned so
(`uv_has_ref == 0`); its cost is measured against the turn on pinned cores, where the effect shows, at a period long
enough that no tick lands in the arm, so a continuous cost is told from a per-tick one.

<!-- L4080 -->
## A pid names a process only inside its pid namespace

Plan step 9's lock first judged a holder dead when the lock's host and boot id were this machine's and its pid was
not running here (or ran with another start time). The review ran a holder under `unshare --user --pid`: same
hostname, same boot id, its line saying `pid=1`; the second writer found pid 1 running with another start time,
called the pid reused, took the lock over while the holder ran, and the holder's file was left unreadable (`Cannot
determine whether moments exists`). Containers (Apptainer with `--pid` or `--containall`, podman) are this case on
every cluster. The fix: the line records the holder's pid namespace (`readlink /proc/self/ns/pid`), "dead here"
needs the same namespace and a death confirmed by `kill(pid, 0)` giving ESRCH (EPERM is alive: another user's
process, or a `/proc` hidden by `hidepid`), and every other doubt refuses with its evidence. **How to apply:** an
automatic action on another process's resource (a takeover, a cleanup, a kill) judges that process by the triple
host, boot and pid namespace, and treats "cannot tell" as alive; the test that shows it runs a holder in another
namespace, not only a SIGKILLed one.

<!-- L4116 -->
## A suite run killed whole leaves its driver's fixtures holding what they inherited

The coordinator SIGKILLed an orphaned `only=` run's process group (2026-12-09); two fixture processes of the
parallel driver's self-test (`stubborn.jl`, which ignores SIGTERM, and `chatty.jl`) live in sessions of their own,
survived, and kept the inherited descriptor of the session's suite lock (`flock`), so the coordinator's fast lane
waited 35 minutes behind them. `fuser` on the lock file named them at once. **How to apply:** stop a suite run by its
driver (or let it finish), not by killing its group; after any kill, `fuser <lockfile>` and `ps` for the driver's
fixtures before the next run.

<!-- L4125 -->
## A long job's package image lives in a shared depot, and any compile there can remove it

On 2026-12-09 the owner's GPU strong-strong job, started from this checkout at about 12:42, mapped an Octopus image
that had since been removed from the default depot (its `/proc/<pid>/maps` showed an NFS silly-renamed `.nfs...`
file): a later compile into that depot (the owner's comparison runs on a copy of the repository, or the
coordinator's) had rotated it out. The running code is intact; an unwind through Octopus code re-reads the image by
its path ("A package image replaced under a running process breaks its unwinder, silently"). **How to apply:** a job
meant to run for hours, and a session's gates, get a depot of their own first in `JULIA_DEPOT_PATH`
(`/tmp/<depot>:$HOME/.julia:...`), as the units' wrappers already do; before compiling into the default depot, look
for long Julia processes mapping it (`grep compiled /proc/<pid>/maps`).

<!-- L4136 -->
## A shell runs a pending trap between two commands

The run artifact lock's heartbeat watcher started its `sleep` in one command and recorded its pid in the next
(`sleep $p & sp=$!`); a SIGTERM delivered between them ran the trap with no pid to kill, and the `sleep` outlived the
watcher (14 of 300 random stops, unit AP; the gate's "left processes" line of plan step 9). **How to apply:** a
script's trap only marks the stop; the loop kills (SIGKILL) and reaps what it started after checking the mark, and a
release waits, bounded, for the helper to be reaped. Found by listing the worker's process group at its exit, not by
reading the script.

<!-- L4225 -->
## `wait(proc)` waits for the output too, and a watchdog's margin is measured on the runner's shape

CI run 522 (plan step 9b's start) went silent in the MPI seam for two hours. The seam's six launches ran side by side
(15 ranks of two threads busy-polling MPICH's collectives) and each was bounded by `Timer(1800) do _; kill(proc) end`.
Pinned to two physical cores and their SMT siblings (a 4-vCPU runner's shape) the coordinator measured every launch at
1662 to 1750 s, within 50 s of the bound; on four physical cores 1076 to 1137 s; unpinned 482 s. On the runner a launch
most likely crossed the bound (inferred from the timing: the job log needs a token) and the SIGTERM did not
end the wait: `wait(proc)` on a process run into an IOBuffer waits for every
holder of the pipe's write end, so ending the launcher does not bound it while a descendant lives (the exact
post-SIGTERM mechanism on the runner was not reproduced here; three MPICH probes exited within 1.4 s). Unit FXCI routed
all seven watchdogs through one bounded wait (`Octopus._wait_or_kill`: SIGKILL to the launcher's whole tree read from
/proc, a bounded wait for the output copy) with a parser tripwire, and sized the side-by-side launches from the CPUs the
process may use: `Sys.CPU_THREADS` read 128 under `taskset -c 0-3`, libuv's `uv_available_parallelism` read 4.
**How to apply:** bound a launched process with `_wait_or_kill` and read its verdict, never `success(proc)` after a
kill; derive any side-by-side count from the affinity mask (`_available_cpus()`); and before trusting a bound measured
on the development host, re-measure the slowest launch pinned to the runner's shape (two cores and their SMT siblings
for a 4-vCPU runner): a 3.7x margin on 128 cores was a 3 % margin there.

<!-- L5410 -->
## A read needs ownership until it completes (2026-12-28)

The [swap review](../history/audit_correctness_2026_12_28.md#beam-replacement)
held a source inside a tracking call, then reversed the experiment and
paused a copy on the sixth coordinate. Both orders admitted a conflicting
operation. Check both, including a view of the same allocation. A device
copy can still be reading after its launch returns. For the sequential
control, start from distinct coordinates and select a turn in the actual
window. Two identical arrays hid an action scheduled one turn too late.
