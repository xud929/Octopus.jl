#!/bin/bash
set -eu
old=result/evidence_store/turn_values_stage4_2026_12_21
prior=result/evidence_store/turn_values_stage0_2026_12_20
new="$D/$1"
out="$D/$1-reports"
mkdir "$out"
python3 -B docs/history/turn_values_stage4_2026_12_21_evidence/parallel.py "$new" > "$out/launches.txt" 2>&1
python3 -B validation/turn_value_preservation.py check "$new" > "$out/check.txt" 2>&1
cp "$new/summary/"{SHA256SUMS,api.tsv} "$out"
cmp "$old/summary/exact.tsv" "$new/summary/exact.tsv"
cmp "$old/summary/changes.tsv" "$new/summary/changes.tsv"
(cd "$new" && sha256sum --check --quiet summary/SHA256SUMS)
python3 -B docs/history/turn_values_stage3_2026_12_21_evidence/receipt_check.py "$new" > "$out/receipt_check.txt"
for n in 4 0; do
  before="$old"
  if [ "$n" = 0 ]; then before="$prior"; fi
  rc=0
  python3 -B validation/turn_value_distances.py "$before" "$new" "$out/stage$n" > "$out/stage$n-comparison.txt" 2>&1 || rc=$?
  echo "stage$n comparison exit $rc" | tee -a "$out/stage$n-comparison.txt"
done
