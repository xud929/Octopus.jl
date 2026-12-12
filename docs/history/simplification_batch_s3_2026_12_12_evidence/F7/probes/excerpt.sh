#!/bin/bash
# excerpt.sh <suite dir> <evidence out dir> <file>... (unit F7): each suite log without its logging blocks (the
# large-step warnings, CUDA_Runtime_jll's version note), trailing whitespace stripped, under 125 kB for the evidence.
S="$1"; D="$2"; shift 2
for f in "$@"; do
  {
    echo "# excerpt of result/simplification_batch_s3_2026_12_12/F7/suites/suite_$f.out: the logging blocks (lines starting with a box-drawing character, the Warning lines) removed; every other line as run"
    grep -v '^[│┌└]\|Warning:\|CUDA_Runtime_jll provides\|This is an unsupported combination' "$S/suite_$f.out" | sed 's/[[:space:]]*$//'
  } > "$D/suite_${f}_excerpt.out"
done
