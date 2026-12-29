# Reproducing the 2026-12-29 Gaussian comparisons

Use the Octopus root, Julia 1.12.4 with four default threads and a CUDA
device. The measured device was an RTX 4500 Ada. The archived input is
`29a16a53`. Its implementation is `0aa5a5d2`. Use separate processes
and private first depots. Do not run concurrent suites. The numerical
and extracted probes use the test dependencies on the load path
(in particular ForwardDiff 1.5.1). The full gate uses the ordinary
project and Pkg's test environment.

```bash
export OPENBLAS_NUM_THREADS=1
export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:"
export JULIA_LOAD_PATH="@:$TEST_ENV:@stdlib"  # the project's test environment
export E="$PWD/docs/history/gaussian_2026_12_28_evidence"
F="$PWD/docs/history/gaussian_selection_2026_12_28_evidence"
H="$PWD/docs/history/gaussian_standard_2026_12_29_evidence"
export D="$(mktemp -d)"
mkdir "$D/open"
git archive 29a16a53 src ext Project.toml Manifest.toml validation | tar -x -C "$D/open"
if test -f LocalPreferences.toml; then cp LocalPreferences.toml "$D/open/"; fi
python3 "$F/prepare.py" "$D/before"
cp "$F/"{half,spills}.jl "$D/before/"
python3 "$H/prepare29.py" "$D/after"
```

## Tracking and costs

Run this block once with `which=before` and once with `which=after`.
The common preparation script adapts the previous committed harnesses.
Only the diagnostic predicates and transition probes change in the
second preparation. No timing arm installs a different field under a
production tag. The inlining and resource controls run separately and
intentionally change method definitions in their own processes.

```bash
(
    R="$D/$which"
    if test "$which" = before; then cd "$D/open"; fi
    Q=src/elements/gaussian_quadrature.jl
    julia --project=. -t4 "$R/witness.jl"
    for mode in standard candidate; do julia --project=. -t4 "$R/windows.jl" "$mode"; done
    for dev in cpu cuda; do
        n=16384
        if test "$dev" = cuda; then n=131072; fi
        julia --project=. -t4 "$R/probe.jl" "$dev" "$n" 9 3 both "$Q"
        julia --project=. -t4 "$R/consumers.jl" "$dev" "$Q"
        julia --project=. -t4 "$R/long.jl" "$dev" 4096 7 128 64 "$Q"
        julia --project=. -t4 "$R/half.jl" "$dev" "$n" 9 3 64 "$Q"
    done
    julia --project=. -t4 "$R/resources_only.jl" cuda "$Q"
    for t in 32 64; do julia --project=. -t4 "$R/spills.jl" cuda 131072 9 3 "$t" "$Q"; done
)
python3 "$H/analyze.py"
```

The working copies were local archives with matching CUDA preferences. `before-*` and `after-*` are the primary receipts.
`repeat-before-*` and `repeat-after-*` are CPU reruns on the same cores
in each pair. During the original CPU weak comparison an unrelated
pinned workload started on core 33. The later comparisons use the
reruns for conclusions. GPU wall clocks include host delay. Use the
device column for the short weak run and both wall and stream times
for the live runs. The weak CUDA fused case probes the wrapped kernel.
The supported public CUDA task path uses isolated luminosity tracking.

### Compiler boundary experiments

The `before` files use the opening tree. The `after` and
`repeat-after` files use the repaired algorithms with the refinement
loop inlined on both backends (quadrature source hash beginning
`48deeb98`). `universal` uses a single `@noinline` in place of `@inline`
on `_gaussian_half` (`d4747704`) on CPU. `alt` applies the call boundary
only on the device (`3bffee6f`). The first attempt put the device
method before `Beam.jl` defined `_HAS_CUDA`. That attempt failed to
load and provided no timing. The device method belongs in the existing
CUDA region in `src/track/strong_beam_track.jl`.

