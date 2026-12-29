# Reproduce the Gaussian field selection study

All paths below start at the Octopus root. The opening revision is
`0ca058ed`. Use Julia 1.12.4 and an RTX 4500 Ada or comparable CUDA device.
Keep each independent run in a private first depot and run one suite at
a time. Timing data are from a shared 128-thread host. Pin to free cores
when available. The opening timing comparison and the generated code
read the revision's Julia source in fresh processes.

```bash
export OPENBLAS_NUM_THREADS=1
export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:"
export E="$PWD/docs/history/gaussian_2026_12_28_evidence"
F="$PWD/docs/history/gaussian_selection_2026_12_28_evidence"
W="$(mktemp -d)"
Q=src/elements/gaussian_quadrature.jl
python3 "$F/analyze.py"
```

The log names without a unit subdirectory are the lead's runs.
`summary.txt` is the saved output of `analyze.py`.
The summary reader requires Python 3.10 or newer and the saved text
receipts. The paired ratios divide quadrature by the same repetition of
standard. A range wholly above one flags a consistent slowdown. Neither
a timing budget nor a transfer of these results to other GPUs is assumed.

## Opening revision

Use a clean local archive, leaving the current checkout untouched.
The checkout used a local CUDA preference. Carry the machine's own
preferences into the archive if needed. The new probes in `$F` stay in
the outer tree. All `@eval` and specialization probes below belong in
fresh processes. The hard-cut probes require the old method signatures.

```bash
git archive 0ca058ed src ext Project.toml Manifest.toml \
  docs/history/gaussian_2026_12_28_evidence \
  docs/history/faces_offset_horner_2026_12_13_evidence/H | tar -x -C "$W"
(
  cd "$W"
  export E="$PWD/docs/history/gaussian_2026_12_28_evidence"
  julia --project=. -t4 "$E/edge.jl"
  sed 's/candidate.jl/gl16.jl/;s/"gl24"/"gl16"/;s|@__DIR__|ENV["E"]|g' "$E/edge.jl" > edge16.jl
  julia --project=. -t4 edge16.jl
  julia --project=. -t4 "$E/witness.jl"
  julia --project=. -t4 "$F/edges.jl"
  for f in delay_matched regions horner; do julia --project=. -t4 "$E/$f.jl"; done
  julia --project=. -t4 "$F/U1/rejoin.jl" "$W/sass"
  python3 "$F/U1/jumps.py" "$W"/sass/*.sass
  julia --project=. -t4 "$F/U1/replaybase.jl"
  julia --project=. -t4 "$F/U1/host_sequence.jl" detail 4 tree p pc b a c weid
  julia --project=. -t4 "$F/U1/host_sequence.jl" plain 4 tree p pc b a c weid
  julia --project=. -t1 "$F/U2/probe.jl"
  cp "$F/U2/snapshot.jl" "$W/"
  julia --project=. -t1 snapshot.jl
  julia --project=. -t4 "$F/U3/cache_stats.jl"     # expected assertion failure
  julia --project=. -t4 "$F/U3/unsupported_coupling.jl"
)
julia --project=. -t4 "$W/snapshot.jl" read
```

`hard16.txt`, `hard24.txt`, `oldwitness.txt`, `oldorder.txt`,
`oldregions.txt` and `olddelay.txt` preserve the baselines. `redges.txt`
is the expanded scan on the old revision with the smooth rule installed
by `edges.jl`. The experimental arithmetic in `quadrature.jl` mirrors
the initial implementation. The installed methods in the real tracking
and field runs below come directly from `src/`. The two GPU attribution
runs are separate. `U1/` holds the reading unit's receipts. `rejoin.txt`,
`jumps.txt`, `delay.txt` and `attribution.txt` are the lead's rerun.
The kernel assembly excerpts and digests are in each replay. Full assembly
can be regenerated. The host sequence uses Linux CPU and thread clocks.
The `detail` and `plain` runs are separate processes. Summarize their
logs with `python3 "$F/U1/sequence.py" "$F/sequence.txt"` and repeat
with `plain.txt`. The opening GPIC failures are in `cache.txt` and `coupling.txt`.
`dynread.txt` reads the pre-selector dynamic snapshots on the changed tree.

## Numerical controls and matched tasks

Use an environment with ForwardDiff 1.5.1 on the load path for the AD
probes and the test dependencies for extracted tests. The main project
is first, for example `JULIA_LOAD_PATH="@:/path/to/test-env:@stdlib"`.
An earlier scratch attempt using only a project with ForwardDiff as a
weak dependency failed to import it and contributed no measurement.

