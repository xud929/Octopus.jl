#!/bin/sh
# p_evidence.sh (unit P, 2026-12-13): the committed evidence of unit P's scans: each p_read.jl output's excerpt
# (p_trim.sh), the z-offset probe's output, and the summary of every scan (p_summarize.py) at the threshold chosen,
# 2^-15 (e 8), and at 2^-14 (e 7, below it only), trailing whitespace stripped.
P=$(cd "$(dirname "$0")/.." && pwd)
R=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/P
sh "$P/probes/p_trim.sh" above_Float32_n2000_s1 above_Float32_n2000_s2 above_Float32_n2000_s3 above_Float32_n2000_s4 \
  above_Float64_n2000_s1 above_Float64_n2000_s2 above_Float64_n2000_s3 above_Float64_n2000_s4 below_Float32_n2000 \
  below_Float64_n2000 kickfill_Float32_n2000 long_Float32_n2000 long_Float64_n2000
sed 's/[ \t]*$//' "$R/zoffset_base.out" > "$P/out/zoffset_base.out"
S="$P/probes/p_summarize.py"
{
  echo "# python3 -I probes/p_summarize.py <e> <outputs>: the scans of p_read.jl on tree 7fa7721f (the base: readings do not"
  echo "# depend on the declarations), NUMA node 0, N 2000, both arms, every turn up to 3"
  echo "## e 8 (the threshold 2^-15), magnets to 3 m: above_*_s*, below_*"
  python3 -I "$S" 8 "$R"/above_*_s*.out "$R"/below_*_n2000.out
  echo "## e 8, straight magnets of 6 and 10 m: long_*"
  python3 -I "$S" 8 "$R"/long_*_n2000.out
  echo "## e 7 (the threshold 2^-14), below it only, magnets to 3 m, then 6 and 10 m"
  python3 -I "$S" 7 "$R"/above_*_s*.out "$R"/below_*_n2000.out | grep below
  python3 -I "$S" 7 "$R"/long_*_n2000.out | grep below
} | sed 's/[ \t]*$//' > "$P/out/summary.out"
