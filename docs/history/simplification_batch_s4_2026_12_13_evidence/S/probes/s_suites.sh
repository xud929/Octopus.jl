#!/bin/bash
# s_suites.sh (unit S, 2026-12-13): the brief's suite files, one at a time, from a detached worktree of a commit (so no
# commit or rebase of the unit's own worktree voids a run), with a julia wrapper whose depot nothing else compiles in
# while they run; each log headed by the command, the tree and the pinning, under the bulk directory.
# Usage: s_suites.sh <tree dir> <julia wrapper> <out dir> <file> [<file>...]   (file names as `only=` takes them)
TREE=$1; JL=$2; OUTD=$3; shift 3
cd "$TREE" || exit 2
for f in "$@"; do
  OUT=$OUTD/suite_${f}_$(git -C "$TREE" rev-parse --short HEAD).out
  {
    echo "# numactl --cpunodebind=1 --membind=1 $(basename "$JL") --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])' (in $TREE)"
    echo "# tree: $(git -C "$TREE" rev-parse --short HEAD)$(git -C "$TREE" diff --quiet HEAD || echo ' WITH WORKING-TREE CHANGES'); pinned numactl node 1; CUDA_VISIBLE_DEVICES=${CUDA_VISIBLE_DEVICES-unset}; start $(date -Iseconds); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  } > "$OUT"
  t0=$(date +%s)
  numactl --cpunodebind=1 --membind=1 "$JL" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
  st=$?
  echo "# exit $st; $(( ($(date +%s) - t0) / 60 )) min; end $(date -Iseconds); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT"
done
