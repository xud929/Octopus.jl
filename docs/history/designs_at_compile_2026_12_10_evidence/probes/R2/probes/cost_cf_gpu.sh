#!/bin/sh
# R2: per-turn cost and registers of the fused drift-kick kernel on R1's combined-function arc (a lattice unit O4 did
# not use: curved-potential dk bends with k1, k2, faces and FINT; quads and sextupoles at order 4), PREO4 (6922bcf,
# unit SD's constant-only design) vs NEW (2f4c92c, unit O4), ABAB, each run under the GPU lock, pinned.
. /tmp/claude-octopus-s9d/R2/probes/env.sh
export R1_NCELL=4
OUT=/tmp/claude-octopus-s9d/R2/out/cost_cf_gpu.log
L=/tmp/claude-octopus-s9d/gpu.lock
P=/tmp/claude-octopus-s9d/R2/probes/cost_cf.jl
for pair in 1 2; do
  for cfg in "dk cuda f64 1000000 20 3" "dk cuda f32 1000000 20 3"; do
    set -- $cfg
    R=""; [ $pair = 1 ] && R=/tmp/claude-octopus-s9d/R2/out/regs_preo4
    echo "PAIR $pair preo4 $cfg" >> $OUT
    (cd $PREO4 && flock $L numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg $R 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR\|REGS\|PLAN" >> $OUT)
    R=""; [ $pair = 1 ] && R=/tmp/claude-octopus-s9d/R2/out/regs_new
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && flock $L numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg $R 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR\|REGS\|PLAN" >> $OUT)
  done
done
for pair in 1 2; do
  for cfg in "dk cpu f64 20000 3 3" "dk cpu f32 20000 3 3"; do
    echo "PAIR $pair preo4 $cfg" >> $OUT
    (cd $PREO4 && numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && numactl --physcpubind=20-23 --membind=0 $JL --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST CF DONE" >> $OUT
