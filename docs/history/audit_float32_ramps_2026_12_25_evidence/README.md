# Reproducing the slow-ramp measurements

Run from the Octopus project root. These probes use Julia 1.12.4, four
Julia threads and a CPU tracking policy with one worker.

```bash
e=docs/history/audit_float32_ramps_2026_12_25_evidence
julia --project=. --compiled-modules=existing --threads=4 "$e/probe.jl"
julia --project=. --compiled-modules=existing --threads=4 "$e/neighbours.jl"
```

For the original behavior point `--project` at a checkout of `0fa7b482`
and run the same `probe.jl` from this directory. The final assertion fails
there. [Baseline](baseline.txt) and [corrected](corrected.txt) retain all
lines starting with `(T =`. The last row repeats the regression witness.
`delta` is the reference energy change in eV per turn. `damp` reports
the measured fractional change in horizontal momentum divided by the
expected one. The three entries correspond to 1, 1.3 and 1.9 mrad.

The quick check `dz` uses the ultrarelativistic approximation at a local
station and the exact momentum ratio at an external boundary. For an
exact longitudinal station check, [neighbours.jl](neighbours.jl) adds
the physical gain to the initial particle energy and converts back to
momentum. Its [output](neighbours.txt) gives maximum absolute errors
in normalised momenta and the occupied residual bytes on four particles.

The suite checks both backends and split windows under “Slow Float32
ramps preserve per-particle damping across windows”. The two-rank check
also runs inside the standard MPI seam in `test/mpi_program_check.jl`.

[Targeted results](targeted.txt) contain the extracted test summaries.
With the test dependencies available to Julia, rerun those blocks by
name from the project root.

```bash
mapfile -t blocks < <(sed -n 's/^=== extracted: \(.*\) ([^()]*\.jl) ===$/\1/p' "$e/targeted.txt")
julia --project=. --threads=4 --check-bounds=yes test/run_extracted_testsets.jl "${blocks[@]}"
```

[The two-beam control](pair.jl) uses a StrongStrongTask with no collision
markers, five and six particles, and independent boundary and station maps.
Run `julia --project=. --threads=4 "$e/pair.jl"` on a CUDA machine.
[Recorded output](pair.txt) gives the slot counts and maximum absolute
horizontal momentum errors after 13 + 51 turns.
