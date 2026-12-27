# Reproducing the numerical checks

Use Julia 1.12.4, Python 3.11, four Julia threads and the tracked manifest.
The original device was an RTX 4500 Ada with CUDA runtime 13.0 selected
by LocalPreferences.toml. Run from the development checkout. Keep the
suite alone when the gate runs. Each unrelated process uses its own first
depot. The commands below use a new scratch directory.

```bash
export E="$PWD/docs/history/numerical_2026_12_26_evidence"
export D="$(mktemp -d "$PWD/result/numerical.XXXXXXXX")"
export JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
mkdir "$D/base"
git archive ae4ecf99 src ext Project.toml Manifest.toml validation | tar -x -C "$D/base"
cp LocalPreferences.toml "$D/base/"
```

## Extraction and rounding

The first test in `test/suite/strong_beam_scales.jl` exercises both methods
of the same helper. Resolve the title through the same parser as the runner.
For the original failure, run from an export of ae4ecf99 including test.
To reproduce the regression test's own failure, include the new scale
test file alongside the original runner. The new block selects the first
test twice under `--warn-overwrite=yes`. The repeated test runs twice
while its definitions load once.

```bash
mapfile -t titles < <(julia --startup-file=no -e '
include("test/suite_structure.jl")
for u in suite_units(read("test/suite/strong_beam_scales.jl",String))
    u.kind in (:testset,:gated) && println(u.name)
end')
julia --project=. --threads=4 --startup-file=no --check-bounds=yes --warn-overwrite=yes \
    test/run_extracted_testsets.jl "${titles[0]}" "${titles[0]}"
julia --project=. --threads=4 --startup-file=no --check-bounds=yes --warn-overwrite=yes \
    test/run_extracted_testsets.jl "${titles[@]}"
julia --project="$D/base" --threads=4 --startup-file=no --check-bounds=yes "$E/frames.jl"
julia --project=. --threads=4 --startup-file=no --check-bounds=yes "$E/frames.jl"
julia --project=. --threads=4 --startup-file=no "$E/above.jl"
julia --project=. --threads=4 --startup-file=no --check-bounds=yes test/run_extracted_testsets.jl \
    "A misaligned girder reads the wrapper bound only on its declared coordinates"
```

The development extracts had the package test environment second on
JULIA_LOAD_PATH for the driver's test dependencies. The first girder
regression used the current test through the member control, before the
rolled and fourth-turn cases were added. It ran against ae4ecf99.
`frames-*.txt` columns are precision, turn, coordinate, passes, scale,
CPU and synthetic device distances from the reference, and the distance
between the two. The synthetic device copies the CPU. The real device
runs in the full suite. The fourth-turn injection runs on the original
tree (above0), on the first repair without the multi-spec fallback
in `_rounding_g` (above1), and on the corrected version (above2).

## Rings

`history.jl` executes the archived U7 grids A, A′ and B up to the separate
ESR translation. Only the DBA and CF data rows are kept in the u7 files.
The first export is the original U7 change, the second precedes the
single-magnet loss-cutoff change and the third is the session baseline.

```bash
for id in f6465de4 df4f7f0a ae4ecf99; do
    mkdir "$D/$id"
    git archive "$id" src ext Project.toml Manifest.toml | tar -x -C "$D/$id"
    cp LocalPreferences.toml "$D/$id/"
    JULIA_DEPOT_PATH="$D/depot-$id:$HOME/.julia:" julia --project="$D/$id" --threads=1 \
        --startup-file=no "$E/history.jl" > "$D/$id.log"
    grep -E '^(DBA|CF)' "$D/$id.log" > "$D/u7-$id.txt"
done
OPENBLAS_NUM_THREADS=1 julia --project="$D/base" --threads=4 --startup-file=no "$E/study.jl" > "$D/pre.tsv"
OPENBLAS_NUM_THREADS=1 julia --project=. --threads=4 --startup-file=no validation/ring_integration.jl > "$D/grid.tsv"
python3 -B "$E/read_grid.py" "$D/pre.tsv" "$D/grid.tsv"
julia --project=. --threads=4 --startup-file=no "$E/edges.jl"
julia --project=. --threads=4 --startup-file=no examples/ring_integration.jl
```

`pre.tsv` has family, angle or cells, gradient, steps, order, model,
warning count, finite survivors, first loss (0 for none), Newton steps,
residual, longitudinal slip, Twiss status, spectral status, fractional
tunes and orbit or diagnostic. It deliberately measures linear motion
even for particle losses. The public analysis retains the linear status
but withholds the affected beam's tunes. The independent run used a
32 eps absolute orbit target. For comparable cases `read_grid.py` allows
1e-11 absolute in fractional tune for the difference in Newton stopping
point, with exact comparisons on loss, warnings and survival. This is a
reproduction check, not a tolerance for acceptable integration error.
The production grid is self-describing. All warnings counted are from
the candidate compile. The initial variant of the edge probe (edges1)
used a zero label tolerance and lacked the wrapper-type and fringe
guards. The final version (edges2) uses the Twiss label convention.

## Diagnostic repeats

