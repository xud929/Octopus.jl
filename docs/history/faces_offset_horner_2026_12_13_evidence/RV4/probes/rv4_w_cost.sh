#!/bin/sh
# rv4_w_cost.sh <tag> <tree> <rounds> <labelA> <preludeA|none> <labelB> <preludeB|none> [nogpu] (reviewer RV4,
# 2026-12-13): rv4_w_cost.jl one process per arm, the arms interleaved A, B, A, B, ... for <rounds> rounds, each process
# logged by run_logged.sh (16 threads, NUMA node 1) to result/.../RV4/<tag>_r<k>_<label>.out; refuses to start a GPU run
# while another process holds the GPU (unit H has the timing priority) and records the co-tenants of every process.
P=$(dirname "$0")
TAG=$1; TREE=$2; ROUNDS=$3; LA=$4; PA=$5; LB=$6; PB=$7; NOGPU=$8
busy() { [ -n "$(nvidia-smi --query-compute-apps=pid --format=csv,noheader)" ]; }
k=1
while [ $k -le $ROUNDS ]; do
  for arm in A B; do
    if [ $arm = A ]; then L=$LA; PR=$PA; else L=$LB; PR=$PB; fi
    if [ -z "$NOGPU" ] && busy; then
      echo "GPU busy before $TAG round $k arm $L: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';') -- stopping"; exit 3
    fi
    if [ "$PR" = none ]; then
      THREADS=16 $P/run_logged.sh ${TAG}_r${k}_$L $TREE $P/rv4_w_cost.jl $L $NOGPU
    else
      RV4_PRELUDE=$PR THREADS=16 $P/run_logged.sh ${TAG}_r${k}_$L $TREE $P/rv4_w_cost.jl $L $NOGPU
    fi
  done
  k=$((k + 1))
done