To reproduce the compiler comparison, use the same arguments above
with each source in its own local archive. The recorded `after`
inlining controls require the inline revision. The alternate revision
uses the same input generator and measurements apart from those
controls. The first launch shape experiment overwrites only the
chosen annotation in a fresh process. The final tree is the inline
revision. For the independent device control apply the reverse patch
below to its own copy, also using the after drivers.

```bash
Q=src/elements/gaussian_quadrature.jl
mkdir "$D/inline"
git archive HEAD src ext Project.toml Manifest.toml validation | tar -x -C "$D/inline"
if test -f LocalPreferences.toml; then cp LocalPreferences.toml "$D/inline/"; fi
cp -r "$D/inline" "$D/overlay"
(cd "$D/overlay" && git apply -R --unidiff-zero "$H/inline.patch")
cp -r "$D/inline" "$D/universal"
sed -i 's/^@inline function _gaussian_half(/@noinline function _gaussian_half(/' "$D/universal/$Q"
```

The `after-weak-cpu` record was affected by a second job. The summary
uses `repeat-before` and `repeat-after` on the same four cores for all CPU
tables and for the CUDA live table. The repeated CUDA run covers the live
cases only, so the long CUDA results for that comparison are the original
before and after files. All `alt` runs include the device overlay in the
source, and the CPU keeps its inline behavior. The `universal` long and
live CPU control uses the same four cores as the final CPU comparison.
The microbenchmarks in `half` and `spills` change methods in a process,
whereas `alt` and `universal` start with the methods already defined.
The first `alt` CPU compile error is in [overlay-load.txt](overlay-load.txt).

The first Boolean in a weak pair or a long sample selects quadrature
and the second selects fusion. `candidate` means quadrature on both
revisions. Each weak group rotates the arms and restores the same six
arrays before every sample. `# control` gives the strengths, slice count,
losses and SHA-256 of the six final arrays. The timing loop checks the
digest and luminosity every repetition. The ring is seven slices with
both boosts and Linear6D. Survey cases use the same number of slices.
The live case has 4,096 particles in each beam, three slices per beam
and the hybrid grid is 32 by 32. For both one and 64 turns the order
of the two arms alternates for seven pairs. Separate diagnostics use
the same inputs and read actual field tags. `resources` uses a separate
launch wrapper and PTXAS. Warp masks are input replays, not hardware
divergence counters. See also the [selection study](../gaussian_selection_2026_12_28_evidence/README.md)
for the underlying drivers, screens and definitions.

## Fields, negative controls and instruments

```bash
julia --project="$D/open" -t4 "$D/after/fields.jl"  # same grid on the opening code
for script in fields endpoint residual inject big float32-check store32; do
    julia --project=. -t4 "$D/after/$script.jl"
done
for script in impulses edgecheck chain overrides pair fast frame nodetest; do
    julia --project=. -t4 "$H/$script.jl"
done
for bits in 256 512 1536; do
    timeout -k 10s 180s julia --project=. -t4 "$H/threaded.jl" "$bits"
done
timeout -k 15s 550s julia --project=. -t4 "$H/cold.jl" 256 512 1536
python3 "$H/choose.py"
```

`fields` uses both refinements of the log integral over the original
semi-infinite variable. The spatial Jacobian comes from CPU AD.
`edgecheck` extrapolates traces on each side of the standard boundaries,
and `endpoint` does this for the adaptive rule. `residual` compares
the complete nonzero-alpha map and the widened map with AD and four
finite differences. `chain` and `inject` deliberately degrade the rules
so a missing weight derivative cannot hide under the integration error.
`impulses` tests the shared weak and live collision-point routine and both
PIC interfaces at zero incoming momentum, then also stores the kick on
a nonzero initial momentum. `store32` instruments the actual CPU hybrid
stores. `float32-check` reads each live route and compares both beams.
`choose` is a preliminary NumPy order screen at unit variance. Its
64-node binary64 comparator cannot resolve the rounding floor.

