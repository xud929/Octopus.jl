# Reproducing the performance round

Run from the project root on Julia 1.12.4. These are manual measurements.
Use four Julia threads, one BLAS thread, private first depots, identical
Julia flags across revisions and a free GPU. Recheck per-thread affinity
with `placement.py` on the reference Linux machine. Its two sockets each
have 32 physical cores, with logical siblings 64 apart. Change CPU lists
for another host. Supply the test environment containing ForwardDiff
1.5.1, MPICH_jll and Symbolics for extracted blocks. The full gate uses
the normal project and its own test environment.

```bash
export E="$PWD/docs/history/cuda_performance_2026_12_29_evidence"
export H="$PWD/docs/history/gaussian_standard_2026_12_29_evidence"
export F="$PWD/docs/history/gaussian_selection_2026_12_28_evidence"
export D="$(mktemp -d)" OPENBLAS_NUM_THREADS=1
export JULIA_LOAD_PATH="@:$TEST_ENV:@stdlib"
for pair in old:72ecc84b open:29a16a53 start:b85044ca; do
    dir="$D/${pair%:*}"
    mkdir "$dir"
    git archive "${pair#*:}" src ext Project.toml Manifest.toml validation profiling test | tar -x -C "$dir"
    if test -f LocalPreferences.toml; then cp LocalPreferences.toml "$dir/"; fi
done
python3 "$F/prepare.py" "$D/before"
python3 "$H/prepare29.py" "$D/after"
python3 "$E/placement.py"
```

Each `*.run` file records the command arguments, affinity, load, local
clock, GPU clients at launch, wall and exit. The driver used
`taskset -c "$MASK" julia --startup-file=no --project=. --threads=4`
before the recorded arguments. A second project flag selects the source
archive. The Git ID and diff in a receipt describe the surrounding
checkout. For archive runs the archive selection and the loaded source
in the output identify the implementation. The historical archive came
from the original MAD-X translator commit. The opening Gaussian code is
`29a16a53`. The repaired code is the same in `e0b80f53` and the approved
local handoff `b85044ca`. The isolated experiments use temporary archives.

## CPU runs

Set `arm=start` or `arm=final` and set `tree` to `"$D/start"` or the root and change
`JULIA_DEPOT_PATH` before compiling. Run the two arms consecutively.
For the machine test, supply the original `esr-main-10GeV-HSR275-1IP.seq`
and `EIC-HSR-main.zip` paths as `ESR` and `HSR`. The public benchmark
uses the committed PTC oracle. Only copied inputs in its temporary
directory are hidden during the emitted-source test.

```bash
export CUDA_VISIBLE_DEVICES=''
export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:"
julia --project="$tree" -t4 profiling/turn_value_refresh.jl host
julia --project="$tree" -t4 "$E/limit.jl" 130 300 129 40 127 128
julia --project="$tree" -t4 "$E/small.jl"
julia --project="$tree" -t4 "$E/refresh.jl" optics
julia --project="$tree" -t4 "$E/refresh.jl" ring
julia --project="$tree" -t4 "$E/ring_control.jl"
mkdir "$D/design-$arm"
julia --project="$tree" -t4 "$E/design.jl" "$D/design-$arm"
julia --project="$tree" -t4 "$E/esr.jl" esr="$ESR" hsr="$HSR" output="$D/machine-$arm"
julia --project="$tree" -t4 "$E/isolate.jl" "$D/machine-$arm/esr_000_translated.jl"
julia --project="$tree" -t4 --heap-size-hint=6G "$E/sites.jl" "$D/machine-$arm/esr_000_translated.jl"
```

The two isolated profiles actually shared one emitted file from the
opening run. The 100% allocation trace can require over 10 GiB of process
memory. The heap hint is advisory. Counts differ between profiler payloads
and allocator totals. The history probe needs only the old project and ESR.

```bash
julia --project="$D/old" -t4 "$E/history.jl" "$ESR"
julia --project="$D/start" -t4 "$E/design.jl" "$D/design-start" scratch
diff -r "$D/design-start" "$D/design-final"
taskset -c 14-17 julia --project=. -t4 "$E/interleave.jl" 14,15,16,17
taskset -c 14-17 julia --project=. -t4 "$E/interleave.jl"
julia --project=. -t4 "$E/alias_cost.jl"
for src in gather short world; do julia --project=. -t4 "$E/$src.jl"; done
julia --project=. -t4 "$E/rounding.jl"
julia --project=. -t4 "$E/rounding.jl" inject  # expected failure
python3 "$E/host_summary.py"
python3 "$E/compare_pairs.py" "$E/abba.tsv"
python3 "$E/compare_pairs.py" "$E/process.tsv"
python3 "$E/small_summary.py"
```

