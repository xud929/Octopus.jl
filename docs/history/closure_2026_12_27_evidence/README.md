# Reproducing the closure checks

Start at the repository root on the closing revision. Use Julia 1.12.4,
four threads and a private first depot. Use Python 3.11, NumPy and h5py
for replay. Keep the GPU idle except for the current Julia invocation.
The timing arms run in one process in alternating orders.

```bash
set -eo pipefail
H="$PWD/docs/history"
E="$H/closure_2026_12_27_evidence"
R="$H/audit_closure_2026_12_27_unit_reports"
F="$H/trajectory_2026_12_27_evidence"
U="$H/audit_trajectory_2026_12_27_unit_reports"
D=$(mktemp -d "$PWD/result/closure.XXXXXXXX")
X="$PWD/result/evidence_store"
export PYTHONPATH="$PWD/validation" JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
julia4() { julia --project=. --threads=4 --startup-file=no "$@"; }
```

## Readers

The archives on this machine are described in the
[previous reproduction guide](../trajectory_2026_12_27_evidence/README.md)
and the [numerical guide](../numerical_2026_12_26_evidence/README.md).
Use scratch copies of the original readers to repeat the negative controls.
The old tests must fail at the final assertion. The old directory check
also fails when a record disappears. The reports in valid.txt are hashed
as JSON with sorted keys, including full-precision numbers and file hashes.

```bash
for campaign in numerical_2026_12_26 trajectory_2026_12_27; do
    (cd "$X/$campaign" && sha256sum --quiet -c "$H/${campaign}_evidence/SHA256SUMS")
done
mkdir "$D/original"
git archive 5781a88b Manifest.toml validation/api_migration_preservation.jl | tar -x -C "$D"
for f in api_migration_compare turn_value_preservation turn_value_distances; do
    git show "5781a88b:validation/$f.py" > "$D/original/$f.py"
done
PYTHONPATH="$D/original" python3 -B "$U/receipt_control.py" | diff "$U/receipt.txt" -
if PYTHONPATH="$D/original" python3 -B "$E/readers.py" > "$D/red"; then exit 1; fi
diff "$E/red.txt" "$D/red"
python3 -B "$E/readers.py" | diff "$E/green.txt" -
for dir in "$D/original" "$PWD/validation"; do
    PYTHONPATH="$dir" python3 -B "$E/readers.py" baseline | diff "$E/valid.txt" -
done
python3 -B "$U/replay.py" | diff "$U/historical.txt" -
for test in probe archives directory; do
    python3 -B "$R/$test.py" | diff "$R/$test.txt" -
done
python3 -B validation/api_migration_compare_toml.py --self-test
A="$X/turn_values_stage0_2026_12_20"
C="$X/turn_values_stage8_2026_12_22"
for arm in "$A" "$C"; do (cd "$arm" && sha256sum --quiet -c summary/SHA256SUMS); done
for dir in "$D/original" "$PWD/validation"; do
    out="$D/$(basename "$dir")-distance"
    rc=0
    python3 -B "$dir/turn_value_distances.py" "$A" "$C" "$out" > "$out.txt" || rc=$?
    test "$rc" = 1
    diff "$out.txt" "$E/distances.txt"
    (cd "$out" && sha256sum -c "$E/distance_hashes.txt")
done
```

## Constant-scale spectral deposition

The first process is a fresh baseline. Two independent invocations of
[trajectory.jl](trajectory.jl) and the [plane check](planes.jl) use the
original drivers with [constant.jl](constant.jl) providing the integer
accumulator. The original [format guide](../trajectory_2026_12_27_evidence/README.md)
applies. The `fixed` arm always means the new constant scale here. For each
plane `inputs` now includes the combined bytes of both limbs and clipping
scratch. A `boundary` row compares the same node before and after adding
the distant 512th source. The `bias` rows give precision, route, x, y,
integer error in units of 2⁻⁶², total error after rounding the grid into
the field type, peak integer-grid error in particle charges and clipped
charge. A `tiny` row gives precision, route, wall flag, exact, atomic,
sorted and fixed charge at the node and the separate drop counter.

```bash
python3 -B "$R/charge_check.py" | diff "$R/charge_check.txt" -
nvidia-smi --query-compute-apps=pid,process_name --format=csv
julia4 "$H/diagnostics_2026_12_27_evidence/probe.jl" backend=cuda out="$D/base" > "$D/baseline.tsv"
for k in 1 2; do
    t="$D/traj$k"
    mkdir "$t"
    julia4 "$E/trajectory.jl" backend=cuda out="$t/capture" > "$t/trajectory.tsv" 2> "$t/run.err"
done
python3 -B "$F/replay.py" "$D/traj1" "$D/traj2" > "$D/traces.tsv"
python3 -B "$F/reject.py" "$D/traj1" | diff "$E/reject.txt" -
julia4 "$E/planes.jl" backend=cuda out="$D/planes" > "$D/planes.tsv"
```

