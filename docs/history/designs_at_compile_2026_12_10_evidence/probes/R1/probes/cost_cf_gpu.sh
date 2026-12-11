#!/bin/sh
# R1: per-turn cost and registers of the combined-function arc (cost_cf.jl), base 53aa7dc vs new 11fcb09,
# ABAB, each run under the GPU lock, pinned like unit SD's runs.
. /tmp/claude-octopus-s9d/R1/probes/env.sh
export R1_NCELL=4
OUT=/tmp/claude-octopus-s9d/R1/out/cost_cf_gpu.log
L=/tmp/claude-octopus-s9d/gpu.lock
P=/tmp/claude-octopus-s9d/R1/probes/cost_cf.jl
for pair in 1 2; do
  for cfg in "exact cuda f64 1000000 20 3" "exact cuda f32 1000000 20 3" "dk cuda f64 1000000 20 3" "dk cuda f32 1000000 20 3"; do
    set -- $cfg
    R=""; [ $pair = 1 ] && R=/tmp/claude-octopus-s9d/R1/out/regs_base
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && flock $L numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg $R 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR\|REGS\|PLAN" >> $OUT)
    R=""; [ $pair = 1 ] && R=/tmp/claude-octopus-s9d/R1/out/regs_new
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && flock $L numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg $R 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR\|REGS\|PLAN" >> $OUT)
  done
done
for pair in 1 2; do
  for cfg in "exact cpu f64 20000 3 3" "dk cpu f64 20000 3 3"; do
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST CF DONE" >> $OUT