`limit0` is the first run. `before-limit` and `after-limit` are the
same-mask repeats in reverse order. `limit2` includes the final short-line
guard. `abba` and `process` isolate the once-per-plan decision inside one
process each, first with individually pinned Julia worker threads and then
with the mask alone. `small0` and `small2` measure independent short
storage on separate launches. `alias-cost` measures both branches in one
process. The script holds the storage independent. `optics1` is the rejected
intermediate tuple reader. For a reproduction of this trial, apply the
recorded patch only to a disposable copy. `ring0` is the invalid private
ramp setup, `ring00` the corrected initial test and `ring1` its repeat.
The helper scripts compare pre-existing records in this directory.

## Driver and targeted checks

```bash
for mask in 0-127 36,37,39,41 14-17,24-27,36-39,78-81; do
    taskset -c "$mask" julia --project=. -t4 "$E/workers.jl"
    taskset -c "$mask" julia --project=. -t4 "$E/workers.jl" parallel=3
done
taskset -c 36,37,39,41 julia --project=. -t4 "$E/banner.jl"
julia --project=. -t4 "$E/extract.jl"
julia --project=. -t4 "$E/mover.jl"
julia --project=. -t4 docs/history/gaussian_2026_12_28_evidence/layout.jl
mapfile -t names < "$E/hostfix.titles"
julia --project=. -t4 test/run_extracted_testsets.jl "${names[@]}"
OCTOPUS_EXTRACT_PRELUDE="$E/diagnostic.jl" julia --project=. -t4 test/run_extracted_testsets.jl "$(grep '^The parallel gate' "$E/hostfix.titles")"  # expected failure
```

Five callable-dependent blocks of `cpu.titles` failed in the initial
extraction because their methods had been omitted. The corrected selection in `hostfix.titles` repeats a block
deliberately. The CPU list predates the extended gather test and its
rename. The separate CPU checkpoint selects only two files plus core.
The later full gate covers every file.

## Gaussian controls

Run `python3 "$F/prepare.py" "$D/before"` and
`python3 "$H/prepare29.py" "$D/after"` from the setup above.
Use the first with `tree="$D/open"` and the second with both
`tree="$D/start"` and the revised tree. The three tags in the data
are `first-open`, `first-start` and `first-final`. Set `G` to the
chosen driver directory. Use a fresh process for every call.

```bash
Q=src/elements/gaussian_quadrature.jl
(
  cd "$tree"
  julia --project=. -t4 "$G/probe.jl" cpu 16384 9 3 both "$Q"
  julia --project=. -t4 "$G/long.jl" cpu 4096 7 128 64 "$Q"
  julia --project=. -t4 "$G/consumers.jl" cpu "$Q"
)
for script in "$D/after/"{big,residual,endpoint}.jl "$H/"{edgecheck,chain}.jl "$F/closures.jl"; do
    julia --project=. -t4 "$script"
done
python3 "$E/gaussian_summary.py" cpu
```

## Trial controls

Use `git apply --unidiff-zero "$E/tuple.patch"` in a disposable
copy of the revised source for the first optics attempt. This trial
should fail the mixed-phase allocation pin. The first two timing
probes of the worker count (`maskbad` and `maskred` in local
scratch) failed to bind test globals in the right world. The corrected
driver reads the actual parent decision, with the helper originally
in `runtests.jl` and now in `common.jl`. The old test tree for that
probe requires the old driver and common files together.

`world0` used the original single-type method in the U1 lead. For
`world00`, use `world.jl` with the method-world guard disabled by
setting `current = ctx isa TrackingContext` in the disposable copy.
`world1` uses the guard. `short0` and `short1` predate the short
storage fix. `short2` includes it. The broader gather fixture
first ran against the long fix alone (`smallred`). `moverred` was
the intermediate classifier treating the helper body as ownership.
`receiverred` restores this rule through the extraction prelude
`mover-inject.jl`. `roundred` used `rounding.jl inject`. `sumred` used
the original allocating sums and the early repeatability test
(`sumtest.jl`, `series.jl`). The generic-vs-specialized test in
`rounding.jl` and the suite supersedes that initial version.
Negative results never count as passes. Data files ending in `.tsv`
are captured stdout and can include comments, named tuples or
test summaries. Only lines written with tabs are tables. The
`.err` extracts retain relevant warnings and exceptions. Large
repeated-source warning streams are represented by a count and an
example. Trailing whitespace and blank file boundaries are stripped.
