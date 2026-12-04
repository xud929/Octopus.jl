#!/bin/bash
# 7B/7C: copy the small evidence into the committed evidence directory (its README's groups) and the bulk into the
# git-ignored store (each 7B arm's record directory as <arm>.tar.gz, the arms' stdout logs, the timing stdout logs,
# the chain driver logs), then rewrite archive_manifest.json by walking the store (7A's entries are unchanged, the
# files being untouched; 7B's are added) and verify it with the README's command. Idempotent. Run after 7A's
# collect_evidence.sh (which copies 7A's groups); this script adds 7B/7C's.
set -u
REPO=/cfs/ad/dxu/Library/Julia/Octopus; S7=$REPO/result/api_migration_2026_12_01/stage7
E7=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence; ST=$REPO/result/evidence_store/api_migration_stage7_2026_12_03
mkdir -p $E7/runs $E7/comparisons/parity $E7/timing $E7/cuda_tuple $E7/environment $E7/chains $ST/arms $ST/timing $ST/chains
cp $S7/runs.txt $E7/runs/runs.txt
cp $S7/comparisons/*.json $S7/comparisons/*.md $S7/comparisons/*.txt $E7/comparisons/ 2>/dev/null   # *.txt: cuda_row5_refusals.txt (7D, review lead U7-1)
for f in $S7/comparisons/*.tsv; do n=$(basename $f); if [ "$n" = parity_digests.tsv ] && [ -f $E7/comparisons/$n ]; then continue; fi; cp $f $E7/comparisons/; done   # parity_digests.tsv: the committed copy carries the coordinator's `-` markers in two empty cells (7D)
# a comparison output above 1 MB (the parity row-23 outputs carry the attached route's final coordinates in their unexplained entries) goes to the store
mkdir -p $ST/comparisons_large; for f in $(find $E7/comparisons -maxdepth 1 -type f -size +1M); do mv "$f" $ST/comparisons_large/; done
cp $S7/parity/parity_*.log $S7/parity/parity_verdicts.txt $E7/comparisons/parity/ 2>/dev/null
# each arm's input.toml (small) is committed; its observations.toml goes to the store (the parity and collide drivers
# leave arrays in Main, which the wrapper records as plain data: 3 to 61 MB per record), verified by the manifest
for d in $S7/timing/*_{old1,new1,new2,old2}; do
  [ -d "$d" ] || continue; n=$(basename $d); mkdir -p $E7/timing/$n $ST/timing/$n
  cp $d/input.toml $E7/timing/$n/ 2>/dev/null; rm -f $E7/timing/$n/observations.toml
  cp $d/observations.toml $ST/timing/$n/ 2>/dev/null
  [ -f $d/reference_ramp_validation.txt ] && cp $d/reference_ramp_validation.txt $E7/timing/$n/
done
# 7D (review lead U7-1): the stage-0 medians, the reruns' combined judgement and the fixtures' runner ride along
for f in judge_timing.py timing_summary.tsv timing_reruns_combined.tsv stage0_reference_medians.tsv launch_conditions.tsv run_fixture.sh run_all_fixtures.sh compare_row23.sh; do [ -f $S7/timing/$f ] && cp $S7/timing/$f $E7/timing/; done
[ -f $E7/timing/binding.txt ] || cp $S7/timing/binding.txt $E7/timing/   # the committed copy is whitespace-normalized (the coordinator, before 958ae2f); the scratch pads its lines
for f in refusal_probe.jl refusal_probe.log; do [ -f $S7/cuda_tuple/$f ] && cp $S7/cuda_tuple/$f $E7/cuda_tuple/; done
[ -f $S7/cuda_tuple/out/refusal_probe.toml ] && cp $S7/cuda_tuple/out/refusal_probe.toml $E7/cuda_tuple/
for f in $S7/environment/*; do [ -f "$f" ] && cp "$f" $E7/environment/; done
cp $S7/b/b*_chain.sh $S7/b/make_matrix.py $S7/b/make_floors.py $S7/b/collect_evidence_7b.sh $S7/lib.sh $S7/b/NOTES_7b.md $E7/chains/ 2>/dev/null
# the rows 6-10 fix: the R1-4 single-process control under the fixed instrument (green: the second run still refuses), small logs
mkdir -p $E7/instruments
cp $S7/b/r14_fix_green_run1.log $S7/b/r14_fix_green_run2.log $S7/b/r14_fix_green_env_after_run1.sha $S7/b/r14_fix_green_env_after_run2.sha $E7/instruments/ 2>/dev/null
cp $S7/b/P_mpi_env_new.log $S7/b/P_mpi_env_old.log $S7/b/P_verify_mpi_env_new.log $S7/b/P_verify_mpi_env_old.log $S7/b/cuda_device_probe.log $E7/environment/ 2>/dev/null
# the failed MPI attempt's refusal logs are small: the five arm logs beside the store copy
mkdir -p $E7/comparisons/mpi_attempt1_refusals
for f in $S7/b/failed_mpi_attempt1/*.log; do [ -f "$f" ] && grep -m1 -B2 -A3 "already holds records this run would write" "$f" > $E7/comparisons/mpi_attempt1_refusals/$(basename $f .log).txt; done
# bulk: the 7B arms as tarballs (7A's three stay as the directories the manifest already lists), logs
cd $S7/arms || exit 2
for arm in new_cpu4_explicit new_cpu4_attached old_cuda_explicit new_cuda_explicit old_mpi2_explicit new_mpi2_explicit new_mpi2_attached old_mpi3_explicit new_mpi3_explicit new_ramp_cpu old_ramp_cuda new_ramp_cuda new_accel; do
  [ -d $arm ] || continue
  if [ ! -f $ST/arms/$arm.tar.gz ] || [ $arm -nt $ST/arms/$arm.tar.gz ]; then tar -czf $ST/arms/$arm.tar.gz $arm; fi
  [ -f $arm.log ] && cp $arm.log $ST/arms/
done
cp $S7/timing/*.log $ST/timing/ 2>/dev/null
cp $S7/b/*.log $ST/chains/ 2>/dev/null
cp $S7/cuda_tuple/refusal_probe.log $ST/ 2>/dev/null
# row 5's diagnosis: the analysis script and its TSV beside the comparisons; the 18 process directories as tarballs and their logs to the store
cp $S7/comparisons/cuda_between_process.py $E7/comparisons/ 2>/dev/null
mkdir -p $ST/cuda_bp
for d in $S7/cuda_bp/*_p[123]; do [ -d "$d" ] || continue; n=$(basename $d); if [ ! -f $ST/cuda_bp/$n.tar.gz ] || [ $d -nt $ST/cuda_bp/$n.tar.gz ]; then (cd $S7/cuda_bp && tar -czf $ST/cuda_bp/$n.tar.gz $n); fi; done
cp $S7/cuda_bp/*.log $ST/cuda_bp/ 2>/dev/null
cp -r $S7/b/failed_mpi_attempt1 $ST/ 2>/dev/null
# 7D, the correction batch (stage7/d/): the runner scripts, title lists and small receipts into corrections/; the
# wrong-name probe copy, the collide smoke's observations and the pre-7D declarations file into the store
mkdir -p $E7/corrections $ST/corrections
cp $S7/d/d[0-9]_*.sh $S7/d/titles_*.txt $S7/d/title_*.txt $S7/d/NOTES_7d.md $E7/corrections/ 2>/dev/null
for f in u1_red.log u1_green.log u1_red_driver.log u1_green_driver.log q1_tuple_const.log wrapper_parse.log wrapper_red_unfixed.log wrapper_green_track.log wrapper_green_collide.log wrapper_tripwire_red.log wrapper_green_track_old.log wrapper_injected.jl compare_2_old_declarations_red.log compare_2_probe_wrong_machine.json compare_wrapper_smoke_old_vs_new.json compare_reruns_summary.txt compare_reruns_structural_diff.txt sweeps_7d.log sweeps_7d_driver.log metrics7_7d.log docs_index_7d.log diff_check_7d.txt; do [ -f $S7/d/$f ] && cp $S7/d/$f $E7/corrections/; done
for d in wrapper_red_unfixed wrapper_green_track wrapper_green_track_old; do [ -d $S7/d/$d ] && mkdir -p $E7/corrections/$d && cp $S7/d/$d/*.toml $E7/corrections/$d/; done
[ -d $S7/d/wrapper_green_collide ] && mkdir -p $E7/corrections/wrapper_green_collide $ST/corrections/wrapper_green_collide && cp $S7/d/wrapper_green_collide/input.toml $E7/corrections/wrapper_green_collide/ && cp $S7/d/wrapper_green_collide/observations.toml $ST/corrections/wrapper_green_collide/
[ -d $S7/d/probe_wrong_machine ] && { if [ ! -f $ST/corrections/probe_wrong_machine.tar.gz ]; then (cd $S7/d && tar -czf $ST/corrections/probe_wrong_machine.tar.gz probe_wrong_machine); fi; }
cp -r $S7/d/declarations_history $ST/corrections/ 2>/dev/null
# the committed copies of the 7D logs carry no trailing whitespace (metrics7's padded `git diff --stat:` line; the
# coordinator normalized 7A's logs the same way before 958ae2f); the scratch originals stay verbatim
for f in $E7/corrections/*.log $E7/corrections/*.txt; do [ -f "$f" ] && sed -i 's/[[:space:]]*$//' "$f"; done
# a committed file this copy changed by whitespace alone (timing/binding.txt, comparisons/parity_digests.tsv: the
# scratch generators pad their lines; the coordinator normalized the committed copies before 958ae2f) is restored to
# HEAD's text, so a regeneration cannot reintroduce the whitespace (found by 7D's git diff --check)
cd $REPO && git diff --name-only -- $E7 | while read f; do git diff --ignore-all-space --quiet -- "$f" && git show "HEAD:$f" > "$f"; done
python3 - <<'PY'
import hashlib, json, os
ST="/cfs/ad/dxu/Library/Julia/Octopus/result/evidence_store/api_migration_stage7_2026_12_03"
E7="/cfs/ad/dxu/Library/Julia/Octopus/docs/history/api_migration_stage7_2026_12_03_evidence"
old=json.load(open(E7+"/archive_manifest.json"))
m={}
for root,_,fs in os.walk(ST):
    for f in fs:
        p=os.path.join(root,f); m[os.path.relpath(p,ST)]=hashlib.sha256(open(p,"rb").read()).hexdigest()
changed=[k for k in old if k in m and m[k]!=old[k]]; gone=[k for k in old if k not in m]
json.dump(dict(sorted(m.items())),open(E7+"/archive_manifest.json","w"),indent=1)
print("manifest entries", len(m), "(was", len(old), ") added", len(m)-len(old)+len(gone), "changed", len(changed), "gone", len(gone))
if changed or gone: print("rewritten since the previous manifest (reruns overwrite their logs; the first attempts are kept under attempt names):", changed, gone)
PY
cd $REPO && python3 -c 'import json,hashlib,os; D="docs/history/api_migration_stage7_2026_12_03_evidence"; S="result/evidence_store/api_migration_stage7_2026_12_03"; m=json.load(open(D+"/archive_manifest.json")); r=[hashlib.sha256(open(os.path.join(S,n),"rb").read()).hexdigest()==e for n,e in m.items()]; print("manifest verify ok",sum(r),"bad",len(r)-sum(r))'
du -sh $E7 $ST
