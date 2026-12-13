#!/bin/sh
# rv4_excerpts_1.sh (reviewer RV4, 2026-12-13): the evidence excerpts of the first round (base, F's working tree at its
# wip commit 297ae792, H's variants on the host), from the bulk outputs under result/faces_offset_horner_2026_12_13/RV4/.
R=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/RV4
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aaebbb49b836f7790/docs/history/faces_offset_horner_2026_12_13_evidence/RV4
X="python3 -I $E/probes/rv4_excerpt.py"
SEL1='quad L (3\.0|10\.0|30\.0) pitch xy (1\.0e-6|3\.0e-5|0\.001) (bmad|madx) '
$X $R/frames_base.out $E/out/frames_base.excerpt.out "$SEL1" 'offsets only' 'girder straight 3.5 m pitch xy 1.0e-6' 'sbend L 3.0 angle 0.3 pitch x (1.0e-6|0.001) '
$X $R/frames_F_preview.out $E/out/frames_Fpreview_297ae792.excerpt.out "$SEL1" 'offsets only' 'girder straight 3.5 m pitch xy 1.0e-6' 'sbend L 3.0 angle 0.3 pitch x (1.0e-6|0.001) '
for pl in order cross; do
  $X $R/frames_Fpreview_plant_$pl.out $E/out/frames_Fpreview_plant_$pl.excerpt.out 'quad L 3\.0 pitch xy 0\.001 tilt (0\.3|-1e-3) bmad ' 'quad L 3\.0 pitch xy 0\.001 (bmad|madx) '
done
for f in extracted_Fpreview_plant_order extracted_Fpreview_plant_cross extracted_Fpreview_plant_order_ptc extracted_Fpreview_control_ptc; do
  $X $R/$f.out $E/out/$f.excerpt.out
done
for f in read_base_zoff_mixed_Float64_n2000_cpu read_base_zoff_mixed_Float32_n2000_cpu read_Fpreview_zoff_mixed_Float64_n2000_cpu read_Fpreview_zoff_mixed_Float32_n2000_cpu; do
  $X $R/$f.out $E/out/$f.excerpt.out
done
for f in w_bitwise_base_control_host w_bitwise_base_control_device w_bitwise_Hvariant_p_host w_bitwise_Hvariant_b_host w_bitwise_Hvariant_a_lead_host; do
  $X $R/$f.out $E/out/$f.out
done
