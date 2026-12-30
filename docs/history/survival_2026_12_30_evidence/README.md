# Replay the survival trial

Use Julia 1.12.4, four threads, the repository's manifest and a CUDA
device for the loss trace and backend comparison. Both source exports
below are ordinary scratch directories. Run from the repository root.
The exports use their own package images. On this host LocalPreferences.toml
selected CUDA runtime 13.0. Adjust that machine-local choice as needed.
Use a quiet GPU and keep one test suite active at a time.

```bash
set -eu
e=docs/history/survival_2026_12_30_evidence
tmp=$(mktemp -d)
for rev in 65d772b a8ee39e6; do
    mkdir "$tmp/$rev"
    git archive "$rev" src ext Manifest.toml Project.toml | tar -xf - -C "$tmp/$rev"
    if test -f LocalPreferences.toml; then cp LocalPreferences.toml "$tmp/$rev/"; fi
done
probe() {
    JULIA_DEPOT_PATH="$tmp/$1-depot:$HOME/.julia:" OPENBLAS_NUM_THREADS=1 \
        julia --startup-file=no --project="$2" --threads=4 "$e/$3.jl"
}
probe old "$tmp/65d772b" trace > "$tmp/s1.trace"
probe new . trace > "$tmp/current.trace"
diff -u <(grep -E '^(ids |run )' "$tmp/s1.trace") <(grep -E '^(ids |run )' "$tmp/current.trace")
probe before "$tmp/a8ee39e6" survival > "$tmp/base-survival.txt"
probe new . survival > "$tmp/survival.checked"
probe new . guard
probe new . empty
```

Compare reported gradients, turns, masks, sample sizes and reasons with
the adjacent outputs. The ID lists are exact. The per-pass reports use
one-based indices. All rejected states in the loss trace must be predicted
from the incoming coordinates and all uninstrumented masks must agree.
The drift radicand and ellipse checks are sign tests with no fitted tolerance.
The `trace.jl` snapshot reads the same element implementations on each
arm. Its independent information comes from evaluating admission separately
and from comparing against a task with no inserted observers. It cannot
establish general tracking accuracy. Use the backend driver for that check.

The following probes are **expected to fail**. Read the failure reasons.
The patch records an intermediate source candidate for the neighbour
controls. Apply it only in the new temporary export.

```bash
if probe before "$tmp/a8ee39e6" red; then exit 1; fi
cp -R "$tmp/a8ee39e6" "$tmp/draft"
patch -d "$tmp/draft" -p1 < "$e/draft.patch"
for part in guard empty; do
    if probe draft "$tmp/draft" "$part"; then exit 1; fi
done
```

The writer ran the main control on an export of a8ee39e6 and the
neighbour controls against the live intermediate code. The corresponding
patch was saved before the next source edit. The first draft of the
diagnostic harness looked for a named k1 that had already been folded into
kn[2]. The first exit observer assumed a one-based task clock. The first
attempt to include common.jl directly lacked the driver's minutes reader.
None counted as a red control. The retained probes use the stored
gradient, one-based pass numbers and the test parser's expression form.

Run the following from the final checkout with a private first depot.
The [record](../audit_survival_2026_12_30.md) and delivery commit give the
results. The last two commands must run sequentially.

```bash
export JULIA_DEPOT_PATH="$tmp/verify-depot:$HOME/.julia:"
python3 -B tools/harness/test_workflow.py -v
python3 -B tools/harness/replay.py
julia --project=. --threads=4 tools/harness/verify.jl > "$tmp/protected.tsv"
cmp tools/harness/protected.tsv "$tmp/protected.tsv"
CUDA_VISIBLE_DEVICES= julia --project=. --threads=4 test/run_extracted_testsets.jl \
    "Survival search, placed line and empty reference in Float32" \
    "Survival search, placed line and empty reference in Float64" \
    "A lost particle is a comparison, not a poison pill"
julia --project=. --threads=4 validation/symplecticity_validation.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate julia --project=. --threads=4 validation/tracking_backend_consistency.jl
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=rounding_float32,rounding_float64,turn_modulation,elements_tracking,beam_core","parallel=5"], julia_args=["--threads=4"])'
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["parallel=8"], julia_args=["--threads=4"])'
```

For the recovery exercise use an approved open harness session. While the
single backend script is running, run `python3 -B "$e/recovery.py" "$pid"`
with that Julia PID from the same checkout. Only the observer is interrupted.
The monitor requires one matching process before and after interruption.
Its output is a process identity observation. The gate has its own receipt.
