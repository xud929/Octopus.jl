# Final recorded validation outcome

The replacement full lane completed at four threads with exit0 and the
`Testing Octopus tests passed` message. It recorded 544 test-summary rows,
159206 passed assertions and 94 Broken/skipped markers. All frozen source,
test, example, narrative-document and prior-evidence input hashes remained
unchanged. Exact command, timestamps and hashes are in
[full_gate_receipt.json](full_gate_receipt.json).

The new machine-composition area ran 21 testsets: 192 assertions passed and
its CUDA consumer test was skipped. All seven catalogue scripts and all
three developer harnesses exited0; the complete example/harness testset
passed28 assertions. The first failed catalogue gate remains preserved
in the earlier evidence directory, with the correction in the follow-up
audit. It is not counted as a successful gate.

## Skipped and unverified checks

[full_gate_skips.md](full_gate_skips.md) lists every nonzero Broken/skipped
summary row and its recorded announcements. In particular:

- CUDA numerical checks, device-IR execution, GPU backend comparisons and
  GPU timing did not run: this session exposed no CUDA device.
- Real MPI children did not run. The launcher reported
  `HYDU_sock_listen: cannot open socket (Operation not permitted)` and
  could not create its PMI port. The unrun branches were the turn-modulation
  MPI probe, the MPI seam child and the crab-noise, strong-strong and
  weak-strong MPI harness children. One-rank composition/serial checks ran;
  they do not establish multi-rank behavior.
- Two pre-existing expected-broken assertions remain in `Misalignment maps`.
- The gate's CUDA-arm inventory explicitly excludes the two opt-in
  profilers listed below. They were printed as `excluded`, not `skipped`,
  so the first keyword-only announcement extraction did not include those
  two lines. Their exact raw-log exclusions are retained here; this corrects
  the summary instrument without changing a test result.

```text
profiling/cuda_device_profile.jl: excluded -- a CUDA.@profile fork of the strong-strong harness frozen at the paper's production point (F-201)
profiling/profile_strong_strong_cuda.jl: excluded -- a CUDA.@profile wrapper around the strong-strong harness, which the arm runs through its benchmarks
```

No unavailable check is counted as passed. CPU fingerprints and the matched
performance control retain the limits stated in the main campaign record.
GPU and real MPI results/performance remain unverified in this environment.
No source or narrative document changed after the gate; this is its
generated result artifact in the pre-indexed evidence directory.
