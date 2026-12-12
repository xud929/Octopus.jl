#!/bin/sh
# U1c: an excerpt of the full triage run's output (the whole is about 174 kB, beyond the evidence's 125 kB): its header,
# every row line cut to 130 characters, the ERROR and READER RED lines whole, the SUMMARY to the end cut to 300.
# usage: excerpt_full.sh <full output> > <excerpt>
f=$1
echo "# excerpt of $(basename "$f") by probes/excerpt_full.sh: the header, every row cut to 130 characters, the ERROR"
echo "# and READER RED lines whole, the SUMMARY to the end, its lines cut to 300 (the whole run: result/simplification_batch_s2_2026_12_11/U1c/)"
head -5 "$f"
sed -n '/^SUMMARY/q;p' "$f" | sed -n '6,$p' | grep -E '^ *[0-9]+ ' | cut -c1-130
echo "# ---- the ERROR and READER RED lines, whole; then the process's own error lines (stderr, unbuffered, so earlier in the file)"
grep -E ' ERROR |READER RED' "$f"
grep -nE '^ERROR: |^ *@ Main ' "$f"
echo "# ---- SUMMARY to the end"
sed -n '/^SUMMARY/,$p' "$f" | cut -c1-300
