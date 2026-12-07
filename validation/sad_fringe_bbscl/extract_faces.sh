#!/bin/sh
# Extract mbcore_KO's step-3 and step-5 hard-edge fringe lines verbatim from BBSCL's MAP_bend.cu.
# Usage: extract_faces.sh <bbscl source dir> <output dir>. The ranges are those of commit
# 24b5eaffb9e0 (step 3: lines 1040-1049; step 5: lines 1080-1088); the marker lines bounding
# each range are checked so a moved source fails loudly instead of extracting other code.
set -e
src="$1/MAP_bend.cu"; out="$2"
[ "$(sed -n 1039p "$src" | tr -d ' ')" = "//!3.Maxwellianhard-edgefringeatentrance:" ] || { echo "step-3 marker moved"; exit 1; }
[ "$(sed -n 1050p "$src" | tr -d ' ')" = "//!4.Bodyofbend:" ] || { echo "step-4 marker moved"; exit 1; }
[ "$(sed -n 1079p "$src" | tr -d ' ')" = "//!5.Maxwellianhard-edgefringeatexit" ] || { echo "step-5 marker moved"; exit 1; }
sed -n 1040,1049p "$src" > "$out/face_entrance.inc"
sed -n 1080,1088p "$src" > "$out/face_exit.inc"
sha256sum "$out/face_entrance.inc" "$out/face_exit.inc"
