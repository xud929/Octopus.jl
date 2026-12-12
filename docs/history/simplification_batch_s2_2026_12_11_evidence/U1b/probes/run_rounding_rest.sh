#!/bin/sh
# run_rounding_rest.sh <tree> <log>: the testsets of rounding_float64.jl and rounding_float32.jl after their second,
# run extracted (test/run_extracted_testsets.jl), pinned to NUMA node 0, 4 threads, CUDA active where visible. The
# only= runs of the two files stop at their second testset, red on main since unit U3 (faa1774) removed the twelfth
# declaration: `rounding_suite_declarations` (test/suite/common.jl) holds `length(regimes) >= 12` and src/ declares 11;
# a failing top-level testset ends its file, so the testsets below would not run there.
tree="$1"; log="$2"
cd "$tree" || exit 2
{
  echo "# cd $tree; numactl --cpunodebind=0 --membind=0 jl-U1b --project=. --threads=4 test/run_extracted_testsets.jl <the titles>"
  echo "# tree $(git -C "$tree" rev-parse HEAD), start: $(date -Is)"
  echo "# GPU compute processes before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b \
  --project=. --threads=4 test/run_extracted_testsets.jl \
  "The 256-bit reference rounds every stored parameter through T before it widens, in Float64 (the owner's question 11; the rounding simplification batch, unit U2; moved here by unit U1b)" \
  "Every Float64 instance has a 256-bit route or declares why (_no_exact_route, both ways; the rounding simplification batch, unit U2; moved here by unit U1b)" \
  "The rounding reader's constants, metric, members, element-boundary scale and survival check (the rounding simplification batch, unit U1a)" \
  "The rounding reader's red witnesses: G, the untouched check, the metric's scale, a stale declaration, a closed row, a failed verification (the rounding simplification batch, unit U1a)" \
  "Every concrete track op of Octopus appears in the compiled line of an instance of the rounding set (the rounding simplification batch, unit U1a)" \
  "The 256-bit reference rounds every stored parameter through T before it widens, in Float32 (the owner's question 11; the rounding simplification batch, unit U2; moved here by unit U1b)" \
  "Every Float32 instance has a 256-bit route or declares why (_no_exact_route, both ways; the rounding simplification batch, unit U2; moved here by unit U1b)" \
  >> "$log" 2>&1
rc=$?
echo "# GPU compute processes after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
echo "# end: $(date -Is) exit $rc" >> "$log"
