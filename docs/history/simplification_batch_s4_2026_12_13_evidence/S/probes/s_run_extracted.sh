#!/bin/bash
# s_run_extracted.sh (unit S, 2026-12-13): named testsets extracted (test/run_extracted_testsets.jl) in a given tree with
# ForwardDiff on the load path (a scratch environment: the extracted runner does not load it), pinned to NUMA node 1,
# the output headed by the command, the tree and the pinning.
# Usage: s_run_extracted.sh <tree dir> <julia wrapper> <out file> <title> [<title>...]
TREE=$1; JL=$2; OUT=$3; shift 3
cd "$TREE" || exit 2
{
echo "# JULIA_LOAD_PATH=@:<scratch env with ForwardDiff>:@stdlib numactl --cpunodebind=1 --membind=1 $(basename "$JL") --project=. --threads=4 test/run_extracted_testsets.jl <titles below> (in $TREE)"
printf '#   title: %s\n' "$@"
echo "# tree: $(git -C "$TREE" rev-parse --short HEAD)$(git -C "$TREE" diff --quiet HEAD -- src ext test || echo " plus working-tree changes: $(git -C "$TREE" diff --name-only HEAD -- src ext test | tr '\n' ' ')"); pinned numactl node 1; start $(date -Iseconds)"
} > "$OUT"
JULIA_LOAD_PATH=@:/tmp/claude-octopus-sb4/S/fdenv:@stdlib numactl --cpunodebind=1 --membind=1 "$JL" --project=. --threads=4 \
    test/run_extracted_testsets.jl "$@" 2>&1 | grep -v "Warning: CUDA_Runtime_jll\|unsupported combination\|@ CUDA_Runtime_jll\|^│\|^└\|^\[0K" >> "$OUT"
echo "# end $(date -Iseconds)" >> "$OUT"
