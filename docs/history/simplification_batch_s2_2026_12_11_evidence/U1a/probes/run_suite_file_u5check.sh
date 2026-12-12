#!/bin/sh
# run_suite_file_u5check.sh <file without .jl> <log>: one suite file, on the scratch tree result/u5check (2f186f5 with U5 Part B applied), through the U1a wrapper, pinned to NUMA node 0, 4 threads
# (unit U1a, the rounding simplification batch's second session, 2026-12-11). The log starts with the command, the
# tree and the GPU's other processes before the run.
f="$1"; log="$2"
wt=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a774a297e320daded/result/u5check
cd "$wt" || exit 2
{
  echo "# numactl --cpunodebind=0 --membind=0 jl-U1a --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'"
  echo "# tree: $(git -C "$wt" rev-parse HEAD) (plus the working tree's changes: $(git -C "$wt" status --porcelain | wc -l) paths)"
  echo "# start: $(date -Is)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
start=$(date +%s)
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1a \
  --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" >> "$log" 2>&1
rc=$?
end=$(date +%s)
{
  echo "# GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  echo "# end: $(date -Is) exit $rc wall $(( (end - start) / 60 )) min $(( (end - start) % 60 )) s"
} >> "$log"
exit $rc
