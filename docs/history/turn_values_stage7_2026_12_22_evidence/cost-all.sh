set -eu
bash "$D/run-cost.sh" > "$D/cost.txt" 2>&1
export JULIA_DEPOT_PATH="$D/clock-depot:$HOME/.julia:"
bash "$D/load.sh" > "$D/pair-cost-load.txt"
numactl --physcpubind=4-7 --membind=0 julia --compiled-modules=existing --startup-file=no --project=. --threads=4 -L "$D/affinity.jl" "$D/pair-cost.jl" > "$D/pair-cost.tsv" 2>"$D/pair-cost.log"
bash "$D/load.sh" >> "$D/pair-cost-load.txt"
