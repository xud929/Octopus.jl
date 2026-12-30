# Reproducing the CUDA measurements

Run from the project root on Julia 1.12.4 and CUDA.jl 6.3.1. Supply a
test environment with the project's test extras through `TEST_ENV`.
Select one free GPU and four idle physical CPUs for each process. Run
one job at a time. `placement.py` in the [CPU evidence](../cuda_performance_2026_12_29_evidence/README.md)
shows how the two sockets and SMT siblings were checked. The Linux
watchdog uses the same topology. Set `MASK` and `CUDA_VISIBLE_DEVICES`
appropriately. The ordinary measurements used GPU 0 and one BLAS thread.
The full gate used the standard environment and explicitly set eight
workers. Its commit message identifies the tree and outcome.

## Sources and log conventions

Create the scratch archives and prepared before/after drivers as in
the CPU guide. Keep its `F`, `H` and `D`. Use the following additional
exports. The second `--project` selects an archive when given. For a
measurement comparing implementations use a separate first depot for
each implementation.

```bash
export E="$PWD/docs/history/cuda_device_2026_12_29_evidence"
export P="$PWD/docs/history/turn_values_stage4_2026_12_21_evidence"
export G="$PWD/docs/history/gaussian_2026_12_28_evidence"
export JULIA_LOAD_PATH="@:$TEST_ENV:@stdlib" OPENBLAS_NUM_THREADS=1
export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:"
export OCTOPUS_REQUIRE_GPU_CONTRACT=1 CUDA_VISIBLE_DEVICES=0
for pair in original:cba286ad setup-trial:cba286ad split:b85044ca boundary:b85044ca; do
    dir="$D/${pair%:*}"
    mkdir "$dir"
    git archive "${pair#*:}" src ext Project.toml Manifest.toml | tar -x -C "$dir"
    if test -f LocalPreferences.toml; then cp LocalPreferences.toml "$dir/"; fi
done
python3 "$E/patch_setup.py" "$D/setup-trial"
python3 "$E/split.py" "$D/split"
python3 "$E/call_boundary.py" "$D/boundary"
run_probe() {
    taskset -c "$MASK" julia --startup-file=no --project=. --threads=4 "$@"
}
```

Read each tag's `.run` for the arguments, project, CPU mask, surrounding
checkout and diff checksum, host load, elapsed time and process exit.
The source for an archive run is the archive named by `--project` or
the loaded source in the log. A path ending in `start` uses `b85044ca`.
The `open` export is `29a16a53`. All changes in `setup-trial`, `split`
and `boundary` are experimental. The root paths `/home/cfsd/dxu` and
`/cfs/ad/dxu` address the same checkout here. The execution environment
used private first depots with shared installed packages underneath.
Logs retain their original paths for provenance. For local reanalysis,
run the Python readers in the project root. They read the data alongside
the scripts. To compare new measurements, copy the reader scripts to
the new output directory, redirect stdout to the indicated tag plus
`.tsv`, save stderr separately and end the corresponding `.run` with
the actual `exit N`. The shell status of a batch alone is insufficient.

## Host waits

```bash
run_probe "$F/U1/replaybase.jl"
for mode in detail plain; do
    run_probe "$F/U1/host_sequence.jl" "$mode" 4 tree p pc b a c weid
done
run_probe "$E/delays.jl"
python3 "$E/delay_summary.py" replay detail plain delays
python3 "$E/matched_delay.py"
```

The first three tags are `replay`, `detail`, `plain` on the original
host preparation. The extension `delays` uses the updated source.
`detail` includes kick events. `plain` omits them. The reader keeps the
seven measured calls in each round and separates the five-slice fixture.

## Placement and segment setup

