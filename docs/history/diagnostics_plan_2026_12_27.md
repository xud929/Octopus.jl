# Diagnostic repeatability plan, 2026-12-27

The owner approved one production change. Accumulate CPU PIC mesh
diagnostics in a fixed logical order and check the saved means with
the existing equality rule. Measure deterministic CUDA spectral deposition
and investigate the eight-cell derivative in isolated probes. Keep
the production kernels and all physics thresholds unchanged. The
four-thread CUDA gate must pass before a fast-forward push to main.

## Incoming delivery

The development checkout, origin/main and the remote branch agreed at
041e4dd4. The clean paper checkout stayed at 800d7465. The local full
gate receipt names parent 2a4e2a87 because the closing handoff was
staged. Its before and after tree a04e5342 matches the closing commit.
The log SHA-256 matches the closing message. Julia 1.12.4 with four
threads and the RTX 4500 Ada completed 30 files, 1,062 units exactly
once, 207,534 worker assertions passed and one explicit line-construction
skip. See that commit for the CPU-only BBSCL rows and script exclusions.

[CI 553](https://github.com/xud929/Octopus.jl/actions/runs/52077615129)
passed all six CPU shards and their join on this push. The
[job extracts](diagnostics_2026_12_27_evidence/ci553.txt) cover the
same 30 files and 1,062 units with Julia 1.12.7 and four threads.
The worker rows sum to 199,835 passes and 182 broken or skipped
assertions. All 148 affected titles and counts match the
[previous list](numerical_2026_12_26_evidence/ci552.txt).
No CUDA coverage comes from CI.

Shard 1 completed all 25 MPI units. The balanced two-rank launch
finished in 783.1 s and the default three-rank launch gave the expected
refusal. All six took 4,636.8 s together, inside even the old 5,400 s
cap. The [clock replay](audit_numerical_2026_12_27.md#incoming-ci-failure-and-regression)
remains the test of the slower prefix seen in CI 552.

## Scope of the targeted neighbour audit

Trace the recorder in `src/tasks/strongstrong/interface.jl` through
the CPU PIC and Gaussian-PIC pair loops, cache hits and misses, the
MPI owner and the two CUDA host paths to the `RunArtifact.jl` columns.
Check both beam directions, empty pairs, ordering across turns, counts
and extrema, the absence of a recorder without an artifact and the
particle endpoints. Separately compare a fixed-order charge deposit
with both spectral CUDA routes and the eight-cell derivative with the
256-bit split reference. The [previous audit](audit_numerical_2026_12_27.md)
sets the comparison points. This pass excludes new public options,
grid convergence, near-axis Gaussian accuracy, generator restart and
changes to the symplecticity criterion.
