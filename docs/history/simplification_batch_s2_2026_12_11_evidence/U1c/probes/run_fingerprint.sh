#!/bin/sh
# U1c: run the lattice-magnet fingerprint harness on this worktree's tree (`run <dir> cuda`) and write its output with
# the command on top. usage: run_fingerprint.sh <out file> <result dir>
# CPU pinned to NUMA node 1; the GPU shared (the nvidia-smi lines before and after say who else was on it).
out=$1; dir=$2
wt=$(cd "$(dirname "$0")/../../../../.." && pwd)
jl=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1c
tree=$(cd "$wt" && git rev-parse --short HEAD)
{
  echo "# cmd: numactl --cpunodebind=1 --membind=1 jl-U1c --project=. --threads=4 validation/lattice_magnet_fingerprint.jl run $dir cuda (HEAD $tree plus the working tree's script); start $(date)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader | tr '\n' ';')"
} > "$out"
cd "$wt" || exit 2
numactl --cpunodebind=1 --membind=1 "$jl" --project=. --threads=4 validation/lattice_magnet_fingerprint.jl run "$dir" cuda >> "$out" 2>&1
rc=$?
{
  echo "# GPU after: $(nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader | tr '\n' ';')"
  echo "# exit $rc end $(date)"
} >> "$out"
exit $rc
