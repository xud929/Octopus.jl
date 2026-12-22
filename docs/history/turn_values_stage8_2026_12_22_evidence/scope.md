# Stage 8 scope

Start from 1b326b20 with the runtime of b0d11cf0. Review the spectral
producer, both compilers, generator and delay neighbours, stream checks,
table storage, measurement copies, recording, append and snapshots.
Check D12, D13, D15, decisions 9a and 20, F-70 and F-71 by counter
reconstruction, normalization and cross-power, table identity and call
counts, retunes and replacement beams. Repeat the preservation controls,
performance grid and CPU, CUDA and MPI regressions for earlier stages.
Inspect the stage diff and its direct callers. The wider pass covers
turn values in both task kinds and their neighbours. Unrelated solvers,
survey admission, research and restart are outside this pass.

Independent units read the recording and artifact code (U1), plan,
buffer and measurement lifecycle (U2), and spectral synthesis (U3).
The coordinator tests their leads, checks the interfaces between them,
owns all changes and reruns the numerical checks.
