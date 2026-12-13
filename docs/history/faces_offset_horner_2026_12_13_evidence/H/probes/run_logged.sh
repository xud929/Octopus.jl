#!/bin/bash
# run_logged.sh <log> <julia args...> (unit H, the faces' offset and Horner loop session, 2026-12-13): runs H's julia
# wrapper on the current directory's tree (run it from the worktree's root, or from a detached worktree of a commit),
# NUMA node 0 (the GPU's), with the header the session's rules ask for: the command, the tree and whether src/ is
# modified, the pinning, the GPU's co-tenants (nvidia-smi compute processes) before and after, and (from the host cost
# run on) the CPU co-tenants as the summed %CPU of the processes on each NUMA node (node 0: cpus 0-31 and 64-95; node 1:
# 32-63 and 96-127).
log="$1"; shift
wt=$(pwd)
nodeload() { ps -eo psr,pcpu --no-headers | awk '{n = (($1 >= 32 && $1 < 64) || $1 >= 96) ? 1 : 0; s[n] += $2} END {printf "node 0 %.0f%%, node 1 %.0f%%", s[0], s[1]}'; }
dirty=$(git -C "$wt" status --porcelain src ext | head -c 1)
{
  echo "# numactl --cpunodebind=0 --membind=0 jl-H --project=. $*"
  echo "# tree: $(git -C "$wt" rev-parse --short HEAD)${dirty:+ (src/ or ext/ modified in the working tree)}; start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'); CPU before: $(nodeload)"
} > "$log"
numactl --cpunodebind=0 --membind=0 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/bin/jl-H --project=. "$@" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'); CPU after: $(nodeload)" >> "$log"
exit $rc
