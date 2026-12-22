set -eu
export JULIA_LOAD_PATH="@:$D/test-env:@stdlib"
export JULIA_DEPOT_PATH="$D/sym-depot:$HOME/.julia:"
julia --startup-file=no --project=. --threads=4 validation/symplecticity_validation.jl >"$D/symplectic.log" 2>&1 &
sym=$!
bash "$O6/verify-source.sh" > "$D/thread.log" 2>&1 &
th=$!
python3 -B "$O5/verify.py" "$D/targets" scripts >"$D/target.log" 2>&1 &
checks=$!
wait "$sym"
wait "$th"
wait "$checks"
