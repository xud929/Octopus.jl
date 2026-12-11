#!/bin/sh
# R2: CPU per-turn of the combined-function arc's drift-kick model, PREO4 vs NEW, one thread pinned to one core
# (memory node of that core), 4000 particles, 3 turns x 9 reps, ABAB x3, F64 and F32.
. /tmp/claude-octopus-s9d/R2/probes/env.sh
export R1_NCELL=4
OUT=/tmp/claude-octopus-s9d/R2/out/cost_cpu.log
P=/tmp/claude-octopus-s9d/R2/probes/cost_cf.jl
for pair in 1 2 3; do
  for cfg in "dk cpu f64 4000 3 9" "dk cpu f32 4000 3 9"; do
    for t in PREO4 NEW; do
      eval D=\$$t
      echo "PAIR $pair $t $cfg" >> $OUT
      (cd $D && numactl --physcpubind=60 --membind=1 $JL --project=. --threads=1 $P $cfg 2>&1 | grep "RESULT\|ERROR" >> $OUT)
    done
  done
done
echo "COST CPU DONE" >> $OUT
