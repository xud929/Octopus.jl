set -eu
export JULIA_DEPOT_PATH="$D/swap-depot:$HOME/.julia:"
export CUDA_VISIBLE_DEVICES=
bash "$D/load.sh" > "$D/$1-load.txt"
numactl --physcpubind=36-39 --membind=1 julia --startup-file=no --project=. --threads=4 "$E/swap.jl" > "$D/$1.tsv" 2>"$D/$1.log"
