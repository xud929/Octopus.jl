#!/bin/sh
# rv4_excerpts_3.sh (reviewer RV4, 2026-12-13): the evidence excerpts of the third round (F's a801bff3: the verdict scans,
# the planted defects through its committed testset; the host-cost runs of H's uq), from the bulk outputs under
# result/faces_offset_horner_2026_12_13/RV4/.
R=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/RV4
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aaebbb49b836f7790/docs/history/faces_offset_horner_2026_12_13_evidence/RV4
X="python3 -I $E/probes/rv4_excerpt.py"
for f in read_Fa801_girders_Float64_n2000_cpu read_Fa801_girders_Float32_n2000_cpu read_Fa801_curvedmixed_Float64_n2000_cpu \
         read_Fa801_curvedmixed_Float32_n2000_cpu read_Fa801_mixed_Float64_n2000_cpu read_Fa801_mixed_Float32_n2000_cpu \
         read_Fa801_curvedoffset_Float64_n2000_cpu read_Fa801_curvedoffset_Float32_n2000_cpu; do
  $X $R/$f.out $E/out/$f.excerpt.out '^      RED ' 'COORD .*sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y.* p?x d='
done
for f in extracted_Fa801_plant_order extracted_Fa801_plant_cross extracted_Fa801_control; do
  $X $R/$f.out $E/out/$f.excerpt.out
done
for r in 1 2 3; do for a in tree uq; do
  $X $R/costhost_tree_uq_r${r}_$a.out $E/out/costhost_tree_uq_r${r}_$a.excerpt.out '^CPU' '^HOSTW' '^# '
done; done
