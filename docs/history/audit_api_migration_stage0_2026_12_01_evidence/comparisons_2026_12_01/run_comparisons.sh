#!/usr/bin/env bash
# Stage-0 corrections (2026-12-01): the comparator's red/green controls and the
# re-comparison of the archived CPU arms with the corrected
# validation/api_migration_compare.py. Inputs are this evidence directory's
# tarballs only; nothing is re-run. Usage, from the repository root:
#   bash docs/history/audit_api_migration_stage0_2026_12_01_evidence/comparisons_2026_12_01/run_comparisons.sh <scratch-dir>
# Writes <name>.json (the comparator's stdout) and <name>.stderr.txt beside this
# script and appends one line per run to comparator_runs.txt.
set -u
E=docs/history/audit_api_migration_stage0_2026_12_01_evidence
OUT=$E/comparisons_2026_12_01
TOOL=validation/api_migration_compare.py
W=${1:?usage: run_comparisons.sh <scratch-dir>}
mkdir -p "$W/x" "$W/c"
for a in baseline_cpu4 baseline_cpu1 baseline_cpu1pool1 baseline_mpi2_resolved; do
    [ -d "$W/x/$a" ] || tar -xzf "$E/$a.tar.gz" -C "$W/x"
done
: > "$OUT/comparator_runs.txt"
echo "tool sha256 $(sha256sum $TOOL | cut -c1-64)" >> "$OUT/comparator_runs.txt"
run() {  # run <name> <expected exit> <comparator arguments...>
    local name=$1 expected=$2; shift 2
    python3 -I "$TOOL" "$@" > "$OUT/$name.json" 2> "$OUT/$name.stderr.txt"
    local code=$?
    local summary
    summary=$(python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1])); print("status=%s physics=%s configuration=%s records=%s compiled_absent_on_both=%s missing=%s" % (r["status"], r["physics_status"], r["configuration_status"], r["records_compared"], r["compiled_absent_on_both"], r["missing"]))' "$OUT/$name.json")
    echo "$name: exit=$code expected=$expected $summary" | tee -a "$OUT/comparator_runs.txt"
}
B=$W/x/baseline_cpu4
# Controls on whole-arm copies.
rm -rf "$W/c/ident" "$W/c/compiled_missing" "$W/c/workers" "$W/c/mpi2_compiled"
cp -r "$B" "$W/c/ident"
cp -r "$B" "$W/c/compiled_missing"
echo TAMPERED >> "$W/c/compiled_missing/ws_derived_Float64_bare_rank0_compiled.txt"
cp -r "$B" "$W/c/workers"
sed -i '0,/workers = 4/s//workers = 2/' "$W/c/workers/ws_derived_Float64_bare_rank0.toml"
cp -r "$W/x/baseline_mpi2_resolved" "$W/c/mpi2_compiled"
sed -i '0,/LossRecord/s//LossRecorc/' "$W/c/mpi2_compiled/ws_derived_Float64_bare_rank0_compiled.txt"
run control_identity 0 "$B" "$W/c/ident"
run control_compiled_missing_on_one_side 1 "$B" "$W/c/compiled_missing"
run control_compiled_tampered_mpi2 1 "$W/x/baseline_mpi2_resolved" "$W/c/mpi2_compiled"
run control_workers_4_to_2 1 "$B" "$W/c/workers"
run control_workers_4_to_2_allowed 0 --allow-configuration-differences "$B" "$W/c/workers"
# The three archived defect controls (comparator_*_defect.json), rebuilt on a
# one-record root holding baseline_cpu4's ws_derived_Float64_bare_rank0 record.
S=ws_derived_Float64_bare_rank0
rm -rf "$W/c/one" "$W/c/coordinate" "$W/c/turn" "$W/c/missing"
mkdir -p "$W/c/one" "$W/c/missing"
cp "$B/environment_rank0.toml" "$B/$S.toml" "$B/${S}_initial_1.bin" "$B/${S}_final_1.bin" "$W/c/one/"
cp "$B/environment_rank0.toml" "$W/c/missing/"
cp -r "$W/c/one" "$W/c/coordinate"
cp -r "$W/c/one" "$W/c/turn"
python3 -I - "$W/c/coordinate" "$S" <<'PY' | tee -a "$OUT/comparator_runs.txt"
import hashlib, struct, sys
root, stem = sys.argv[1], sys.argv[2]
path = f"{root}/{stem}_final_1.bin"
data = bytearray(open(path, "rb").read())
count = struct.unpack_from("<q", data, 0)[0]
# The first x coordinate whose shift by 0.001 is exact in binary64, so the
# measured difference is 0.001 itself, as in comparator_coordinate_defect.json.
index = next(i for i in range(count) if (struct.unpack_from("<d", data, 8 + 8 * i)[0] + 0.001) - struct.unpack_from("<d", data, 8 + 8 * i)[0] == 0.001)
value = struct.unpack_from("<d", data, 8 + 8 * index)[0]
old = hashlib.sha256(bytes(data)).hexdigest()
struct.pack_into("<d", data, 8 + 8 * index, value + 0.001)
new = hashlib.sha256(bytes(data)).hexdigest()
# Only the record's final_hashes line: the controls' digests repeat the hash.
lines = open(f"{root}/{stem}.toml").read().split("\n")
target = [i for i, line in enumerate(lines) if line.startswith("final_hashes = ") and old in line]
assert len(target) == 1, target
lines[target[0]] = lines[target[0]].replace(old, new)
open(f"{root}/{stem}.toml", "w").write("\n".join(lines))
open(path, "wb").write(data)
print(f"coordinate defect: x[{index}] {value!r} -> {value + 0.001!r}; the record's final hash recomputed {old[:12]} -> {new[:12]}")
PY
python3 -I - "$W/c/turn/$S.toml" <<'PY' | tee -a "$OUT/comparator_runs.txt"
import sys, tomllib
path = sys.argv[1]
lines = open(path).read().split("\n")
index = lines.index("next_turn = 3")
lines[index] = "next_turn = 4"
open(path, "w").write("\n".join(lines))
value = tomllib.loads(open(path).read())
assert value["next_turn"] == 4 and all(c["next_turn"] == 3 for c in value["controls"])
print("turn defect: the record's top-level next_turn 3 -> 4 (controls unchanged)")
PY
run defect_coordinate 1 "$W/c/one" "$W/c/coordinate"
run defect_turn 1 "$W/c/one" "$W/c/turn"
run defect_missing_case 1 "$W/c/one" "$W/c/missing"
run defect_coordinate_report_only 0 --report-only "$W/c/one" "$W/c/coordinate"
# Re-comparison of the archived CPU arms. Worker counts differ by construction
# between them, hence the recorded relaxation; physics is never relaxed.
X=$W/x
run recompare_cpu1pool1_vs_cpu4 0 --allow-configuration-differences "$X/baseline_cpu1pool1" "$X/baseline_cpu4"
run recompare_cpu1_vs_cpu4 0 --allow-configuration-differences "$X/baseline_cpu1" "$X/baseline_cpu4"
run recompare_cpu4_vs_itself 0 "$X/baseline_cpu4" "$X/baseline_cpu4"
run recompare_cpu1_vs_cpu4_default 1 "$X/baseline_cpu1" "$X/baseline_cpu4"
run recompare_cpu1_vs_cpu1pool1 0 --allow-configuration-differences "$X/baseline_cpu1" "$X/baseline_cpu1pool1"
