#!/bin/sh
# p_trim.sh <name>... (unit P, 2026-12-13): the committed excerpt of a p_read.jl output under the session's bulk
# directory: its header and footer lines (#), its RED verdict lines and every SUM line (the full output, COORD lines
# included, stays at result/simplification_batch_s4_2026_12_13/P/<name>.out), trailing whitespace stripped.
SRC=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/P
DST=$(dirname "$0")/../out
for n in "$@"; do
  { echo "# excerpt of result/simplification_batch_s4_2026_12_13/P/$n.out: its # lines, RED lines and SUM lines (p_trim.sh)"
    grep -E '^(#|RED |SUM |THREW )' "$SRC/$n.out"; } | sed 's/[ \t]*$//' > "$DST/$n.sum.out"
done