To reproduce the red controls, keep the old and experimental trees
separate. The transient files are solely for reproduction.

```bash
cp -r "$D/open" "$D/first"
(cd "$D/first" && git apply --unidiff-zero "$H/first.patch")
for r in trial trial2; do cp -r "$D/open" "$D/$r"; done
cp "$H/core.jl" "$H/core2.jl" "$D/"
python3 "$H/candidate.py" "$D"
python3 "$H/candidate2.py" "$D"
for dev in cpu cuda; do julia --project="$D/trial" -t4 "$H/panelprobe.jl" "$dev"; done
julia --project="$D/trial" -t4 "$H/fields.jl"
julia --project="$D/trial2" -t4 "$H/fields2.jl"
julia --project="$D/trial2" -t4 "$H/panelprobe.jl" cpu
julia --project="$D/open" -t4 "$H/pre.jl"                 # expected failure
julia --project="$D/open" -t4 "$H/stateprobe.jl"          # expected failure
julia --project="$D/open" -t4 "$H/cold.jl" 256 512 1536 # expected failure
julia --project=. -t4 "$H/format-red.jl"                  # expected failure
julia --project=. -t4 "$H/format-green.jl"
for script in overrides pair fast frame; do julia --project="$D/first" -t4 "$H/$script.jl"; done
CUDA_VISIBLE_DEVICES='' julia --project="$D/first" -t4 -L "$E/U1/load.jl" "$D/open/validation/near_round_gaussian_transition.jl"
```

`trial` blends back into the old response. `trial2` reforms the tail.
`first.patch` reconstructs the reading units' source before the neighbor
fixes. `draft-*` records that state, including the intermediate CUDA
timings. The original `stateprobe-red` used `kernel1.jl` and included
two incorrect assumptions about luminosity without a diagnostic.
`pre-red` uses the corrected `kernel.jl` and reports a sample of the
failures plus complete counts. `neighbors` initially used a table with
an invalid zero nominal. `overrides` sets the nominal and tests both
placement and direct edits. `draft-chain` preserves an invalid Julia
literal in the first injection attempt. The corrected cases are in
`fixed-chain`. Probe output ending in a Julia load error only counts
when the documented assertion itself ran.

## Targeted verification

```bash
mapfile -t names < "$H/all.titles"
julia --project=. -t4 test/run_extracted_testsets.jl "${names[@]}"
for script in targets core closures; do julia --project=. -t4 "$F/$script.jl"; done
julia --project=. -t4 "$E/layout.jl"
julia --project=. -t4 validation/symplecticity_validation.jl
export OCTOPUS_REQUIRE_GPU_CONTRACT=1
julia --project=. -t4 -L "$E/U1/load.jl" validation/near_round_gaussian_transition.jl
for name in tracking strong_strong_gaussian strong_strong_pic_cache; do
    julia --project=. -t4 "validation/${name}_backend_consistency.jl"
done
mapfile -t injected < "$H/inject.titles"
CUDA_VISIBLE_DEVICES='' OCTOPUS_EXTRACT_PRELUDE="$H/ignore.jl" julia --project=. -t4 test/run_extracted_testsets.jl "${injected[@]}"
```

The standalone CPU-only diagnostic `cpu-contracts.jl` deliberately
requires both arms. With CUDA hidden it stopped on the skipped public
configuration result. It provides no evidence on element effectiveness.
See the separate active-device run of `targets.jl` for both contracts.
`meta.jl` exercises metadata and help only. Run `census.jl cpu` for
the explicit CPU-only Gaussian rounding set or `census.jl both` with CUDA.

The last command in the verification block is expected to fail. It retains the requested field
tag and substitutes the wrong impulse at the consumer. The full
four-thread gate uses the staged tree and the command, exclusions,
accounting and log digest recorded in the local commit message.