A third process repeated the trajectory measurements with the GPU
exclusive and host affinity restricted to the four physical cores outside
the shared MPI workload. On the recorded host use the following commands.
Adapt CPU and memory node IDs on another host. Replay 1 against 3 to check
the same captures against a process with different CPU placement.

```bash
t="$D/traj3"
mkdir "$t"
numactl --physcpubind=38-41,102-105 --membind=1 julia --project=. --threads=4 --startup-file=no \
    "$E/trajectory.jl" backend=cuda out="$t/capture" > "$t/trajectory.tsv" 2> "$t/run.err"
python3 -B "$F/replay.py" "$D/traj1" "$t" > "$D/traces13.tsv"
```

For the archived inputs, verify each file before replay. Exclude the
unsuffixed copies of the last window. Fresh timings, metadata and
floating atomic results vary.

```bash
B="$X/closure_2026_12_27"
(cd "$B" && sha256sum --quiet -c "$E/SHA256SUMS")
python3 -B "$F/replay.py" "$B/traj1" "$B/traj2" | diff "$E/traces.tsv" -
python3 -B "$F/replay.py" "$B/traj1" "$B/traj3" | diff "$E/traces13.tsv" -
python3 -B "$E/check_charge.py" | diff "$E/charge.txt" -
```

## Order-four sector

[sector.jl](sector.jl) uses the named clone, high-precision rotation,
direct polynomial derivative and reference convergence test from the
[original study](../trajectory_2026_12_27_evidence/sector.jl). It evaluates
native tracking in both precisions with the signed design substeps
read back from the compiled maps. `steps.tsv` covers both signs and a
skew-coupled pair. `ring.tsv` uses one tour with and without the 1/256
coupling kick after each of eight cells. In both tables `ratio4` and
`ratio6` use the Float64 analysis on the computed Jacobian, `native4`
and `native6` apply the production matrix validator after rounding the
scaled matrix to T. The limit is one. `imax,jmax` identify the row and
column of the largest absolute Jacobian error. The signed value at
that entry is recorded beside it. `attribution.tsv` gives the Float64
reference entry and signed errors with no compensation, both signs,
positive only, and negative only for the union of the two peak locations.
[optics.jl](optics.jl) recomputes the Jacobian with the public Float64
linearization on Float32 coefficients.

In `parameters.tsv` the signed substep index is 1 for positive and 2 for
negative. The half-width of each centered difference is two to the
`power` column in the input units. The error, error against the same
secant in high precision and truncation component are infinity norms.
`gain.tsv` varies a common multiplier of both body kicks with fixed
faces. Its errors use a complex step against a 256-bit centered
difference. For each reference the refinement column is the maximum
change when the high-precision difference interval changes.

[device.jl](device.jl) measures a skewed tour of 32,768 particles per
invocation. The first two inputs are the origin and the displaced
point. The remaining particles differ in x by multiples of 2⁻²⁹ m.
Arm 1 uses the original step and arm 2 the compensation. The two rows
per arm in `points.tsv` report the maximum error over the six coordinates
and all device coordinates for the first two inputs. CUDA event times
in `device.tsv` are seconds. Each pair shares a repeat index. All
launches use the same fixed inputs. The checksum covers the entire
output array. CPU and GPU scratch allocation, register count and
compilation time are recorded separately. These are kernel clocks,
excluding design construction and transfers.

```bash
CUDA_VISIBLE_DEVICES= julia4 "$E/sector.jl" "$D/ring"
CUDA_VISIBLE_DEVICES= julia4 "$E/optics.jl" "$D/optics"
python3 -B "$R/check_origins.py" "$D/ring" | diff "$R/origins.txt" -
nvidia-smi --query-compute-apps=pid,process_name --format=csv
julia4 "$E/device.jl" "$D/device"
python3 -B "$E/check_ring.py" | diff "$E/ring.txt" -
```

The archived device command used
`numactl --physcpubind=38-41,102-105 --membind=1 julia --project=. --threads=4 --startup-file=no`
on the shared two-socket host. The CPU study used the ordinary four-thread
command above. The [conditions](conditions.txt) identify periods of high
host load. The initial GPU attempt stopped at compilation. To reproduce
that refusal, drop the specialized drift overload in a temporary copy.

```bash
sed -e '8,9d' -e "s|include(\"sector.jl\")|include(\"$E/sector.jl\")|" "$E/device.jl" > "$D/first.jl"
if julia4 "$D/first.jl" "$D/first" > "$D/first.log" 2>&1; then exit 1; fi
grep 'unsupported dynamic function invocation (call to drift' "$D/first.log"
```

## Integrated checks

The [backend driver](../trajectory_2026_12_27_evidence/backends.sh)
requires CUDA explicitly. Run one suite at a time. For extracted tests
make the test-only dependencies available per the
[development guide](../../guides/development_workflow.md). The first
two Julia commands use that load path, with CUDA hidden. The final gate
uses the normal load path and CUDA active.

```bash
bash "$F/backends.sh" "$D/backends"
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