The unchanged-source comparison runs only the API instrument from
stage 8. The two independent captures per backend run in fresh
processes. The ordinary runs precede the additional tracing. Keep
`--check-bounds` at its standalone default. The API receipt reader
checks every control, setup, worker selection and source record.

```bash
(
    cd "$D/base"
    python3 -B "$E/capture.py" "$D/capture"
    julia --project=. --startup-file=no --threads=4 "$E/mesh.jl" \
        backend=cpu threads=4 out="$D/mesh1" > "$D/mesh1.tsv"
    python3 -B "$E/mesh_summary.py" "$D/mesh1.tsv" "$D/mesh.tsv"
    julia --project=. --startup-file=no --threads=4 "$E/spectral.jl" \
        backend=cuda out="$D/spectral1" > "$D/spectral.tsv"
)
PYTHONPATH=validation python3 -B "$E/compare.py" "$D/capture" "$D/report"
```

The comparator uses the original CPU equality rule and CUDA factor of
two. It exits 1 on any miss, including on the recorded capture.
`exceptions.tsv` lists all misses. The precise set varies across runs.
The retrospective moment check also reads the stage 0, 7 and 8
archives in `result/evidence_store`. It verifies the final coordinate
hashes against each record. Those archives supply only the initial
and final states. Use the matching stage records to regenerate the
fixtures, not to infer unavailable historical intermediate states.

The instrumented mesh table gives case, type, repeat, beam, column,
number of solves, recorded mean, sorted and reverse-sorted means,
and endpoint SHA-256. The script checks the actual fold under the
record's reentrant lock before printing. The spectral observer rows
give case, type, repeat, beam, zero-based turn, coordinate and moment
digests, initial digest and count of successful fixed-input replays.
The deposit rows follow each case and give type, route, grid sizes,
source count, drift, two box half-widths, distinct charge and field
digests, maximum absolute charge and field differences from the first
solve, and fixed-charge replay count. Field comparisons include both
components and the potential. The raw archives are local to this host.

```bash
(cd result/evidence_store/numerical_2026_12_26 && sha256sum --quiet -c "$E/SHA256SUMS")
python3 -B "$E/checks.py"
```

The manifest identifies this particular capture. New repeats carry
different paths and nondeterministic outputs. The small tables, code
and this reproduction guide stay in the repository.

## Eight-cell reference

Use the following after loading the same environment as the ring study.
The second process selects a Haswell code target on the same host.
Give it a separate first depot.

```bash
OPENBLAS_NUM_THREADS=1 julia --project=. -C native --threads=4 --startup-file=no \
    -L "$E/cpu-receipt.jl" "$E/gradient.jl"
CUDA_VISIBLE_DEVICES= JULIA_DEPOT_PATH="$D/haswell:$HOME/.julia:" \
    OPENBLAS_NUM_THREADS=1 OPENBLAS_CORETYPE=Haswell \
    julia --project=. -C haswell --threads=4 --startup-file=no \
    -L "$E/cpu-receipt.jl" "$E/gradient.jl"
```

After the target and BLAS receipts the columns are steps, route,
scaled symplectic row ratio, normalized Frobenius defect, maximum
entry error against the 256-bit transverse split matrix, and the two
plane determinants minus one. The full route differentiates the
eight-cell line. The power route differentiates a cell and takes its
eighth power in 256 bits. The analytic route rounds the independent
matrix to Float64 only once. The split coefficients and curvature
are widened from the actual Float64 parameters.

## CI 552

The workflow link, IDs, per-file counts, broken summaries and unrun
titles are in ci552.txt. The Julia replay parses the actual launch plan
and scheduler. For the original source add test to the earlier export.

```bash
mkdir "$D/pushbase"
git archive ec4b8251 src ext test Project.toml Manifest.toml validation examples | tar -x -C "$D/pushbase"
julia --startup-file=no "$E/ci_replay.jl" "$D/pushbase"
julia --startup-file=no "$E/ci_replay.jl" "$PWD"
```

Expect exit 1 at launch five on the original and 0 on the repair.
The regression uses the same cumulative timestamps with a full
1800-second fifth launch. Removing only the total increase in
`_bounded_seam` reproduces the regression's failure on the sixth.
The real child check used Julia 1.12.7 and a scratch environment
containing the package's test dependencies with its Octopus path
pointing to the ec4b8251 export. Set MPI_ENV to that environment.
Choose two physical cores and their SMT siblings on the host.

```bash
(
    cd "$D/pushbase"
    CUDA_VISIBLE_DEVICES= JULIA_LOAD_PATH="@:@stdlib" JULIA_DEPOT_PATH="$D/ci-depot:$HOME/.julia:" \
        taskset -c 24,25,88,89 julia --startup-file=no --threads=4 --check-bounds=yes \
        --project="$MPI_ENV" "$E/mpi_repro.jl" "$D/mpi-receipts"
)
```

The script asserts the source path and four available CPUs. It invokes
the original balanced two-rank child with the full per-launch bound.
Its elapsed time is specific to this host. The six-launch timing
replay and this individual launch answer different questions.
