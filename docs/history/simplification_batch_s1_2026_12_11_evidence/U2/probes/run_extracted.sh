#!/bin/sh
# U2's seven new testsets, extracted (test/run_extracted_testsets.jl), against the project given ($1: the U2 tree or the base copy)
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a6f88f34bfcc89806
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U2
cd $W
echo "# cmd: numactl --physcpubind=$2 --membind=0 jl-U2 --project=$1 --threads=4 test/run_extracted_testsets.jl <U2's seven testsets> (suite files of the U2 tree); start $(date)"
numactl --physcpubind=$2 --membind=0 $J --project=$1 --threads=4 test/run_extracted_testsets.jl \
 "The strong beam's 256-bit route: the PSD check as a Cholesky, the BigFloat Faddeeva function, the near-round factor (the rounding simplification batch, unit U2)" \
 "The 256-bit Faddeeva function against Taylor's series at 1024 bits, every form and every switch (the rounding simplification batch, unit U2)" \
 "The 256-bit reference rounds every stored parameter through T before it widens (the owner's question 11; the rounding simplification batch, unit U2)" \
 "Every instance has a 256-bit route or declares why (_no_exact_route, both ways; the rounding simplification batch, unit U2)" \
 "Near-round precision support and tracking consumers" \
 "The 256-bit reference's draw seam: inside _with_exact_reference(T) a BigFloat draw is the arm's, widened exactly, and the CPU route's workers see it; outside both refusals stand (the rounding simplification batch, unit U2)" \
 "A turn table's refusal advice is followed: a BigFloat table digests over its Float64 values, and the Float64 and Float32 digests are unchanged (the rounding simplification batch, unit U2)" 2>&1
echo "# exit $? end $(date)"
