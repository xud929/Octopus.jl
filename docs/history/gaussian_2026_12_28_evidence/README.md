# Reproducing the Gaussian comparisons

Run the probes from the Octopus project root. Each program runs in a new
Julia process. Some specialize methods in that process. Never load the
probes into an interactive session that will do production tracking.

```bash
E=docs/history/gaussian_2026_12_28_evidence
W=docs/history/simplification_batch_s4_2026_12_13_evidence/W/probes
H=docs/history/faces_offset_horner_2026_12_13_evidence/H/probes
export OPENBLAS_NUM_THREADS=1
export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:"
python3 "$E/analyze.py"
```

The Python reader (Python 3.10 or newer) uses the saved samples. It reports medians, paired
ratios and extrema, with every regime separate. The underlying logs in
this directory have the extension `.txt`. Times will vary. See
[the report](../audit_gaussian_2026_12_28.md) and [the opening criteria](scope.txt).
CPU benchmarks used four Julia threads. The matched weak GL24 CPU runs used
cores 25–28, the live CPU run with GL24 used 35–38. The host had
other users. The GPU probes use one RTX 4500 Ada. Other campaign
diagnostics could overlap on that GPU. Device spans around entire tasks
include host launch gaps. The isolated kick microbenchmarks record CUDA
events around the kernels. Static occupancy and first-slice or replayed
branch masks supplement the timings. No hardware divergence counter was
available. See the load and process samples in `monitor/`.

## Before and after

The opening revision is `375cab07`. The files `baseline.txt`, `wide.txt`,
`quad.txt`, `transition-before.txt`, `control.txt` and
`ref-before.txt` preserve the corresponding starting readings. Run the
scripts from a copy of this evidence directory for the opening revision.
The committed regression tests exercise the old failures. Diagnostic
files keep the resulting errors, including intermediate failures.

```bash
julia -t4 --project=. "$E/baseline.jl"
julia -t4 --project=. "$W/wide_beam_digits.jl"
julia -t4 --project=. "$W/near_axis_quadrature.jl"
julia -t4 --project=. test/run_extracted_testsets.jl "Near-round Gaussian transition"
julia -t4 --project=. "$E/weak/alloc.jl"
julia -t4 --project=. "$E/weak/box.jl"
julia -t4 --project=. "$E/allocation_pair.jl"
```

The control with `OCTOPUS_EXTRACT_PRELUDE="$PWD/$W/prelude_transition.jl"`
applies only to the old transition test. The paired allocation probe
parses the original CPU function from Git. Arm 1 is the opening loop,
arm 2 the corrected one. Discard rounds 1 and 2. The four-thread
`control` logs include the dual probe followed by `weak/alloc.jl`.
The [CPU reference report](../audit_gaussian_2026_12_28_unit_reports/U1_report.md)
lists the separate commands for the probes in `U1/`. Use a scratch
environment providing ForwardDiff 1.5.1 for the AD runs. The CPU injection
receipt includes three intentionally failing runs.

## Fields and six-dimensional checks

```bash
julia -t4 --project=. "$E/device.jl"
julia -t4 --project=. "$E/fields.jl"
julia -t4 --project=. "$E/edge.jl"
julia -t4 --project=. "$E/windows.jl" standard
julia -t4 --project=. "$E/windows.jl" candidate
julia -t4 --project=. "$E/witness.jl"
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia -t4 --project=. -L "$E/U1/load.jl" validation/near_round_gaussian_transition.jl
julia -t4 --project=. validation/symplecticity_validation.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia -t4 --project=. validation/tracking_backend_consistency.jl
```

`fields.txt` measures the actual arithmetic in `candidate.jl`. The
independent reference uses the semi-infinite potential and the rounded
inputs. Each map row gives arm, case, coordinate, CPU and CUDA distances
from the reference, cross-backend distance and applicable declaration.
The case headers include the reader's verification and violations.
The test-only principal-response specialization applies to Float64.
BigFloat still calls the package reference. Symplectic residuals in
`windows.jl` use the transition script's original covariance and step.
`edge.jl` varies both, including two nonzero alphas. For `edge16.txt`
replace `candidate.jl` by `gl16.jl` and the output label `gl24` by `gl16`
in a scratch copy beside the inputs.