```bash
for tree in "$D/original" "$PWD"; do
    for family in placed grid nested; do
        run_probe --project="$tree" "$E/segments.jl" "$family"
    done
done
run_probe "$E/segments.jl" host nested placed
run_probe --check-bounds=yes "$P/precision.jl"
run_probe "$E/faces.jl"
run_probe "$E/paired_setup.jl"
for tree in "$D/start" "$PWD"; do
    run_probe --project="$tree" "$E/owner.jl" cuda
done
python3 "$E/segment_summary.py" placed grid nested placed-fixed grid-fixed nested-fixed
python3 "$E/window_costs.py" placed grid nested placed-fixed grid-fixed nested-fixed
python3 "$E/compare_cuda.py" placed grid nested
python3 "$E/setup_pairs.py" paired-setup
```

The updated measurements add `-fixed` to the family tag. In each family
arm 1 is static and 2 is live. The raw conversion microbenchmark in
`segments.jl` deliberately still measures the original CUDA call and
the already prepared path on both trees. Use the preparation and
complete-window clocks to judge the intervention. The `paired-setup`
control reads both bodies from Git and the working source, installs
them in memory and counts one selection per call. `ownerBefore` and
`ownerAfter` check the full execution route.

For the conversion controls hide CUDA devices. The suite uses the same
driver conversion with inputs that require no device memory. Rebuild
the same prototypes in fresh Julia processes.

```bash
export CUDA_VISIBLE_DEVICES=''
run_probe --project="$D/original" "$E/convert_check.jl" "$E/segtest.jl"
run_probe --project="$D/setup-trial" "$E/convert_check.jl" "$E/segtest.jl"
for probe in methods homogeneous wrapped; do
    run_probe --project="$D/setup-trial" "$E/$probe.jl"
done
run_probe --project="$D/setup-trial" -e 'using Octopus,Test; include(only(ARGS))' "$E/segment-rule.jl"
run_probe "$E/wrapped.jl"
run_probe "$E/convert.jl"
run_probe "$E/convert_check.jl" "$E/segtest.jl"
OCTOPUS_EXTRACT_PRELUDE="$E/drop_direct.jl" run_probe test/run_extracted_testsets.jl \
    "Prepared device arguments respect whole tuple adaptation"
run_probe test/run_extracted_testsets.jl \
    "Prepared device arguments respect whole tuple adaptation"
export CUDA_VISIBLE_DEVICES=0
```

The original conversion fails the allocation bound. The first version
of `segtest.jl` had only 40, 130 and 300 entries. The fourth 31-entry
control caught an extra box on a subsequent draft. `input_cost.jl`
compares an erased boundary with the inline version. Both `wrapped` and
`segment-rule` fail against the first trial. The prelude removes one
fallback in memory and must fail. `probe_setup.jl` is the incomplete
specialization-heavy precursor to `convert.jl`. `held-tail.jl` keeps the
incorrect two-row expectation for comparison with `owner.jl`.

## PIC and the element survey

```bash
run_probe --project="$D/original" "$E/pic.jl"
run_probe "$E/pic_gaps.jl"
python3 "$E/pic_summary.py" gaps
for arm in A B; do
    tree="$D/start"
    if test "$arm" = B; then tree="$PWD"; fi
    OCTOPUS_SURVEY_ONLY='patch,linear6d,linear6d variant 1' \
    OCTOPUS_SURVEY_OUT="$D/survey$arm-data.tsv" run_probe --project="$tree" \
        -e 'using Octopus; include("profiling/gpu_element_survey.jl")'
    run_probe --project="$tree" "$E/survey.jl" "$D/fused$arm-ptx"
done
python3 "$E/survey_summary.py"
```

The survey tags are `surveyA`, `surveyB`, `fusedA-retry` and `fusedB`.
The first `fusedA` used `survey-initial.jl`, which incorrectly assumed
that all operations could fuse. The repeat inspects the task's own
launch records. Only newly compiled modules appear in the PTX readout.
The main survey files retain the resource summary. Native cubins, PTX
and SASS can be regenerated by the survey. `pic` includes both beam
states as digests and numerical distances plus luminosity vectors.
`gaps` uses only device-side CUPTI activities and a separate sampled
allocation profile. The GC-disabled span is five turns in a fresh task,
with restoration in a `finally` block.

