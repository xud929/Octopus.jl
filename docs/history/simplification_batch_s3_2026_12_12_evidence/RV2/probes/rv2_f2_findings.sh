#!/bin/bash
# rv2_f2_findings.sh (reviewer RV2, 2026-12-12): unit F2's findings (1) to (3), not fixed (its report), reproduced with
# F2's own probe (`F2/probes/f2_read.jl <T> <N> scan:<name> [label substrings]`, the reader with witness=true, CUDA when
# functional) on main with F2 integrated (`f2d2539`), N = 2000, both precisions, each scan cut to the finding's
# instances. Run from the worktree's root.
E=docs/history/simplification_batch_s3_2026_12_12_evidence
R=$E/RV2/probes/run_logged.sh
for T in Float64 Float32; do
  $R $E/RV2/out/rv2_f2_findings_quarter_$T.out --threads=4 $E/F2/probes/f2_read.jl $T 2000 scan:quarter "k1 0.1 nst 2 o2"
  $R $E/RV2/out/rv2_f2_findings_solenoid_$T.out --threads=4 $E/F2/probes/f2_read.jl $T 2000 scan:solenoid "solenoid kn"
  $R $E/RV2/out/rv2_f2_findings_pitch_$T.out --threads=4 $E/F2/probes/f2_read.jl $T 2000 scan:pitch "sextupole L 0.25 x_pitch 0.003" "sextupole L 0.25 x_pitch 0.01"
done
