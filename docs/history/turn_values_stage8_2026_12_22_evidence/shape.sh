set -eu
export JULIA_DEPOT_PATH="$D/shape-depot:$HOME/.julia:"
export JULIA_LOAD_PATH="@:$D/test-env:@stdlib"
mapfile -t titles < "$E/active-titles.txt"
julia --project=. --threads=4 --startup-file=no --check-bounds=yes test/run_extracted_testsets.jl "${titles[@]}" > "$D/active-shape.log" 2>&1
unset JULIA_LOAD_PATH
julia --startup-file=no --project=. --threads=4 "$E/coherence.jl" > "$D/coherence-shape.tsv"
cmp "$D/coherence-shape.tsv" "$D/coherence.tsv"
julia --startup-file=no --project=. --threads=4 "$E/public.jl" > "$D/public-shape.log" 2>&1
