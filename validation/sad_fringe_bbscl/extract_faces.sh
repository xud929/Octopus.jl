#!/bin/sh
# Extract mbcore_KO's hard-edge (steps 3, 5) and soft-edge (steps 2, 6, with the soft edge's
# coefficient blocks) fringe lines verbatim from BBSCL's MAP_bend.cu.
# Usage: extract_faces.sh <bbscl source dir> <output dir>. The ranges are those of commit
# 24b5eaffb9e0 (step 3: lines 1040-1049; step 5: lines 1080-1088; the coefficients dxfr, dyfr,
# dzfr, dyfra of both faces: lines 1000-1017; step 2: lines 1034-1038; step 6: lines 1090-1094),
# and bend.cu's soft-edge body length `Lpr` (lines 108-113, the length `bend_map` hands
# mbcore_KO as Ls); the marker lines bounding each range are checked so a moved source fails
# loudly instead of extracting other code.
set -e
src="$1/MAP_bend.cu"; out="$2"
[ "$(sed -n 1039p "$src" | tr -d ' ')" = "//!3.Maxwellianhard-edgefringeatentrance:" ] || { echo "step-3 marker moved"; exit 1; }
[ "$(sed -n 1050p "$src" | tr -d ' ')" = "//!4.Bodyofbend:" ] || { echo "step-4 marker moved"; exit 1; }
[ "$(sed -n 1079p "$src" | tr -d ' ')" = "//!5.Maxwellianhard-edgefringeatexit" ] || { echo "step-5 marker moved"; exit 1; }
[ "$(sed -n 998p "$src" | tr -d ' ')" = "drhob=-rho0*K0/phib;" ] || { echo "coefficient-block start marker moved"; exit 1; }
[ "$(sed -n 1018p "$src" | tr -d ' ' | cut -c1-6)" = "dcosp=" ] || { echo "coefficient-block end marker moved"; exit 1; }
[ "$(sed -n 1033p "$src" | tr -d ' ')" = "//!2.Soft-edgefringeatentranceface" ] || { echo "step-2 marker moved"; exit 1; }
[ "$(sed -n 1089p "$src" | tr -d ' ')" = "//!6.Soft-edgefringeatexitface:" ] || { echo "step-6 marker moved"; exit 1; }
[ "$(sed -n 1095p "$src" | tr -d ' ')" = "//!7:Driftfromtheexitface:" ] || { echo "step-7 marker moved"; exit 1; }
bsrc="$1/bend.cu"
[ "$(sed -n 107p "$bsrc" | tr -d ' ')" = "//BP[fringe]=K[14];" ] || { echo "bend.cu Lpr start marker moved"; exit 1; }
[ "$(sed -n 114p "$bsrc" | tr -d ' ' | cut -c1-6)" = "/*if(B" ] || { echo "bend.cu Lpr end marker moved"; exit 1; }
sed -n 1040,1049p "$src" > "$out/face_entrance.inc"
sed -n 1080,1088p "$src" > "$out/face_exit.inc"
sed -n 1000,1017p "$src" > "$out/soft_coefficients.inc"
sed -n 1034,1038p "$src" > "$out/soft_entrance.inc"
sed -n 1090,1094p "$src" > "$out/soft_exit.inc"
sed -n 108,113p "$bsrc" > "$out/bend_lpr.inc"
sha256sum "$out/face_entrance.inc" "$out/face_exit.inc" "$out/soft_coefficients.inc" \
  "$out/soft_entrance.inc" "$out/soft_exit.inc" "$out/bend_lpr.inc"
