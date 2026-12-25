# Reproducing the PIC and solver scale checks

See the [repair and neighbour audit](../audit_pic_and_solver_scales_2026_12_25.md).
The reference is `0fa7b482` with Julia 1.12.4, four Julia threads and
the native CPU target. Run from the repository root.

```bash
e=docs/history/audit_pic_and_solver_scales_2026_12_25_evidence
julia --project=. --threads=4 "$e/scan.jl"
julia --project=. --threads=4 "$e/coordinates.jl"
```

[scan.jl](scan.jl) measures the origin separation error on each axis
in cells, before and after cache expansion. Each row in
[scan.txt](scan.txt) counts the tested axes, refusals at the old and new
thresholds, the worst absolute residual, its worst ratio to the new
threshold and the largest residual in units of the arithmetic precision
times the origin or separation scale.

[coordinates.jl](coordinates.jl) runs a three-slice, 32 × 32 PIC
collision with 400 particles per beam. It prints the kernel, cache
setting, beam and solver types, luminosity and a SHA-256 digest over
the coordinate bytes of both beams in `coordinate_arrays` order. Compare
[before](coordinates_before.txt) and [after](coordinates_after.txt)
only on the same machine with identical Julia flags. To run the
original implementation with the new driver, point Julia at an archive
of that revision.

```bash
base=$(mktemp -d)
git archive 0fa7b482 -- src ext Project.toml Manifest.toml | tar -x -C "$base"
julia --project="$base" --threads=4 "$e/coordinates.jl"
```

The suite carries the scale checks in `test/suite/strong_strong.jl`.
The MPI case runs under the existing launcher. The child writes
`MPI-SOURCEEMPTY` to rank zero's receipt and the parent in
`test/suite/mpi.jl` compares the overlap across rank counts.

The [lattice backend driver](lattice_backend.jl) needs CUDA. Run
`julia --project=. --threads=4 "$e/lattice_backend.jl"` and compare
the verdicts with the [recorded contract metrics](lattice_backend.txt).
The GPU timings and exact rounding of atomic reductions can vary.
The metrics record the CUDA route and solver precision in each run.

For a rank with literally zero slots use [empty_shards.jl](empty_shards.jl)
under MPICH. The command below expects a Julia test environment containing
this Octopus revision, MPI.jl and MPICH_jll. Set `JULIA_PROJECT` to it.
Each child uses two Julia threads.

```bash
julia -e 'using MPICH_jll; run(`$(MPICH_jll.mpiexec()) -n 3 $(Base.julia_cmd()) --threads=2 $(ARGS[1])`)' "$e/empty_shards.jl"
```

Both types produced [zero residual](empty_shards.txt) in this run.
The emitted ratio is the maximum over both beams, all coordinates and
all ranks of the discrepancy divided by its stated tolerance.

The [CPU check list](cpu_checks.tsv) contains the pass counts and exact
testset titles from the extracted neighbour run on the working tree.
In Bash, with the Julia test dependencies available on the load path,

```bash
mapfile -t titles < <(tail -n +2 "$e/cpu_checks.tsv" | cut -f2)
CUDA_VISIBLE_DEVICES='' julia --project=. --threads=4 test/run_extracted_testsets.jl "${titles[@]}"
```
