#!/bin/sh
# O4 phase 2: the lattice-magnet fingerprint, base 11fcb09 (its own depot) and this branch, CPU and CUDA under the
# GPU lock, then compare (only drift-kick cases and the fused line may move)
B=/tmp/claude-octopus-s9d/O4/base
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac726e4659fb7aac9
D=/tmp/claude-octopus-s9d/O4/fp
L=/tmp/claude-octopus-s9d/gpu.lock
mkdir -p $D
(cd $B && flock $L numactl --physcpubind=24-31 --membind=0 /tmp/claude-octopus-s9d/O4/jl-O4base --project=. --threads=4 validation/lattice_magnet_fingerprint.jl run $D/base cuda > $D/run_base.log 2>&1)
(cd $W && flock $L numactl --physcpubind=24-31 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4 --project=. --threads=4 validation/lattice_magnet_fingerprint.jl run $D/new cuda > $D/run_new.log 2>&1)
(cd $W && /cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4 --project=. validation/lattice_magnet_fingerprint.jl compare $D/base $D/new > $D/compare.log 2>&1)
echo "FP DONE" >> $D/compare.log
