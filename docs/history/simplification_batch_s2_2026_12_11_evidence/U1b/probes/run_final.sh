#!/bin/sh
# run_final.sh <tree> <logdir>: unit U1b's final checks on its rebased tree, five chains side by side (node 0, 4
# threads each, CUDA active, the GPU shared): three chains of only= runs (run_suite_files.sh, one file at a time, each
# with core.jl beside it), the rounding files' testsets after their second run extracted (run_rounding_rest.sh, then
# run_labels.sh), and the two validation scripts with the smoke (run_validation.sh, then run_probe.sh u1b_smoke.jl).
tree="$1"; logdir="$2"
P="$tree/docs/history/simplification_batch_s2_2026_12_11_evidence/U1b/probes"
mkdir -p "$logdir/suite"
sh "$P/run_suite_files.sh" "$tree" "$logdir/suite" fa core elements_tracking cuda &
sh "$P/run_suite_files.sh" "$tree" "$logdir/suite" fb rounding_float64 emittance_interface turn_modulation &
sh "$P/run_suite_files.sh" "$tree" "$logdir/suite" fc rounding_float32 contracts_metadata task_selection &
( sh "$P/run_rounding_rest.sh" "$tree" "$logdir/final_rounding_rest.out"; sh "$P/run_labels.sh" "$tree" "$logdir/final_labels.out" ) &
( sh "$P/run_validation.sh" "$tree" "$logdir" final; sh "$P/run_probe.sh" "$tree" "$P/u1b_smoke.jl" "$logdir/final_smoke.out" "the rebased tree $(git -C "$tree" rev-parse --short HEAD)" ) &
wait
echo "# run_final.sh done $(date -Is)"
