#!/bin/bash
# measure.sh TREE TAG SCRIPT ARGS... : one GPU process of at most 5 minutes (LIMIT) behind the campaign's lock.
# Writes TAG.tsv, TAG.err and TAG.run beside this script. The source is identified when the process starts.
D=/var/tmp/octopus-claude-20270102; export OUT=$(cd "$(dirname "$0")" && pwd) TAG=$2; tree=$1; script=$3; shift 3
cd "$tree" || exit 2
export JULIA_DEPOT_PATH=$D/c4/depot-w:$D/depot-coord:/cfs/ad/dxu/.julia TMPDIR=$D/c4/tmp OPENBLAS_NUM_THREADS=1
state() { echo "$* $(date -u +%FT%TZ) load $(cut -d' ' -f1-3 /proc/loadavg)"; }
export -f state
state "queued: $script $*, $(env | grep ^PIC_ | tr '\n' ' ')" > "$OUT/$TAG.run"
flock $D/gpu.lock bash -c '
  state "started: src $(git rev-parse HEAD:src) diff $(git diff HEAD -- src | sha256sum | cut -c1-16)" >> "$OUT/$TAG.run"
  exec timeout -k 10 ${LIMIT:-5m} "$@"' _ julia --project=. --threads=4 --startup-file=no "$OUT/$script" "$@" > "$OUT/$TAG.tsv" 2> "$OUT/$TAG.err"
state "exit $?" >> "$OUT/$TAG.run"
