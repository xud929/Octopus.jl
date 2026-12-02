#!/bin/bash
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
D=result/api_migration_2026_12_01/stage4
S=/tmp/claude-320114/api_migration/snap4c4
run() { local label=$1 log=$2; shift 2; local t0=$(date +%s.%N)
  $D/live_check.sh > /dev/null || { echo "[$label] NOT STARTED: live process" | tee -a $D/4c_runs.txt; return 1; }
  echo "[$label] start $(date '+%F %T %Z') head $(git rev-parse --short HEAD)" >> $D/4c_runs.txt
  "$@" > $log 2>&1; local rc=$?
  echo "[$label] exit=$rc wall_s=$(echo "$(date +%s.%N) - $t0" | bc) end $(date '+%F %T %Z') log=$log" | tee -a $D/4c_runs.txt; }
echo "== 4C-4 regenerate: git status --short:" >> $D/4c_runs.txt; git status --short >> $D/4c_runs.txt
run regenerate_4c4 $D/regenerate_4c4.log julia --project=. --threads=4 $S/regenerate.jl
run compare_ws $D/snapshot_compare_weak_strong.txt julia --startup-file=no $S/compare.jl $S/old_weak_strong_machine_description.toml $S/new_weak_strong_body.toml
run compare_md $D/snapshot_compare_machine_description.txt julia --startup-file=no $S/compare.jl $S/old_machine_description.toml $S/new/machine_description.toml
run compare_bundle $D/snapshot_compare_bundle.txt julia --startup-file=no $S/compare.jl $S/old_bundle/examples/machine_description_bundle.toml $S/new/machine_description_bundle.toml
echo "REGEN DONE" >> $D/4c_runs.txt
