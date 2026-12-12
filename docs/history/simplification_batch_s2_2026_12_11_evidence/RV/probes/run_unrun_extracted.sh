#!/bin/bash
# run_unrun_extracted.sh <titles file> <log> (reviewer RV, 2026-12-12): the testsets of test/suite/elements_tracking.jl
# that follow the one failing on 283465a ("Cross-backend rounding classes state their measurement point, ...", line
# 5201, red since unit U5's misaligned identity), which the suite's file therefore never reaches, run extracted
# (test/run_extracted_testsets.jl) on this tree, CUDA visible, NUMA node 1, 4 threads, with a scratch environment holding
# ForwardDiff 1.5.0 stacked on the load path (a test-only dependency the runner's --project=. cannot resolve).
titles="$1"; log="$2"
wt=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a6f912d245c9a6f2a
cd "$wt" || exit 2
mapfile -t args < "$titles"
{
  echo "# JULIA_LOAD_PATH=@:/tmp/claude-octopus-sb2/RV/fdenv:@stdlib numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 test/run_extracted_testsets.jl <${#args[@]} titles of elements_tracking.jl after line 5201>"
  echo "# tree: $(git -C "$wt" rev-parse HEAD) (src of 283465a); start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
JULIA_LOAD_PATH="@:/tmp/claude-octopus-sb2/RV/fdenv:@stdlib" numactl --cpunodebind=1 --membind=1 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-RV --project=. --threads=4 \
  test/run_extracted_testsets.jl "${args[@]}" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
