#!/bin/sh
# U1c: every symbol the rounding simplification batch removes (docs/design/rounding_simplification.md, section 4.3, and
# the brief's list), and the old metric prefix `:rounding_class_`, grepped in the base's and this tree's copies of the
# files U1c owns. usage: removed_symbols_grep.sh <base triage> <base fingerprint> (the base copies, from `82f9806`)
wt=$(cd "$(dirname "$0")/../../../../.." && pwd)
pat='CrossBackendRounding|_cross_backend_rounding|_rounding_class\b|rounding_class_|_rounding_written_over|_rounding_through|_check_rounding_|_tracked_rounding_class|_cross_backend_judgement|_cross_backend_violations|_cross_backend_bound|_cross_backend_summary|_cross_backend_measured_particles|_cross_backend_measured_turns|_cross_backend_may_be_unmeasured|_cross_backend_regime_instances|_MEASURED_LINES|_measured_lines|_LINE_RECORDER|_LINE_FRAME|_in_line_frame|line_bound|_dk_design_departure|_DK_ORDER4_BOUND|_DK_ORDER2_BOUND|_FACE_BOUND|_TRANSLATION_FAR_BOUND|_NEAR_ROUND_STRONG_BEAM_BOUND|_ELLIPTIC_STRONG_BEAM_BOUND|_ROUNDING_EDGE_'
for f in "$1" "$2" "$wt/validation/rounding_triage.jl" "$wt/validation/lattice_magnet_fingerprint.jl" "$wt/validation/README.md"; do
  n=$(grep -cE "$pat" "$f")
  echo "== $f: $n lines"
  grep -nE -o "$pat" "$f" | sort -t: -k2 | awk -F: '{print "   " $2}' | sort | uniq -c
done
