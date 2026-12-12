#!/bin/bash
# run_logged_tree.sh <log> <project dir> <tree label> <julia args...> (reviewer RV2, 2026-12-12): run_logged.sh against an
# exported tree (a unit's commit before integration, `git archive <commit> src ext Project.toml Manifest.toml
# docs/todo.md` into scratch), NUMA node 1, the ForwardDiff scratch environment stacked, the header naming the tree.
log="$1"; proj="$2"; label="$3"; shift 3
{
  echo "# JULIA_LOAD_PATH=@:/tmp/claude-octopus-sb3/RV2/fdenv:@stdlib numactl --cpunodebind=1 --membind=1 jl-RV2 --project=<$label exported> $*"
  echo "# tree: $label; start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
JULIA_LOAD_PATH="@:/tmp/claude-octopus-sb3/RV2/fdenv:@stdlib" numactl --cpunodebind=1 --membind=1 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-RV2 --project="$proj" "$@" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
exit $rc
