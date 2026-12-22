set -eu
export JULIA_DEPOT_PATH="$D/grid-depot:$HOME/.julia:"
bash "$D/load.sh" > "$D/grid-load.txt"
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. \
    --threads=4 -L "$D/affinity.jl" profiling/turn_value_refresh.jl >"$D/grid.tsv" 2>"$D/grid.log"
bash "$D/load.sh" >> "$D/grid-load.txt"
python3 -B "$E/grid.py" "$D" > "$D/grid-check.txt"
