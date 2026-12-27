# Reproducing the trajectory and sector experiments

The [study](../audit_trajectory_2026_12_27.md) uses package mode on
the recorded revision. The tracking source is the one in 0e66dad0.
Use Julia 1.12.4 with its tracked manifest and four threads. The
measurements used CUDA.jl 6.3.1, runtime 13.0 and one RTX 4500 Ada.
Use a quiet device. The two CUDA probes install methods **in their
own processes**. Start a new Julia process for each invocation. The
artifacts use Python 3.11, NumPy and h5py for independent replay.

From the repository root, set up a new scratch directory.

```bash
set -euo pipefail
F="$PWD/docs/history/trajectory_2026_12_27_evidence"
E="$PWD/docs/history/diagnostics_2026_12_27_evidence"
N="$PWD/docs/history/numerical_2026_12_26_evidence"
U="$PWD/docs/history/audit_trajectory_2026_12_27_unit_reports"
D=$(mktemp -d "$PWD/result/repeat-trajectory.XXXXXXXX")
export JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
export PYTHONPATH="$PWD/validation"
julia4() { julia --project=. --startup-file=no --threads=4 "$@"; }
python3 -B "$F/verify.py" | diff "$F/summary.txt" -
python3 -B "$U/check_sector.py" "$F" | diff "$F/ring_summary.txt" -
```

The two Python commands above check the committed small receipts on CPU.
The first checks eight source identities, repeat and clock records,
independent reference errors, summaries and the paired timing ratios.
The second compares the two signed substeps and coupled control with
the independent production replay. It also compares all six unskewed
origin ratios with the prior full and widened-product measurements.

## CUDA deposition and trajectories

```bash
nvidia-smi --query-compute-apps=pid,process_name --format=csv
julia4 "$E/probe.jl" backend=cuda out="$D/base" > "$D/baseline.tsv"
julia4 "$F/planes.jl" backend=cuda out="$D/planes" > "$D/planes.tsv"
for k in 1 2; do
    mkdir "$D/traj$k"
    julia4 "$F/trajectory.jl" backend=cuda out="$D/traj$k/capture" \
        > "$D/traj$k/trajectory.tsv" 2> "$D/traj$k/run.err"
done
python3 -B "$F/replay.py" "$D/traj1" "$D/traj2" > "$D/traces.tsv"
python3 -B "$F/reject.py" "$D/traj1" | diff "$F/reject.txt" -
CUDA_VISIBLE_DEVICES= julia4 "$F/charge.jl" | diff "$F/charge.txt" -
CUDA_VISIBLE_DEVICES= TMPDIR="$D" bash "$F/inject.sh" | diff "$F/red.txt" -
```

