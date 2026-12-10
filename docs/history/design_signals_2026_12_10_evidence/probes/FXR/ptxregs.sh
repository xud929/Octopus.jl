#!/bin/sh
# ptxregs.sh <asm>...: registers, stack frame and spills of each file's cuda_track_kernel entry (ptxas -v, sm_89)
P=/home/cfsd/dxu/.julia/artifacts/fa3b958ead91add96f0c6d67193b25bff9d59643/bin/ptxas
for f in "$@"; do
  $P -v -O3 --gpu-name sm_89 "$f" -o /tmp/claude-octopus-s9b/FXR/tmp/ptxregs.cubin 2>&1 |
    awk -v F="$f" '/Function properties for .*cuda_track_kernel/ {on=1; next} on && /stack frame/ {sf=$0} on && /Used [0-9]+ registers/ {match($0,/Used [0-9]+ registers/); print F ": " substr($0,RSTART,RLENGTH) ";" sf; on=0}'
done
rm -f /tmp/claude-octopus-s9b/FXR/tmp/ptxregs.cubin
