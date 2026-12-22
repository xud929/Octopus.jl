set -eu
bash "$E/preserve.sh" capture
python3 -B "$E/summary.py" "$D/capture-reports" > "$D/capture-reports/summary.txt"
python3 -B "$E/kicks.py" "$BASE/turn_values_stage0_2026_12_20" "$BASE/turn_values_stage7_2026_12_22" "$D/capture" > "$D/capture-reports/kicks.tsv"
