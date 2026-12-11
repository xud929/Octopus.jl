#!/bin/sh
# R2 addendum 2: wall time of validation/tracking_backend_consistency.jl at the gate's CUDA-arm settings
# (OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate, --check-bounds=yes, 4 threads, Octopus loaded as a
# package through -L), c7c1ea3 against 812b008, each under the GPU lock, pinned.
. /tmp/claude-octopus-s9d/R2/probes/env.sh
PRE=/tmp/claude-octopus-s9d/R2/probes/preload.jl
echo 'using Octopus' > $PRE
for t in NEW FX2T; do
  eval D=\$$t
  OUT=/tmp/claude-octopus-s9d/R2/out/tbc_$t.log
  # warm the --check-bounds=yes images first, outside the timed run
  (cd $D && numactl -C 104-111 $JL --check-bounds=yes --project=. -e 'using Octopus' > /dev/null 2>&1)
  (cd $D && OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate flock /tmp/claude-octopus-s9d/gpu.lock \
     sh -c "s=\$(date +%s); numactl -C 104-111 $JL --check-bounds=yes --startup-file=no --threads=4 --project=. -L $PRE validation/tracking_backend_consistency.jl > $OUT 2>&1; rc=\$?; e=\$(date +%s); echo \"TREE $t exit \$rc wall \$((e - s)) s (inside the GPU lock)\" >> $OUT")
done
