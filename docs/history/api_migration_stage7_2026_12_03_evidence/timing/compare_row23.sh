#!/bin/bash
# Matrix row 23 (plan D7-6): the existing-driver numerics from 7C's arms, through the TOML comparator with
# --instrument existing_driver (ruling 19's `reference` declaration for flat-keyword beams; the `params` string
# compared as physics): old1 vs new1 per fixture with the timing and allocation keys ignored (times, seconds,
# series, allocated, allocs, cpus, gcs: 7C's judgement, never a preservation pass), plus the two same-tree controls
# (ignored also: median, sorted, med_i, the drivers' timing statistics; source, the tree; OCTOPUS_RESULT_DIR, the ramp arm's own out dir)
# old1 vs old2 and new1 vs new2 (no declarations apply within one tree: run with --report-unmet-declarations and
# read `unexplained`, expected 0). Usage: bash compare_row23.sh [fixture ...]; python only, no Julia.
REPO=/cfs/ad/dxu/Library/Julia/Octopus; S7=$REPO/result/api_migration_2026_12_01/stage7; T=$S7/timing; CMP=$S7/comparisons; RUNS=$S7/runs.txt
DECL=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json
IGN=times,seconds,series,allocated,allocs,cpus,gcs,median,sorted,med_i,source,OCTOPUS_RESULT_DIR
FIX=${@:-track_bare track_artifact collide_pic collide_gaussian_pic collide_spectral collide_gaussian parity_ws parity_ss reference_ramp}
cd $REPO
for f in $FIX; do
  for a in old1 new1 new2 old2; do [ -f $T/${f}_$a/observations.toml ] || { echo "$f: arm $a absent, skipped"; continue 2; }; done
  python3 validation/api_migration_compare_toml.py $T/${f}_old1 $T/${f}_new1 --declare $DECL --instrument existing_driver --ignore $IGN > $CMP/compare_23_${f}.json; ec=$?
  echo "[compare_23_$f] exit=$ec $(date -u +%FT%TZ) api_migration_compare_toml.py timing/${f}_old1 timing/${f}_new1 --declare --instrument existing_driver --ignore $IGN -> comparisons/compare_23_$f.json" >> $RUNS
  python3 validation/api_migration_compare_toml.py $T/${f}_old1 $T/${f}_old2 --declare $DECL --instrument existing_driver --ignore $IGN --report-unmet-declarations > $CMP/compare_23_${f}_old1_vs_old2.json; ec2=$?
  python3 validation/api_migration_compare_toml.py $T/${f}_new1 $T/${f}_new2 --declare $DECL --instrument existing_driver --ignore $IGN --report-unmet-declarations > $CMP/compare_23_${f}_new1_vs_new2.json; ec3=$?
  echo "[compare_23_${f}_controls] exit=$ec2/$ec3 $(date -u +%FT%TZ) same-tree controls old1 vs old2, new1 vs new2 (--report-unmet-declarations; read unexplained) -> comparisons/compare_23_${f}_{old1_vs_old2,new1_vs_new2}.json" >> $RUNS
  python3 -c "
import json,sys
for n in ['$CMP/compare_23_${f}.json','$CMP/compare_23_${f}_old1_vs_old2.json','$CMP/compare_23_${f}_new1_vs_new2.json']:
    d=json.load(open(n)); print(n.split('/')[-1], 'status', d['status'], 'attributed', len(d['attributed']), 'unexplained', len(d['unexplained']), 'unmet', d['declarations_unmet'], 'no_applicable', d['declarations_without_applicable_records'])
    for u in d['unexplained'][:6]: print('   unexplained:', str(u)[:200])
"
done