```bash
for f in fields endpoint residual inject boundary big; do
  julia --project=. -t4 "$F/$f.jl"
done
python3 "$F/prepare.py" "$W/runs"
julia --project=. -t4 "$W/runs/witness.jl"
for m in standard candidate; do julia --project=. -t4 "$W/runs/windows.jl" "$m"; done
for dev in cpu cuda; do
  n=16384
  if [ "$dev" = cuda ]; then n=131072; fi
  julia --project=. -t4 "$F/panels.jl" "$dev"
  julia --project=. -t4 "$W/runs/consumers.jl" "$dev" "$Q"
  julia --project=. -t4 "$W/runs/probe.jl" "$dev" "$n" 9 3 both "$Q"
  julia --project=. -t4 "$W/runs/long.jl" "$dev" 4096 7 128 64 "$Q"
done
julia --project=. -t4 "$W/runs/resources_only.jl" cuda "$Q"
cp "$F/half.jl" "$F/spills.jl" "$W/runs/"
for t in 32 64; do
  julia --project=. -t4 "$W/runs/spills.jl" cuda 131072 9 3 "$t" "$Q"
done
julia --project=. -t4 "$W/runs/half.jl" cpu 16384 9 3 64 "$Q"
julia --project=. -t4 "$W/runs/half.jl" cuda 131072 9 3 64 "$Q"
julia --project=. -t4 "$F/float32-check.jl"
julia --project=. -t4 "$F/store32.jl"
julia --project=. -t4 "$F/repeat32.jl"
julia --project=. -t4 "$F/repeat32.jl"
```

`prepare.py` adapts the prior committed inputs and analysis routines
without editing a historical file. It replaces prototype overrides
with the public option. In the generated scripts, `candidate`, `Variant`
and the first Boolean in a pair select quadrature. The second Boolean
selects fusion. The file argument to each timing script is hashed for
provenance. Neither live arm loads replacement tracking code. The
resource pass instruments the launcher in its own process. Its warp
counts replay first-turn inputs and distinguish one panel from multiple
panels. No hardware divergence counters were collected.

The inlining experiments use separate processes. The CPU inlining
diagnostic runs in original, changed and restored order. Its GPU twin
rotates previously compiled kernels. The two early Float32 probes
`float32.jl` and `addback32.jl` deliberately retain the failing final
digest assumptions. The corrected `float32-check.jl` prints movement
for both strengths. `store32.jl` records intermediate impulses and stores.
`repeat32.jl` repeats the largest luminosity difference on both methods.
See `precision.txt` and `store32-checked.txt`. This checks consumption and
finiteness, separate from the Float64 trajectory screen.

`fields.txt` uses independent log-grid derivatives of the original
semi-infinite potential. The H column is the CPU spatial derivative
from ForwardDiff. `endpoint.txt` compares linearly extrapolated values
and normal derivatives. `residual.txt` locates each standard arm's
worst angle at step 1e−5, compares both other arms at that angle, and
reports the two peak AD residuals across all angles. `inject.jl` loads
`properties.jl` and removes the two weight derivatives separately.
`boundary.jl` forces a standard result under a quadrature tag.

The header hashes identify the quadrature source at each launch.
`c1fdd036` predates the final host-only node convergence check, comments
and expanded help, `1816a537` predates the final flat-beam cost sentence.
The working-precision operations used by the kernels are identical.
`live-cpu.txt` is the first comparison, before the new artifact rows.
`repeat-live-cpu.txt` and `live-gpu.txt` use those rows. The CPU and
CUDA time series bracket fresh executions on the original inputs.
CUDA task spans include dispatch gaps. Weak device spans replay the
kernels alone. `monitor.txt` samples the later part of the comparisons
and the host sequence. Other local checks could hold contexts during
measurements. The timing spread matters, particularly for small tasks.

## Verification

```bash
for titles in select neighbours retry; do
  mapfile -t names < "$F/$titles.titles"
  if [ "$titles" = neighbours ]; then
    names+=("Gaussian field evaluator selection, precision, snapshots and continuation")
  fi
  julia --project=. -t4 test/run_extracted_testsets.jl "${names[@]}"
done
julia --project=. -t4 "$F/targets.jl"
julia --project=. -t4 "$F/closures.jl"
julia --project=. -t4 "$F/core.jl"
julia --project=. -t4 "$E/layout.jl"
julia --project=. -t4 validation/symplecticity_validation.jl
export OCTOPUS_REQUIRE_GPU_CONTRACT=1
julia --project=. -t4 -L "$E/U1/load.jl" validation/near_round_gaussian_transition.jl
for name in tracking strong_strong_gaussian strong_strong_pic_cache; do
  julia --project=. -t4 "validation/${name}_backend_consistency.jl"
done
```

The CPU selector run hid the device explicitly. The CUDA selector run
used the same seven titles. The neighbor run includes a second pass on
the snapshot block with a dynamic input. `closure-red.txt` preserves the
first failing scan. `closures.txt` and `closures-fixed.txt` give the call
method census before and after the reader change. `layout.txt` includes
an isolated synthetic skip sentinel. No canceled fast lane was restarted.
The commit carries the final full-gate receipt and log hash. `ci559.txt`
is for the earlier delivered push.
