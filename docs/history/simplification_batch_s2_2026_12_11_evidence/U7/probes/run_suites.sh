#!/bin/sh
# U7: the brief's seven suite files one after another on the final tree; full logs to the bulk dir.
B=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/U7/suite
mkdir -p $B
for f in elements_tracking examples_validation madx_ptc madx_translator lattice_machine analysis_twiss core; do
  sh /tmp/claude-octopus-sb2/U7/probes/run_suite.sh $f > $B/suite_$f.out 2>&1
  echo "$f: $(tail -2 $B/suite_$f.out | head -1)"
done
echo ALL SUITES DONE
