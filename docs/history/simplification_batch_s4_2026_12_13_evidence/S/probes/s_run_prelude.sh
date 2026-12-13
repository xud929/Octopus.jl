#!/bin/bash
# s_run_prelude.sh (unit S, 2026-12-13): every column-0 testset of test/suite/rounding_<prec>.jl extracted
# (test/run_extracted_testsets.jl) with a prelude planted first (OCTOPUS_EXTRACT_PRELUDE), the header naming the
# command, the tree and the pinning. Usage: s_run_prelude.sh <tree dir> <julia wrapper> <prelude> <out file> [float32|float64]
TREE=$1; JL=$2; PRE=$3; OUT=$4; PREC=${5:-float32}
cd "$TREE" || exit 2
mapfile -t TITLES < <(grep -o '^@testset "[^"]*"' test/suite/rounding_$PREC.jl | sed 's/^@testset "//; s/"$//')
{
echo "# OCTOPUS_EXTRACT_PRELUDE=$PRE numactl --cpunodebind=1 --membind=1 $JL --project=. --threads=4 test/run_extracted_testsets.jl <the ${#TITLES[@]} column-0 testsets of test/suite/rounding_$PREC.jl, in file order>"
echo "# tree: $(git -C "$TREE" rev-parse --short HEAD) ($TREE); pinned numactl node 1; start $(date -Iseconds); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
OCTOPUS_EXTRACT_PRELUDE=$PRE numactl --cpunodebind=1 --membind=1 "$JL" --project=. --threads=4 test/run_extracted_testsets.jl "${TITLES[@]}" >> "$OUT" 2>&1
st=$?
echo "# exit $st; end $(date -Iseconds); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT"
