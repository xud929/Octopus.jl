#!/bin/bash
set -eu
# D is the absolute scratch folder. No simultaneous compilations.
for tag in timing grid; do
    driver="$D/timing.jl"
    if [ "$tag" = grid ]; then driver=profiling/turn_value_refresh.jl; fi
    bash "$D/load.sh" > "$D/$tag-load.txt"
    numactl --physcpubind=4-7 --membind=0 julia --compiled-modules=existing --startup-file=no --project=. --threads=4 -L "$D/affinity.jl" "$driver" > "$D/$tag.tsv" 2>"$D/$tag.log"
    bash "$D/load.sh" >> "$D/$tag-load.txt"
done
python3 -B "$D/review-check.py" "$D"
