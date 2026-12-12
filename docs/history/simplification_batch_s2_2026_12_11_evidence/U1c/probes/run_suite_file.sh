#!/bin/sh
# U1c: one suite file plus the structural core, on this worktree's tree, output with the command on top.
# usage: run_suite_file.sh <out file> <suite file, e.g. core.jl>
out=$1; file=$2
wt=$(cd "$(dirname "$0")/../../../../.." && pwd)
jl=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1c
tree=$(cd "$wt" && git rev-parse --short HEAD)
dirty=$(cd "$wt" && git status --porcelain | wc -l)
echo "# cmd: numactl --cpunodebind=1 --membind=1 jl-U1c --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$file\"], julia_args=[\"--threads=4\"])' (HEAD $tree, $dirty paths changed in the working tree); start $(date)" > "$out"
cd "$wt" || exit 2
numactl --cpunodebind=1 --membind=1 "$jl" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$file\"], julia_args=[\"--threads=4\"])" >> "$out" 2>&1
rc=$?
echo "# exit $rc end $(date)" >> "$out"
exit $rc
