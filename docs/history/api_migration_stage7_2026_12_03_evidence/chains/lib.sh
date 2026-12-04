#!/bin/bash
# Stage-7 runner helpers (bash, never zsh). Every Julia launch: the executable-level live check first
# (zombies excluded), then start/exit/wall into stage7/runs.txt. Usage: source lib.sh; run_logged LABEL LOG CMD...
REPO=/cfs/ad/dxu/Library/Julia/Octopus
R=$REPO/result/api_migration_2026_12_01
S7=$R/stage7
RUNS=$S7/runs.txt
live_check() {
  local live
  live=$(ps -C julia,mpiexec,mpiexec.hydra -o pid=,stat=,etime=,args= 2>/dev/null | awk '$2 !~ /^Z/')
  if [ -n "$live" ]; then echo "LIVE:"; echo "$live"; return 3; fi
  return 0
}
run_logged() {
  local label=$1 log=$2; shift 2
  local head dirty t0 t1 ec
  head=$(git -C $REPO rev-parse --short HEAD); dirty=$(git -C $REPO status --short | wc -l)
  if ! live_check; then echo "[$label] REFUSED: live julia/mpiexec $(date -u +%FT%TZ)" >> $RUNS; return 3; fi
  t0=$(date +%s.%N)
  echo "[$label] start $(date -u +%FT%TZ) head $head dirty $dirty load $(cut -d' ' -f1-3 /proc/loadavg) cmd: $*" >> $RUNS
  "$@" > "$log" 2>&1; ec=$?
  t1=$(date +%s.%N)
  echo "[$label] exit=$ec wall_s=$(echo "$t1 - $t0" | bc) end $(date -u +%FT%TZ) log=${log#$REPO/}" >> $RUNS
  return $ec
}
