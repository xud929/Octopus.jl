#!/bin/bash
# 7D (U4-2, U4-3): the comparator's load check shown red on the pre-7D declarations file; rows 2, 3-vs-1, 5, 7, 8-vs-6 and
# 10 rerun with the anchored r36 and the per-record r30 (the first outputs kept beside them as *_before_anchor.json);
# the wrong-name probe (a copy of the row-2 arm with one record's machine name changed) refused. Python only.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
E7=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence
DECL=$E7/comparisons/declarations.json
OLD_DECL=$S7/d/declarations_history/declarations_055db87d.json
FLOORS=/tmp/claude-320114/api_migration/stage7_plan_probe/baseline_cuda
CMP="python3 validation/api_migration_compare.py"
D=$S7/d
now() { date -u +%FT%TZ; }
# red: the pre-7D file's unanchored r36 normalizer is refused at load
$CMP $S7/arms/old_cpu4_explicit $S7/arms/new_cpu4_explicit --declare $OLD_DECL > $D/compare_2_old_declarations_red.json 2> $D/compare_2_old_declarations_red.log; ec=$?
echo "[compare_2_old_declarations_red] exit=$ec $(now) api_migration_compare.py arms/old_cpu4_explicit arms/new_cpu4_explicit --declare d/declarations_history/declarations_055db87d.json (the pre-7D file: the load check must refuse the unanchored r36) -> d/compare_2_old_declarations_red.log" >> $RUNS
# the reruns: first outputs kept as *_before_anchor.json (evidence dir and scratch), then the same commands as the ledger's
rerun() {  # label old new [extra args...]
  local label=$1 old=$2 new=$3; shift 3
  [ -f $E7/comparisons/compare_$label.json ] && cp -n $E7/comparisons/compare_$label.json $E7/comparisons/compare_${label}_before_anchor.json
  [ -f $S7/comparisons/compare_$label.json ] && cp -n $S7/comparisons/compare_$label.json $S7/comparisons/compare_${label}_before_anchor.json
  $CMP $S7/arms/$old $S7/arms/$new --declare $DECL "$@" > $S7/comparisons/compare_$label.json 2> $D/compare_${label}_rerun.err; local ec=$?
  cp $S7/comparisons/compare_$label.json $E7/comparisons/compare_$label.json
  echo "[compare_$label] exit=$ec $(now) api_migration_compare.py arms/$old arms/$new --declare declarations.json $* (7D rerun: r36 anchored, r30 per record; the first output kept as compare_${label}_before_anchor.json) -> comparisons/compare_$label.json" >> $RUNS
  echo "compare_$label exit=$ec"
}
rerun 2 old_cpu4_explicit new_cpu4_explicit
rerun 3_vs_1 old_cpu4_explicit new_cpu4_attached
rerun 5 old_cuda_explicit new_cuda_explicit --device-floors $FLOORS --tolerance-factor 2
rerun 7 old_mpi2_explicit new_mpi2_explicit
rerun 8_vs_6 old_mpi2_explicit new_mpi2_attached
rerun 10 old_mpi3_explicit new_mpi3_explicit
# the wrong-name probe (U4-3): one record of a copy of the row-2 arm carries machine = "WRONG_NAME"
rm -rf $D/probe_wrong_machine; cp -r $S7/arms/new_cpu4_explicit $D/probe_wrong_machine
sed -i 's/machine = "ring1"/machine = "WRONG_NAME"/' $D/probe_wrong_machine/ws_explicit_Float64_artifact_rank0.toml
grep -c 'machine = "WRONG_NAME"' $D/probe_wrong_machine/ws_explicit_Float64_artifact_rank0.toml
$CMP $S7/arms/old_cpu4_explicit $D/probe_wrong_machine --declare $DECL > $D/compare_2_probe_wrong_machine.json 2> $D/compare_2_probe_wrong_machine.err; ec=$?
echo "[compare_2_probe_wrong_machine] exit=$ec $(now) api_migration_compare.py arms/old_cpu4_explicit d/probe_wrong_machine (row 2's NEW arm copied, ws_explicit_Float64_artifact_rank0.toml's machine = \"WRONG_NAME\") --declare declarations.json (U4-3: a wrong name must fail) -> d/compare_2_probe_wrong_machine.json" >> $RUNS
echo "probe exit=$ec"
python3 $S7/b/summarize_compare.py $S7/comparisons/compare_2.json $S7/comparisons/compare_3_vs_1.json $S7/comparisons/compare_5.json $S7/comparisons/compare_7.json $S7/comparisons/compare_8_vs_6.json $S7/comparisons/compare_10.json $D/compare_2_probe_wrong_machine.json > $D/compare_reruns_summary.txt 2>&1
echo "D1-DONE"
