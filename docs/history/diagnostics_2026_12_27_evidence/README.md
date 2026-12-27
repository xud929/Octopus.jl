# Repeating the diagnostics checks

Run at the root of the [audited revision](../audit_diagnostics_2026_12_27.md)
with Julia 1.12.4, four threads, the tracked manifest and Python 3.11.
The GPU runs used CUDA runtime 13.0 and an RTX 4500 Ada. Keep the GPU
free for the timing comparison. Run a single suite at a time.

```bash
set -eu
F="$PWD/docs/history/diagnostics_2026_12_27_evidence"
E="$PWD/docs/history/numerical_2026_12_26_evidence"
D=$(mktemp -d "$PWD/result/check-diagnostics.XXXXXXXX")
mkdir "$D/base"
git archive 041e4dd4 src ext Project.toml Manifest.toml validation | tar -x -C "$D/base"
cp LocalPreferences.toml "$D/base/"
export JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
python3 -B "$F/verify.py"
```

`verify.py` checks the saved measurements, prints `summary.txt` and
compares both independent GPU recordings. Atomic digests and timings
can change. The following procedures generate fresh data outside the
record. Keep each depot private if using more than one process.

## CPU mesh diagnostics

```bash
(
  cd "$D/base"
  julia --project=. --startup-file=no --threads=4 "$E/mesh.jl" \
      backend=cpu threads=4 out="$D/trace" > "$D/trace.tsv"
)
python3 -B "$E/mesh_summary.py" "$D/trace.tsv" "$D/lock-order.tsv"
for name in baseline repeat; do
  mkdir -p "$D/capture/$name"
  CUDA_VISIBLE_DEVICES= JULIA_DEPOT_PATH="$D/api-$name:$HOME/.julia:" \
    julia --startup-file=no --project=. --threads=4 validation/api_migration_preservation.jl \
      out="$D/capture/$name/api" precision=both mode=numerics case=all n=1025 \
      turns=3 repeats=7 backend=cpu threads=4 > "$D/capture/$name/api.log" 2>&1
done
PYTHONPATH=validation python3 -B "$F/check_cpu.py" "$D/capture" "$D/comparison"
```

The lock trace uses the old recorder. Its columns follow the [original
guide](../numerical_2026_12_26_evidence/README.md#diagnostic-repeats).
The comparator also needs the historical CPU data in
`result/evidence_store/numerical_2026_12_26/capture`. The original
35/40 and eleven differences are specific to those archived draws and
addition orders. Regenerating old runs measures a new set of misses.
The two fixed captures must agree using the unchanged comparison.
The `across` rows compare one pre-fix capture with a fixed capture.
Those comparisons retain the original zero tolerance, even on the
means that changed by design. The raw captures on this machine can
be verified from the repository root.

```bash
(cd result/evidence_store/numerical_2026_12_26 && sha256sum --quiet -c "$E/SHA256SUMS")
(cd result/evidence_store/diagnostics_2026_12_27 && sha256sum --quiet -c "$F/SHA256SUMS")
```

For the focused tests put the package test dependencies second on
`JULIA_LOAD_PATH` as in the [development guide](../../guides/development_workflow.md).
To reproduce `negative.txt`, run the first test on the new test file
with the pre-fix package, using a private source export with the test
directory. The second test exercises reuse. Each supplied prelude is
an intentional failure in a new process. The ordinary test uses neither.

```bash
first="CPU PIC mesh means follow collision order across worker counts and schedules"
sparse="CPU PIC mesh sums skip unowned directions when slots are reused"
run_mesh_test() {
  julia --project=. --threads=4 --startup-file=no --check-bounds=yes \
    test/run_extracted_testsets.jl "$@"
}
run_mesh_test "$first" "$sparse"
for prelude in retain_slots retain_direction; do
  if OCTOPUS_EXTRACT_PRELUDE="$F/$prelude.jl" run_mesh_test "$sparse"; then
    echo "The injected defect was missed" >&2
    exit 1
  fi
done
for script in validation/*backend_consistency.jl; do
  OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 --startup-file=no "$script"
done
```

Read the failure texts against `duplicate.txt` and `stale.txt`. The other
extracted test titles and counts are in `targeted.txt` and `neighbours.txt`.
The former used `CUDA_VISIBLE_DEVICES=`. The latter requires a device.

## CPU costs

Use the same physical cores for each run. The recorded affinity was
24–27 on this host. The benchmark uses the existing PIC driver's default
physics and its cached wavefront task. Leave its environment overrides unset.

```bash
(
  export CUDA_VISIBLE_DEVICES=
  for study in recorder task_cost; do
    arms="old new"
    if [ "$study" = task_cost ]; then
      arms="old new new old"
      export OPENBLAS_NUM_THREADS=1
    fi
    for v in $arms; do
      tree="$PWD"
      if [ "$v" = old ]; then tree="$D/base"; fi
      JULIA_DEPOT_PATH="$D/time-$v:$HOME/.julia:" taskset -c 24-27 \
        julia --threads=4 --startup-file=no --project="$tree" "$F/$study.jl" "$v" \
          >> "$D/$study-$v.tsv"
    done
  done
)
```

In `old.tsv` and `new.tsv`, state rows report slice count, reversal
equality, serial digest, retained bytes and warm allocated bytes.
Each block row gives slice count, repeat, microseconds per collision
and allocated bytes over 1,000 calls. In `task-old.tsv` and `task-new.tsv`
the sample fields are index, seconds, bytes, final luminosity and the
two beam digests. Index zero warms the two-turn route and is excluded
from the timing summary. The driver warms one turn before that.

## Ring and GPU controls

```bash
OPENBLAS_NUM_THREADS=1 julia --project=. --threads=4 --startup-file=no -C native \
  -L "$E/cpu-receipt.jl" "$F/ring_rounding.jl" > "$D/native.txt"
CUDA_VISIBLE_DEVICES= OPENBLAS_NUM_THREADS=1 OPENBLAS_CORETYPE=Haswell \
  JULIA_DEPOT_PATH="$D/haswell:$HOME/.julia:" julia --project=. --threads=4 \
  --startup-file=no -C haswell -L "$E/cpu-receipt.jl" "$F/ring_rounding.jl" > "$D/haswell.txt"
diff <(tail -n +3 "$D/native.txt") <(tail -n +3 "$D/haswell.txt")
JULIA_DEPOT_PATH="$D/gpu:$HOME/.julia:" julia --project=. --threads=4 --startup-file=no \
  "$F/probe.jl" backend=cuda out="$D/solves" > "$D/gpu.tsv" 2> "$D/gpu-stderr.txt"
```

The first two lines of each ring file give the CPU target and BLAS
settings. The rest correspond to `ring_rounding.tsv`. See the
[ring controls](../audit_diagnostics_2026_12_27_unit_reports/U2_report.md)
and the [GPU table guide](../audit_diagnostics_2026_12_27_unit_reports/U3_report.md#tsv-row-guide).
The two studies are isolated from production. The probe checks repeat
identity at fixed inputs, charge clipping and the response to a shifted
grid. It reports numerical errors against an independent transform
without setting a new physics tolerance.
