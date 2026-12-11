#!/bin/sh
# U2: one summary of the suite files' runs (each file's command line, accounting table, exit)
F=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U2/suites
echo "# U2's suite files, one at a time (probes/run_suites.sh): each file's command line, its accounting table, its exit; full logs in result/simplification_batch_s1_2026_12_11/U2/suites/"
for f in core beam_core turn_modulation emittance_interface analysis_twiss elements_tracking cuda_aa27440_commit_moved cuda; do
  echo
  echo "== $f.out"
  head -n1 $F/$f.out
  grep -A3 "file                        verdict" $F/$f.out
  grep -A4 "worker ran under other settings" $F/$f.out | head -n 6
  grep "ONLY" $F/$f.out
  tail -n1 $F/$f.out
done
