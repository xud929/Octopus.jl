#!/bin/sh
# p_suite_excerpt.sh <name>... (unit P, 2026-12-13): the committed excerpt of a suite run's log (run_suite.sh) under the
# session's bulk directory: its # lines, the parallel gate's lines, every testset summary row, the declarations' and
# bounds' tripwire lines, skips and the accounting table; trailing whitespace stripped.
SRC=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/P
DST=$(dirname "$0")/../out
for n in "$@"; do
  { echo "# excerpt of result/simplification_batch_s4_2026_12_13/P/$n.out (p_suite_excerpt.sh)"
    grep -E '^#|PARALLEL GATE|^\S.*\| +[0-9]+ +[0-9]+|declared (in|bound in|causes in)|NOT JUDGED|NOT CHECKED|rounding reader, Float|file +verdict|^  (core|rounding_float(64|32))\.jl +|units expected|every worker|Test Summary' "$SRC/$n.out"
  } | sed 's/[ \t]*$//' > "$DST/$n.excerpt.out"
done
