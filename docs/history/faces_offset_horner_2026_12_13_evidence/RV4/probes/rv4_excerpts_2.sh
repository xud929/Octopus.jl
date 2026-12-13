#!/bin/sh
# rv4_excerpts_2.sh (reviewer RV4, 2026-12-13): the evidence excerpts of the second round (F's wip commit 297ae792's
# census scans, the girders on the base, the curved offsets, the girder declarations, the H reproduction), from the bulk
# outputs under result/faces_offset_horner_2026_12_13/RV4/.
R=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/RV4
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aaebbb49b836f7790/docs/history/faces_offset_horner_2026_12_13_evidence/RV4
X="python3 -I $E/probes/rv4_excerpt.py"
for f in read_F297_scans_Float64_n2000_cpu_s1 read_F297_scans_Float64_n2000_cpu_s2 read_F297_scans_Float32_n2000_cpu_s1 read_F297_scans_Float32_n2000_cpu_s2 \
         read_base_girder_Float64_n2000_cpu read_base_girder_Float32_n2000_cpu read_base_girderoff_Float64_n2000_cpu \
         read_base_girderoff_Float32_n2000_cpu read_F297_girderoff_Float64_n2000_cpu read_F297_curvedoffset_Float64_n2000_cpu \
         read_F297_curvedoffset_Float32_n2000_cpu; do
  $X $R/$f.out $E/out/$f.excerpt.out '^      RED '
done
for f in girder_decl_base girder_decl_F297; do
  $X $R/$f.out $E/out/$f.out '^Float'
done
for r in 1 2 3; do for a in tree uq; do
  $X $R/cost_tree_uq_r${r}_$a.out $E/out/cost_tree_uq_r${r}_$a.excerpt.out '^CUDA' '^# '
done; done
for v in q qc p pc; do
  $X $R/w_bitwise_Hvariant_${v}_device.out $E/out/w_bitwise_Hvariant_${v}_device.out
done
