# Reproducing the stage 8 measurements

Use the [stage record](../turn_values_stage8_2026_12_22.md) for the
results and the [review](../audit_turn_values_stage8_2026_12_22.md)
for the negative controls. Run from the repository root. This host
used Julia 1.12.4, the tracked manifest, the local CUDA 13.0 runtime
preference, an RTX 4500 Ada, MPI.jl 0.20.29 and MPICH_jll 5.0.1+0.
Use a clean output directory on each reproduction.

```bash
export D="$PWD/result/reproduce-tv8"
export E="$PWD/docs/history/turn_values_stage8_2026_12_22_evidence"
export BASE="$PWD/result/evidence_store"
export O5="$PWD/docs/history/turn_values_stage5_2026_12_22_evidence"
export O6="$PWD/docs/history/turn_values_stage6_2026_12_22_evidence"
export O7="$PWD/docs/history/turn_values_stage7_2026_12_22_evidence"
mkdir "$D"
cp "$O5"/{load.sh,affinity.jl} "$D/"
export JULIA_DEPOT_PATH="$D/dev-depot:$HOME/.julia:"
```

Follow the [stage 6 test environment instructions](../turn_values_stage6_2026_12_22_evidence/README.md#launcher)
for the scratch project under D/test-env. Check its Octopus path.
Use distinct first depots for independent jobs. Run one package
suite at a time and the final gate alone. Set CUDA_VISIBLE_DEVICES
to an empty string only for the CPU checkpoints. Separate worker
processes and scripts may select fewer Julia threads explicitly.

## Incoming state and negative controls

At b0d11cf0 check the incoming CPU push with ci-check.jl in this
directory, passing the full SHA and this directory's ci.txt. The
script also accepts the unchanged suite at 1b326b20. At 1b326b20 verify
the stage 7 SHA256SUMS from its archive directory and the historical
manifest in validation/reference/turn_values_stage0 from the stage 0
archive. The approval commit changes only the handoff.

Use disposable worktrees at 1b326b20. To reproduce red.log take the
first four new testsets from the end of the current
test/suite/turn_modulation.jl, starting at “A generator rebind cannot
manufacture missing delay history” and ending after “Joint spectral
noise follows complex coherence in each frequency band”. Append them
to the older suite file, omitting the separate frequency assertion
checked in edges.jl. Replace the old identity assertion in the
task_selection.jl swap test with the current one. Run those four
titles and the swap title through the extracted runner below with
CUDA hidden. Run edges.jl separately at the same revision, then on
the new code. The earlier version fails at both assertions.

In a second worktree at the same revision apply the intermediate
source with `gzip -dc "$E/review.patch.gz" | git apply`. The run1
extraction included the original spectral, overlap and schema
testsets alongside the five above. For review.log put “Spectral
cache and admission distinguish shape and storage” from the suite
in a local file findings.jl. Under `using Octopus, Test` include it
inside a testset and follow it with the TOML probe of
[U1](../audit_turn_values_stage8_2026_12_22_unit_reports/U1_report.md).
For retry-red.log append “Paired rebind failure releases the
replacement spectral plan” to the original reference_preparation.jl
and use the extracted runner with that title. The only source
changes after run2.log concerned that rebind and initialization of
the buffer's first turn. active1.log repeats the corrected controls
and the new tests with the GPU available.

The next review point is scale-source.patch.gz, again over 1b326b20.
To reproduce scale-red.log append “Spectral keys include matrix powers
before square-root rounding” from the final suite to a local file,
load Octopus and Test and include that file. The adjacent powers
collide on this revision. This was the runtime at the start of the
preservation runs, control scripts, CPU checkpoint and first active
extraction. The last source change records the joint input matrix before
normalization. The historical fixtures use scalar shapes only. The
last title of active-titles.txt is new since active1.log. The updated
extraction with and without CUDA includes it. Run shape.sh for the
active extraction and numerical comparisons after cpu.sh.

## Targeted checks

```bash
export JULIA_LOAD_PATH="@:$D/test-env:@stdlib"
mapfile -t titles < "$E/active-titles.txt"
julia --project=. --threads=4 --startup-file=no --check-bounds=yes \
    test/run_extracted_testsets.jl "${titles[@]}"
unset JULIA_LOAD_PATH
CUDA_VISIBLE_DEVICES= julia --startup-file=no --project=. --threads=4 \
    --check-bounds=yes "$E/public.jl"
export OUT="$D/mpi1"
mkdir "$OUT"
CUDA_VISIBLE_DEVICES= julia --startup-file=no --project="$D/test-env" \
    --threads=4 --check-bounds=yes "$E/mpi.jl" 2:chunk_aligned
cat "$OUT"/*/rank_*.txt
bash "$E/cpu.sh"
bash "$E/controls.sh"
```

The MPI driver uses the real launcher prelude and the new block of
test/mpi_program_check.jl. The package suite also runs aligned one
and four ranks and balanced two and three ranks. The standalone
CPU controls include coherence.jl, the full noise validation, the
catalogued example and both amplitude models in the harness.
controls.sh uses the stage 5 verification driver and stage 6
thread-count control. The registry check generates into a temporary
file and compares the bytes with docs/registry_snapshot.md.

## Preservation and timing

```bash
bash "$E/comparisons.sh"
(cd "$BASE/turn_values_stage8_2026_12_22" && sha256sum -c --quiet "$E/SHA256SUMS")
```

The two captures per backend use twelve separate first depots.
Use the same bounds mode as the original scripts. The archived
capture is in result/evidence_store/turn_values_stage8_2026_12_22.
SHA256SUMS identifies that particular archive. A fresh capture
includes its own environment, paths and variable sums. Verify a
regenerated capture using its own summary/SHA256SUMS. preserve.sh
does this before running the distance readers. It also compares
the exact keys and historical changes to stage 7. The two raw
comparisons keep their exit codes. summary.py checks all case keys
and reports every failure by group. kicks.py independently checks
the hybrid scales against the corresponding PIC receipts and the
formula at the actual precision. Keep the older projection separate. Run distances.py with the directory of
the two comparisons as its argument to tabulate the misses.

Run the following in the baseline worktree at 1b326b20 with E and
D still absolute. Copy the same CUDA preferences to that worktree.

```bash
bash "$E/swap.sh" before
bash "$D/load.sh" > "$D/base-load.txt"
JULIA_DEPOT_PATH="$D/base-depot:$HOME/.julia:" \
    numactl --physcpubind=4-7 --membind=0 julia --startup-file=no \
    --project=. --threads=4 -L "$D/affinity.jl" profiling/turn_value_refresh.jl \
    > "$D/baseline.tsv" 2> "$D/baseline.log"
```

Then run the following from the final checkout with the same
affinities and a free device. The swap instrument uses an additional
Julia method only in its own process. It counts the call at the
synthesis entry and forwards it to the original body with invoke.
Check both sets of digests before reading medians.

```bash
bash "$E/swap.sh" after
python3 -B "$E/swap.py" "$D"
bash "$E/grid.sh"
```

## Package runs

```bash
bash "$E/hidden.sh" > "$D/hidden.log" 2>&1
python3 -B "$O5/receipt.py" "$D/hidden.log"
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The targeted CPU run used an isolated checkout. hidden.patch.gz applies to 1b326b20 and hidden.sha lists the
checksums of the changed inputs there. The CPU receipt
names skipped, broken and unselected tests. The carrying commit
records the CUDA-active full gate. Logs in this directory omit
trailing whitespace. Empty final cells in fixtures.tsv are quoted
to preserve all columns. The original run logs remain in result/tv8.