The [fixed-input baseline](baseline.tsv) and [new plane measurements](planes.tsv)
share the data generator and dense reference in the
[previous probe](../diagnostics_2026_12_27_evidence/probe.jl).
The previous [format notes](../audit_diagnostics_2026_12_27_unit_reports/U3_report.md#tsv-row-guide)
describe the repeat rows. The `inputs` rows add the integer scale
exponent and the two scratch sizes in bytes after the source digest.
The `clock` rows give family, precision, direction, deposit or plane,
method, calls per window, host and device allocation bytes per call,
median microseconds per call and all 18 measurements. Rows with the
same input and window number form a comparison. The `bias` rows give
n, exponent, x, y, the integer sum error, that error divided by the
scale, and the clip counter. The [CPU witness](charge.txt) separately
measures the error after decoding the bins. The scraper messages
for the API sources are in [baseline.err](baseline.err) and [planes.err](planes.err).

For the [first](trajectory1.tsv) and [second](trajectory2.tsv) processes,
`window` holds the fixture label, zero-based start and count, both
initial coordinate digests, both kick scales and the 4 by 3 call table
in column order. Within each method (atomic, integer, sorted), slots
are indexed field, gathered field, indexed luminosity and gathered
luminosity. `field` uses integer fields only. The `fixed` and `sorted`
arms also change luminosity. Each `turn` row gives the beam, turn,
six-array SHA-256, live count and luminosity. `loss` reports both final
dead counts. Runs 1–4 use one window. Runs 5–6 split after one turn.
The probe copies each window to `_w0.h5` or `_w1.h5` before the next
execution replaces the output. The numbered bin files retain all
particles including NaNs. The timing rows use different beams and
no output. `start` records the sizes of the grid and initial digests,
`warm` the scales and call table. `time` gives precision, beam 1
population, repetition, method, seconds, host bytes, GC seconds,
compilation seconds and both endpoint digests. `allocation` gives
device bytes from a separate warmed run.

In [traces.tsv](traces.tsv), `fixture` lists the common starts and
scales followed by cumulative losses in beam order. For each beam
and turn, `exact` counts distinct coordinate, moment and luminosity
results across both processes, with the first digests and luminosity.
`distance` reports six maximum absolute coordinate changes over live
particles, the maximum absolute change across the 27 moment columns
(mixed units) and the fractional luminosity difference. Atomic versus
atomic uses the first atomic result as reference. Both other comparisons
use the first integer result. Luminosity occurs twice, once per beam.
Use only one copy for counting it. Negative controls in [reject.py](reject.py)
modify temporary copies of the first split fixed run.

Atomic digests, timing and run metadata vary between executions.
For the actual archived measurement, the [manifest](SHA256SUMS) covers
1,152 coordinate files, 256 HDF5 windows, both process tables and both
stderr logs. The original filenames without a window suffix duplicate
the last window and are unnecessary for replay.

```bash
B="$PWD/result/evidence_store/trajectory_2026_12_27"
(cd "$B" && sha256sum --quiet -c "$F/SHA256SUMS")
python3 -B "$F/replay.py" "$B/traj1" "$B/traj2" | diff "$F/traces.tsv" -
```

The two reader reproductions use the earlier archive separately.
First verify its manifest with the [original guide](../numerical_2026_12_26_evidence/README.md#diagnostic-repeats).

```bash
python3 -B "$U/replay.py" | diff "$U/historical.txt" -
python3 -B "$U/receipt_control.py" | diff "$U/receipt.txt" -
```

## Sector study

```bash
export OPENBLAS_NUM_THREADS=1
julia4 "$E/ring_rounding.jl" | diff "$E/ring_rounding.tsv" -
CUDA_VISIBLE_DEVICES= julia4 "$U/sector_control.jl" | diff "$U/control.tsv" -
CUDA_VISIBLE_DEVICES= julia4 -C native -L "$N/cpu-receipt.jl" \
    "$F/sector.jl" "$D/native"
OPENBLAS_CORETYPE=Haswell CUDA_VISIBLE_DEVICES= JULIA_DEPOT_PATH="$D/hdep:$HOME/.julia:" \
    julia4 -C haswell -L "$N/cpu-receipt.jl" "$F/sector.jl" "$D/haswell"
for table in ring substeps; do
    diff "$D/native/$table.tsv" "$D/haswell/$table.tsv"
done
python3 -B "$U/check_sector.py" "$D/native"
```

These targets are two configurations of one x86 host. The target
receipts are [native](native.txt) and [Haswell](haswell.txt).
[targets.txt](targets.txt) gives the native then Haswell hashes.
[ring.tsv](ring.tsv) and [substeps.tsv](substeps.tsv) have headers.
Positions are metres. Momenta are normalized. The Jacobian error is
the largest absolute entry error in these coordinates. In
[ring_cost.tsv](ring_cost.tsv) and [ring_cost_haswell.tsv](ring_cost_haswell.tsv),
arms 1 and 2 are the existing formula and compensated product.
The time and allocations cover a 128-tour window. Each digest is
the six-coordinate sum over these launches.

The initial [timing harness](../audit_trajectory_2026_12_27_unit_reports/initial_cost.tsv)
used an unspecialized callback. Recover the source the reviewer read
without touching the actual probe using
`patch -s -o "$D/reviewed.jl" "$F/sector.jl" "$U/reviewed.patch"`.
The [review](../audit_trajectory_2026_12_27_unit_reports/U3_review.md)
names its SHA-256. The final script specializes the timed call and
adds a second difference interval. All common numerical columns match.

## Checks on the production tree

Run one suite at a time with private depots. On a CUDA host,
`bash "$F/backends.sh" "$D/backends"` runs the four backend scripts
with the GPU required. For the extracted checks, put the package test
dependencies on the load path as in the [development guide](../../guides/development_workflow.md).
The two extracts used `CUDA_VISIBLE_DEVICES=`. The final gate requires
CUDA active and a fresh first depot.

```bash
CUDA_VISIBLE_DEVICES= julia4 --check-bounds=yes test/run_extracted_testsets.jl \
    "No method grows a Core.Box outside the argued allowlist" \
    "CPU solver stack is thread-count invariant"
CUDA_VISIBLE_DEVICES= julia4 --check-bounds=yes test/run_extracted_testsets.jl \
    "Architecture integrity" \
    "Every exported API name appears in the registry snapshot" \
    "No tracked source or document holds a control character other than newline and tab"
unset JULIA_LOAD_PATH CUDA_VISIBLE_DEVICES OPENBLAS_NUM_THREADS
JULIA_DEPOT_PATH="$D/gate-depot:$HOME/.julia:" julia --project=. --threads=4 \
    -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```