## Gaussian controls and compiler diagnostics

The [previous reproduction guide](../gaussian_standard_2026_12_29_evidence/README.md)
supplies the frozen input constructors and readers. `before` and
`after` are prepared from those sources. Run the three comparisons on
the original, repaired and final source, one archive at a time.

```bash
Q=src/elements/gaussian_quadrature.jl
for tree in "$D/open" "$D/start" "$PWD"; do
    src="$D/after"
    if test "$tree" = "$D/open"; then src="$D/before"; fi
    export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:"
    (
        cd "$tree"
        run_probe -e 'using Octopus; include(popfirst!(ARGS))' "$src/probe.jl" cuda 131072 9 3 both "$Q"
        run_probe -e 'using Octopus; include(popfirst!(ARGS))' "$src/long.jl" cuda 4096 7 128 64 "$Q"
        run_probe -e 'using Octopus; include(popfirst!(ARGS))' "$src/consumers.jl" cuda "$Q"
    )
done
for tree in "$D/split" "$D/boundary"; do
    (cd "$tree"; run_probe -e 'using Octopus; include(popfirst!(ARGS))' "$D/after/probe.jl" cuda 131072 9 3 64 "$Q" ring)
done
run_probe "$E/cold_calls.jl" "$D/after/probe.jl" cuda 131072 9 3 64 "$Q" ring
python3 "$E/gaussian_summary.py" cuda
python3 "$E/weakcheck.py" first-open-weak-cuda first-start-weak-cuda first-boundary-W-cuda
python3 "$E/calls.py" cold-calls-retry
for mode in standard candidate; do run_probe "$D/after/windows.jl" "$mode"; done
for test in witness float32-check store32 fields; do run_probe "$D/after/$test.jl"; done
run_probe "$H/impulses.jl"
run_probe "$H/census.jl" both
run_probe -L "$G/U1/load.jl" validation/near_round_gaussian_transition.jl
```

The three main series use `first-{open,start,final}-{weak,long,live}-cuda`.
The experiments use `first-{split,boundary}-W-cuda`. The first split is
expected to fail at device compilation. The cold-call probes change only
in-memory method definitions in a fresh process and finish by restoring
the original method. Never load them into a production Julia session.
For the CPU versions, BigFloat residuals and AD controls see the CPU
evidence. Keep the 400-particle and 2,000-particle verdicts separate.

## Targeted checks and watchdog

The scripts in `validation/` each run in their own process. Run only
one test selection or gate at a time. The standalone tracking run
creates its own depot, preloads the project and measures a fresh
process with four Julia threads. `PHYSICAL` is a comma-separated list
of four free physical CPU IDs. On this machine logical siblings are
64 higher. `watch.py` records the Linux SMT pairs, Julia processes and
GPU clients. Its gate mode changes only the tracking child of the
explicitly launched command, leaving all unrelated processes alone.

```bash
mapfile -t titles < "$E/device.titles"
run_probe test/run_extracted_testsets.jl "${titles[@]}"
run_probe "$F/targets.jl"
for script in tracking_context_policy_consistency strong_strong_gaussian_backend_consistency \
              strong_strong_pic_cache_backend_consistency symplecticity_validation; do
    run_probe -L "$G/U1/load.jl" "validation/$script.jl"
done
(unset JULIA_LOAD_PATH; bash "$E/watchdog.sh" "$D/single" "$PHYSICAL")
```

The profile and validation scripts write ordinary ignored artifacts
under `result/`. For the full gate keep the tracking mask and its
siblings disjoint from the mask of the parent and other workers.
Read the child elapsed time from the CUDA arm of the gate log.
The 30 s utilization samples and 3 s process polling are approximate.

