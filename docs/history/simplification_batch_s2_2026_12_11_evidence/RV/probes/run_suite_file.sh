#!/bin/sh
# run_suite_file.sh <file without .jl> <log>: one suite file through the RV wrapper, pinned to NUMA node 1, 4 threads,
# CUDA visible (reviewer RV, the rounding simplification batch's second session, 2026-12-12). The log starts with the
# command, the tree and the GPU's other processes before the run, and ends with them after it.
f="$1"; log="$2"
wt=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a6f912d245c9a6f2a
cd "$wt" || exit 2
{
  echo "# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'"
  echo "# tree: $(git -C "$wt" rev-parse HEAD) (working tree changes outside RV/: $(git -C "$wt" status --porcelain | grep -v 'evidence/RV/' | wc -l) paths)"
  echo "# start: $(date -Is)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
start=$(date +%s)
numactl --cpunodebind=1 --membind=1 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-RV \
  --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" >> "$log" 2>&1
rc=$?
end=$(date +%s)
{
  echo "# GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  echo "# end: $(date -Is) exit $rc wall $(( (end - start) / 60 )) min $(( (end - start) % 60 )) s"
} >> "$log"
exit $rc
