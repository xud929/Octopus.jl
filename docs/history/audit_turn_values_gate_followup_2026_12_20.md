# Stage 1a gate follow-up

## First gate and corrections

The first full four-thread CUDA run after
[stage 1a](turn_values_stage1a_2026_12_20.md) ran on tree
`de50b3a72b1cb1dadfc94665df4dc1817d257b52` from 21:05:40 to 21:38:48 EST
on December 20. It returned 1. Of 30 workers, 28 succeeded. The accounting
check reported three missing units out of 945 after a worker stopped early.
The log is `result/tv1a/first-full.log`, SHA-256
`d189b049998749f05138b8e5684d403e1158f9db9223cfc42738d1e22054d0e6`.
The tree was never pushed.

* **File-only comparisons.** The existing machine-composition test at
  line 553 compared a stored multipole tuple with its named-strength
  alias. Both files referred to `mdc_saved_diff.k1`, absent in the
  process. The new expression writer asked the live registry for it
  during the re-encoding step of `_normalize_diff_folds!`. The file
  comparison now uses the checked snapshot grammar with registry lookup
  disabled for that operation alone. It keeps a source identity map per
  compared file. Writers and normal reads still check live references.
  A structured expression, invalid operator, unchanged epoch and absence
  of new knob definitions supplement the original assertion.
* **GPU discovery.** All 28 registered scripts returned zero, but
  `test/suite/cuda_validation.jl` found a CUDA-capable script with no gate
  line. The new benchmark now declares `smoke mixed` and a completion
  token printed after both backends and both precisions run. Its
  [validation entry](../../validation/README.md#the-gates-cuda-arm-cuda-requiring-scripts)
  identifies the selected case. The reduced gate run checks execution and
  coordinates. The production timing evidence comes from a separate run.

## Neighbour review

The read-only difference path is the sole caller disabling the writer's
live-reference check. The nested context preserves that choice through
tuple entries. The regular machine snapshot reader, writer, overlays,
bulk data and marker codecs retain their checks. The discovery rule still
selects the benchmark from executable CUDA code. The new gate line adds
a run without changing the marker, the exclusion list or a test threshold.
The final gate result and scope are in the carrying commit.

The extracted file-difference block needed the suite file's own
`using TOML` import in the extraction prelude. With it, all 13 assertions
passed. Eleven related snapshot, alias, overlay and composition blocks
passed, as did the three composition blocks missed by the first gate.
The CUDA-hidden discovery test passed 222 assertions and explicitly
skipped the launch arm. A separate `--check-bounds=yes` run of
`profiling/turn_value_refresh.jl smoke mixed` completed all four cases and
printed the required verdict. These checks precede the full rerun.
