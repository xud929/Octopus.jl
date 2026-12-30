#!/usr/bin/env bash
# Linux-only receipt. Run from the repo root on four unused cores and
# their siblings. Arguments are a new output directory and physical IDs.
set -eu
out=$1
cores=$2
test ! -d "$out"
mkdir -p "$out"
mask=$(python3 -c 'import sys; c=set(map(int,sys.argv[1].split(","))); assert len(c)==4 and max(c)<64; print(",".join(map(str,sorted(c|{i+64 for i in c}))))' "$cores")
export JULIA_DEPOT_PATH="$out/depot:$HOME/.julia:"
export JULIA_NUM_PRECOMPILE_TASKS=3
export OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate CUDA_VISIBLE_DEVICES=0
export OPENBLAS_NUM_THREADS=1
printf 'using Octopus\n' > "$out/load.jl"
echo "head $(git rev-parse HEAD)" > "$out/start"
git diff HEAD -- src | sha256sum >> "$out/start"
date -Is >> "$out/start"
taskset -c "$mask" julia --check-bounds=yes --startup-file=no --project=. -t4 -e 'using Octopus; println(pathof(Octopus)); @assert Octopus.CUDA.functional(); println(Octopus.CUDA.name(Octopus.CUDA.device()))' >> "$out/start" 2>&1
rc=0
taskset -c "$mask" python3 "$(dirname "$0")/watch.py" "$out/placement.tsv" "$cores" single \
    /usr/bin/time -f 'wall %e CPU %P peak_kB %M exit %x' -o "$out/timing" \
    julia --check-bounds=yes --startup-file=no --project=. --threads=4 -L "$out/load.jl" validation/tracking_backend_consistency.jl \
    >"$out/output" 2>&1 || rc=$?
date -Is >> "$out/start"
sha256sum "$out/output" >> "$out/start"
echo "exit $rc" >> "$out/start"
cat "$out/start" "$out/timing"
exit "$rc"
