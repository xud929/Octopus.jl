set -eu
export OUT="$D/$1"
mkdir "$OUT"
shift
export JULIA_DEPOT_PATH="$D/test-depot:$HOME/.julia:"
julia --startup-file=no --project="$D/test-env" --check-bounds=yes --threads=4 "$D/focused.jl" "$@" > "$OUT/log" 2>&1
tail "$OUT/log"
