#!/bin/bash
# Run from repository root. Copy the isolated probe to scratch before an injection.
set -eu
P=$(dirname "$(realpath "$0")")
D=$(mktemp -d "${TMPDIR:-/tmp}/octopus-charge.XXXXXXXX")
trap 'rm -f "$D/trial.jl" "$D/integer.jl" "$D/err"; rmdir "$D"' EXIT
F=docs/history/trajectory_2026_12_27_evidence
sed 's|include(abspath("docs/history/trajectory_2026_12_27_evidence/integer.jl"))|include("integer.jl")|' "$P/charge.jl" > "$D/trial.jl"
check() {
    sed "$2" "$F/integer.jl" > "$D/integer.jl"
    if julia --startup-file=no --threads=4 "$D/trial.jl" > "$D/err" 2>&1; then
        echo "undetected: $1" >&2
        exit 1
    fi
    printf '%s ' "$1"
    grep 'AssertionError:' "$D/err" | head -1
    grep -F "$3" "$D/err" >/dev/null
}
check wrong_index 's/p = index_of(idx,t)/p = t/' "bins.q =="
check reused_tail 's/for j in t:32:np/for j in t:32:length(loss)/' "loss =="
check signed 's/eltype(rho)(q\[t\])/eltype(rho)(reinterpret(Int64,q[t]))/' 'rho[4, 4]'
check truncation 's/round(w\*scale)/trunc(w*scale)/' 'raw =='
