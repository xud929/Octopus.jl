#!/bin/sh
# The rounding simplification batch's fourth session (2026-12-13): only=core, then the full gate (parallel form, CUDA
# active), on the commit given as $1, from a detached worktree, in the coordinator's depot. Never edit this file while
# it runs. Usage: run_gate.sh <commit>
C=$1
[ -n "$C" ] || { echo "usage: run_gate.sh <commit>"; exit 2; }
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-CO
G=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/gates
WT=/tmp/claude-octopus-sb4/CO/wt-gate
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
if [ -d "$WT" ]; then
    (cd "$WT" && git checkout --detach -q "$C") || exit 2
else
    git worktree add --detach "$WT" "$C" || exit 2
fi
cd "$WT" || exit 2
S=$(git rev-parse --short HEAD)
echo "START core $(date -u +%FT%TZ) HEAD $(git rev-parse HEAD) tree $(git rev-parse HEAD^{tree})" > $G/only_core_$S.log
$JL --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=core"], julia_args=["--threads=4"])' >> $G/only_core_$S.log 2>&1
rc=$?; echo "EXIT $rc $(date -u +%FT%TZ)" >> $G/only_core_$S.log
[ $rc -eq 0 ] || exit $rc
echo "START gate $(date -u +%FT%TZ) HEAD $(git rev-parse HEAD) tree $(git rev-parse HEAD^{tree})" > $G/full_gate_$S.log
$JL --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])' >> $G/full_gate_$S.log 2>&1
rc=$?; echo "EXIT $rc $(date -u +%FT%TZ)" >> $G/full_gate_$S.log
exit $rc
