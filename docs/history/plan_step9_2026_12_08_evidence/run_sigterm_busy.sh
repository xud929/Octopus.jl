#!/bin/sh
# Sends SIGTERM 6 s after start, records whether atexit/finally ran, the exit status and the time to exit.
JL=$1; out=$2; mkdir -p $out
for mode in spin threads sleep; do
  for th in 1 4; do
    d=$out/$mode-t$th; rm -rf $d; mkdir -p $d
    $JL --startup-file=no --threads=$th sigterm_busy.jl $d $mode > $d/log 2>&1 &
    pid=$!
    sleep 6
    t0=$(date +%s.%N); kill -TERM $pid; wait $pid; st=$?; t1=$(date +%s.%N)
    echo "$mode threads=$th status=$st exit_s=$(echo "$t1 - $t0" | bc) atexit=$(cat $d/atexit_$mode 2>/dev/null | tr -d '\n' || echo MISSING) finally_file=$( [ -e $d/finally_$mode ] && echo PRESENT || echo removed)"
  done
done
