# Artifact lock heartbeat across execution policies, 2026-12-26

The owner wants a consistent default when switching between CPU threads,
CUDA and MPI. The next session should first test the lock heartbeat on
the development machine. Then enable it by default for file-backed runs
under every execution policy and give users a public on/off control.
Under MPI, rank zero remains the sole lock holder and watcher owner.

The [Perlmutter measurement](perlmutter_heartbeat_2026_12_26.md) observed
one refresh per enabled run. The local test should cover several refreshes
and compare the results and timing with the watcher disabled.

This decision sets the next task. The handoff update changes no runtime
behavior. MPI still defaults to off. The public option's name and location
remain implementation choices.
