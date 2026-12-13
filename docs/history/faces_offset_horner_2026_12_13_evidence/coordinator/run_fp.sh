#!/bin/sh
# The lattice-magnet fingerprint on the base (bb638e9b: src of 465e4705) and on unit F's tree (b0b580b6), each from a
# detached worktree under /tmp in a depot of its own (base: jl-CI, F: jl-CO), CUDA, node 0, 4 threads, one after the
# other; then compare and stored (the faces' offset and Horner loop session, 2026-12-13).
R=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13
O=$R/CO/fingerprint
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
for pair in "base bb638e9b jl-CI" "F b0b580b6 jl-CO"; do
  set -- $pair; N=$1; C=$2; JL=$R/bin/$3; WT=/tmp/claude-octopus-fh/CO/wt-fp-$N
  [ -d "$WT" ] || git worktree add --detach -q "$WT" "$C" || exit 2
  rm -rf $O/dir_$N
  ( cd "$WT" && echo "# $N $C $(git rev-parse HEAD) start $(date -u +%FT%TZ) GPU apps: $(nvidia-smi --query-compute-apps=pid --format=csv,noheader | tr '\n' ' ')" > $O/run_$N.log
    numactl --cpunodebind=0 --membind=0 $JL --project=. --threads=4 validation/lattice_magnet_fingerprint.jl run $O/dir_$N cuda >> $O/run_$N.log 2>&1
    echo "EXIT $? $(date -u +%FT%TZ)" >> $O/run_$N.log )
done
WT=/tmp/claude-octopus-fh/CO/wt-fp-F
( cd "$WT" && $R/bin/jl-CO --project=. validation/lattice_magnet_fingerprint.jl compare $O/dir_base $O/dir_F > $O/compare.log 2>&1; echo "EXIT $?" >> $O/compare.log
  $R/bin/jl-CO --project=. validation/lattice_magnet_fingerprint.jl stored $O/dir_base > $O/stored_base.log 2>&1; echo "EXIT $?" >> $O/stored_base.log
  $R/bin/jl-CO --project=. validation/lattice_magnet_fingerprint.jl stored $O/dir_F > $O/stored_F.log 2>&1; echo "EXIT $?" >> $O/stored_F.log )
echo FP_DONE