### Supplemental controls

```bash
run_probe profiling/turn_value_refresh.jl device
run_probe "$E/pic_calls.jl"
run_probe "$E/pic_arity.jl"
python3 "$E/arity.py" pic-arity
run_probe "$E/spread32.jl" "$D/after/float32-check.jl"
python3 "$E/physics.py" windowsstandard windowscandidate witness impulses float32-check store32 fields transition
python3 "$E/pic_calls.py" pic-calls
run_probe "$E/survey_receipt.jl"
for tree in "$PWD" "$D/start"; do
    OCTOPUS_SURVEY_BACKEND=cpu OCTOPUS_SURVEY_ONLY=linear6d OCTOPUS_SURVEY_N=256 \
    OCTOPUS_SURVEY_K=1 OCTOPUS_SURVEY_TURNS=1 OCTOPUS_SURVEY_WARMUP=1 \
    OCTOPUS_SURVEY_REPEATS=1 OCTOPUS_SURVEY_SASS=0 OCTOPUS_SURVEY_OUT="$D/receipt.tsv" \
        run_probe --project="$tree" -e 'using Octopus; include("profiling/gpu_element_survey.jl")'
    head -1 "$D/receipt.tsv"
done
```

`survey_receipt.jl` creates an isolated Git fixture inside a temporary
directory. The old version of the survey fails three checks. To test
it on a different checkout change the working directory to that root
and run the same harness by absolute path. For the recorded CPU runs
`provenance-local` and `provenance-export`, the GPU was hidden. Keep
an eye on the actual header, including the loaded path. The two GPU
timing runs predate the header fix. The original `src=clean` and commit
fields have the limitations described in section 6 of the report.

`raw-files.txt` lists SHA-256 and byte counts before stripping trailing
space and outer empty lines for Git. The agent's temporary paths in
these records are not prerequisites. `placement.txt` retains job starts,
sampled GPU PIDs, CPU masks, load and completion codes from the four
device queues. The individual process exits have priority, including
the first unsuccessful Gaussian split.

Run the same 256-particle CPU survey with `OCTOPUS_SRC=src` from
the repository root and invoke `profiling/gpu_element_survey.jl`
directly without preloading. Set `OCTOPUS_SRC=missing/path` for a
preload check with each project. The tags `relative-red`,
`relative-green`, `path-local`, `path-export` cover these cases.
The final lookup probe adds an unavailable-path control to the original
four assertions. The first four were used for the first red and green
checks.

The initial `cold-calls` used `cold_incomplete.jl`. It is excluded
even though it exited successfully. The usable data are in
`cold-calls-retry`. The placement log groups the separate `pic-arity`
and `cold-calls-retry` processes with the subsequent `final:weak`
invocation. Check their own process records for the intervals. The
first two ran before the final weak-strong comparison. Only the
last used the production argument-count change on disk. Repeat
`pic.jl` and the prepared `float32-check.jl` after this change for
the `pic-final` and `float32-check-final` tags.

```bash
python3 "$E/refresh_read.py"
python3 "$E/compare_pic.py"
python3 "$E/clients.py"
python3 "$E/watch_summary.py" "$E/single-placement.tsv"
```

For the production PIC comparison keep the `pic` and `pic-final`
output files distinct. The physics reader uses the previous study's
unchanged check on the instrumented and ordinary Float32 stores. The
raw warning that a synthetic bend needs more integration steps is
expected during fixture construction. The census reads the actual
per-case rounding verdict separately.

For the combined gate, `watch.py` takes a file name, the same
`PHYSICAL` list and the word `gate`, followed by the actual gate
command. The parent starts under a separate `taskset` mask.
The child is moved only after it appears. Read its CPU mask in the
trace and its elapsed time from the normal suite log. The commit
message gives the tested tree, suite options and log hash. No second
suite runs concurrently with that gate.
