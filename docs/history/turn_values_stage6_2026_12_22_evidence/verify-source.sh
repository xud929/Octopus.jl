#!/bin/bash
set -eu
# Run from the new checkout. D is the run directory, BASE the previous archives.
e=docs/history/turn_values_stage5_2026_12_22_evidence
export JULIA_LOAD_PATH="@:$D/test-env:@stdlib"
for n in 1 4; do
    JULIA_DEPOT_PATH="$D/thread$n-depot:$HOME/.julia:" julia --project=. --startup-file=no --threads="$n" "$e/thread.jl" > "$D/thread$n.tsv" 2>"$D/thread$n.log" &
    pids[$n]=$!
done
for n in 1 4; do
    wait "${pids[$n]}"
    cmp "$D/thread$n.tsv" "$e/thread$n.tsv"
done
diff <(cut -f2- "$D/thread1.tsv") <(cut -f2- "$D/thread4.tsv")
