#!/bin/sh
# rv4_excerpts_4.sh (reviewer RV4, 2026-12-13): the evidence excerpts of the fourth round, both rounding suite files with
# CUDA hidden on F's trees (d16ea61d, both files in one run; e506d49a, rounding_float64 alone after F's fix), from the
# bulk outputs under result/faces_offset_horner_2026_12_13/RV4/: the gate's lines, the per-file table, every testset's
# summary row, the error and the units not run.
R=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/RV4
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aaebbb49b836f7790/docs/history/faces_offset_horner_2026_12_13_evidence/RV4
X="python3 -I $E/probes/rv4_excerpt.py"
for f in suite_rounding_nocuda_d16ea61d suite_rounding64_nocuda_e506d49a; do
  [ -f $R/$f.out ] || continue
  $X $R/$f.out $E/out/$f.excerpt.out 'PARALLEL GATE' '^  [a-z_0-9]+\.jl ' '^  file ' 'testset units' 'failed in' \
     'MethodError' 'not run' 'order \(slowest' 'ERROR' 'exactly-once' '\| +[0-9]+ +([0-9]+ +)*[0-9.]+(s| m)' 'worker log'
done