## Cost and trajectory controls

```bash
julia -t4 --project=. "$H/h_cost_gpu_events.jl" 5 tree q tu uq
julia -t4 --project=. "$H/h_explore.jl" "$(mktemp -d)" tree q tu uq
julia -t4 --project=. "$E/horner.jl"
julia -t4 --project=. "$E/regions.jl"
julia -t4 --project=. "$E/delay_matched.jl"
julia -t4 --project=. "$E/live/addback_controls.jl"
julia -t4 --project=. "$E/live/resources_only.jl" cuda "$E/candidate.jl"
julia -t4 --project=. "$E/weak/probe.jl" cpu 16384 9 3 both "$E/candidate.jl"
julia -t4 --project=. "$E/weak/probe.jl" cuda 131072 9 3 both "$E/candidate.jl"
julia -t4 --project=. "$E/weak/probe.jl" cpu 16384 9 3 64 "$E/gl16.jl"
julia -t4 --project=. "$E/weak/probe.jl" cuda 131072 9 3 64 "$E/gl16.jl"
for backend in cpu cuda
do
    for rule in candidate gl16
    do
        julia -t4 --project=. "$E/weak/long.jl" "$backend" 4096 7 128 64 "$E/$rule.jl"
        julia -t4 --project=. "$E/live/consumers.jl" "$backend" "$E/$rule.jl"
    done
done
```

In `horner-order.txt` the fourth column is the sorting flag. In
`regions.txt` it identifies pairs of series (0), rational (4) or
continued-fraction (8) calls. Columns 5–9 are registers, occupancy,
median ns per particle, samples and the six-coordinate hash. In
`delay-matched.txt` discard block zero. The host wait includes device
time. Each staged turn launches once. A first diagnostic with a single
multi-turn kernel conflated launch counts and is excluded.

The weak study uses `(candidate, fused)` as its two flags. The survey
changes the centroid slope, aspect ratio and order independently. The
ring adds boosts and the map. The CUDA fusion experiment uses the
internal wrapped-beam implementation. The public CUDA task remains
isolated. The [weak tracking report](../audit_gaussian_2026_12_28_unit_reports/U2_report.md)
describes the one-thread controls in `weak/`. The original GPU diagnostic
reused a local argument name for two kernels. Its failed launch yielded
no result. The committed probe has distinct names and checks every
standalone device replay against its end-to-end digest.

See [the live solver report](../audit_gaussian_2026_12_28_unit_reports/U3_report.md)
for the independently tested add-back and the initial rejected pilot.
The post-timing CPU branch counter runs after `live/consumers.jl` in
the same process. The GPU resource pass runs separately. In the standard
arm the reported mask is the hypothetical choice on those inputs.
`candidate.jl` uses 24 nodes and `gl16.jl` changes only that count.
The earlier 16-node check accessed the rule inside its loading scope and
produced a Julia world-age warning. The assertion now runs at top level.
The long runs use the corrected loader. The scripts never add a public
configuration choice.

## Verification receipts

The [CI 558 receipt](ci558.txt) is for the preceding batch. Local
verification for this change includes the following.

- `structure.txt` and `layout-clean.txt` cover the structural blocks and
  the isolated layout probe. The latter runs with
  `julia -t4 --project=. --depwarn=error "$E/layout.jl"`.
- `ref-standalone.txt`, `ref-suite.txt`, `extra-pass.txt` and
  `confirm-final.txt` name every selected testset. Run
  `julia -t4 --project=. test/run_extracted_testsets.jl "title"` for
  each heading, adding the scratch ForwardDiff environment for the dual
  checks. `targets.jl` writes a temporary registry snapshot and checks
  both effectiveness contracts. See `targets.txt` for the undecided cases.
- The full gate has its own receipt and log hash in the implementation
  commit. Only that gate accounts for every suite file. Earlier failed
  probes in this directory have no gate authority.
