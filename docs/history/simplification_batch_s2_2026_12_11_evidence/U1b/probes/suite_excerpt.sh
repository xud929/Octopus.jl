#!/bin/sh
# suite_excerpt.sh <logdir> <tag> <out>: the only= runs' record from run_suite_files.sh's logs, one block per suite file:
# its command and tree, the parallel driver's progress lines, its summary table (each worker's verdict, wall minutes,
# units, passes, failures), each failed test's expression and evaluation (cut at 400 characters), the GPU's compute
# processes before and after, and the end line with the run's exit and minutes. The full logs stay in <logdir>.
logdir="$1"; tag="$2"; out="$3"
echo "# suite_excerpt.sh $logdir $tag $out (the full logs: $logdir/${tag}_<file>.out)" > "$out"
for log in "$logdir/${tag}"_*.out; do
  case "$log" in *_summary.out) continue ;; esac
  echo "" >> "$out"
  echo "===== $(basename "$log")" >> "$out"
  grep -E '^# |^PARALLEL GATE \[|^=== PARALLEL GATE SUMMARY|^  file +verdict|^  [a-z_0-9]+\.jl +|^      failed in|testset units expected|Expression:|Evaluated:' "$log" | cut -c1-400 >> "$out"
done
