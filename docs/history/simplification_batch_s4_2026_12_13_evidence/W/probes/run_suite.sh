#!/bin/bash
# run_suite.sh <log> <only list> [env assignments...] (unit W, 2026-12-13): one `Pkg.test(only=...)` run of the suite
# files named (core.jl with them; the parallel driver's default workers) through W's julia wrapper, NUMA node 0, four
# threads, with the header the session's rules ask for (the command, the tree, the GPU's co-tenants before and after).
# Extra arguments are environment assignments for the run (e.g. CUDA_VISIBLE_DEVICES= to hide the GPU). Run from the
# worktree's root; the log goes where the first argument says (the bulk directory).
log="$1"; only="$2"; shift 2
wt=$(pwd)
{
  echo "# ${*:+env $* }numactl --cpunodebind=0 --membind=0 jl-W --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$only\"], julia_args=[\"--threads=4\"])'"
  echo "# tree: $(git -C "$wt" rev-parse --short HEAD) (status: $(git -C "$wt" status --porcelain src ext test | wc -l) changed paths under src, ext, test); start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
env "$@" numactl --cpunodebind=0 --membind=0 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-W --project=. --threads=4 \
  -e "using Pkg; Pkg.test(test_args=[\"only=$only\"], julia_args=[\"--threads=4\"])" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
exit $rc
