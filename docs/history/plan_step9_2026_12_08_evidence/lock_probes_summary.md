# Plan step 9: probes behind the lock addendum (2026-12-08, Julia 1.12.4, this host, no other job)

sigterm_busy.jl / run_sigterm_busy.sh: SIGTERM 6 s after start; atexit hook (1-arg, gets the exit code), finally block.
  spin    threads=1 status=143 exit 0.15 s hook code=128  finally NOT run
  spin    threads=4 status=143 exit 0.15 s hook code=128  finally NOT run
  threads threads=1 status=143 exit 0.14 s hook code=128  finally NOT run
  threads threads=4 status=143 exit 3.43 s hook code=128  finally NOT run   (a 4-thread @threads region in progress)
  sleep   threads=1 status=143 exit 0.22 s hook code=128  finally NOT run
  sleep   threads=4 status=143 exit 0.30 s hook code=128  finally NOT run
Other signals (spin, 4 threads): SIGINT status 130 hook code=128; SIGQUIT 131 hook code=128; SIGHUP 129 NO hook
(default action); SIGUSR1: Julia prints "signal (10)" and keeps running (killed by hand, 137); SIGKILL nothing (5.4).
=> the hook sees 128 for SIGTERM, SIGINT and SIGQUIT alike: it cannot name the signal, only "a terminating signal".

sigterm_cuda.jl / sigterm_cuda2.jl: SIGTERM while the main task waits in CUDA.synchronize on a kernel of minutes:
  hook (registered after `using CUDA`, before the context) ran 0.22 s after the signal, code=128;
  the process exited only when the kernel finished (91 s and 193 s: CUDA's teardown waits for the kernel).
  thread 0 sat in CUDACore's synchronization worker (`take!` on a channel), so it yields to the signal handler.

timer_busy.jl: a Julia Timer (1 s interval) and a task sleeping 1 s on a spawned thread, while the main task
  spins 10 s without yielding: 0 ticks and 0 ticks at --threads=1, 2 and 4; inside a 10 s @threads region:
  0/0 at 1 thread, 11/1 at 2 and 4 threads; after: normal. => a heartbeat on a Julia timer stops in a busy turn.

faddeeva_vs_exact.jl (the owner's question, not the lock): faddeeva_vs_exact.out.
