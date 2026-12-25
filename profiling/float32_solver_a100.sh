#!/usr/bin/env bash
# Reproduce the 2026-12-24 Float32 solver study on one Perlmutter A100.
# From an Octopus checkout containing the original commit, inside an allocation:
#   srun -n 1 -c 4 --gpus-per-task=1 bash profiling/float32_solver_a100.sh
# Requires Julia 1.12.4 and the project's dependencies installed in the depot.
# Run with --prepare on the login node first to instantiate them without a GPU.
# One result directory per invocation under result/float32_a100/. No submission.
set -euo pipefail
if [[ $# -gt 1 || ( $# -eq 1 && $1 != --prepare ) ]]; then
    echo "Usage: bash profiling/float32_solver_a100.sh [--prepare]" >&2
    exit 2
fi
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
commit=9a5441b6d18b0fe3178ee9af54d091ff1c1b4629
evidence=docs/history/float32_solver_on_float64_beams_2026_12_24_evidence
git -C "$root" cat-file -e "$commit^{commit}"
mkdir -p "$root/result/float32_a100"
out=$(mktemp -d "$root/result/float32_a100/${SLURM_JOB_ID:-local}.XXXXXXXX")
echo "Output directory: $out"
mkdir "$out/source"
git -C "$root" archive "$commit" Project.toml Manifest.toml src ext \
    "$evidence/probe.jl" "$evidence/repeat.jl" | tar -xC "$out/source"
cd "$out/source"
{
    git -C "$root" log -1 --format='commit %H%ntree %T' "$commit"
    sha256sum Project.toml Manifest.toml "$evidence/probe.jl" "$evidence/repeat.jl"
    date -u +%FT%TZ
    hostname
    julia --version
} | tee "$out/environment.txt"
run=(julia --project=. --startup-file=no --threads=4)
if [[ ${1:-} == --prepare ]]; then
    "${run[@]}" -e 'using Pkg; Pkg.instantiate()'
    exit 0
fi
"${run[@]}" -e '
    using Octopus, CUDA
    @assert VERSION == v"1.12.4" && Threads.nthreads() == 4
    @assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")
    CUDA.functional() || error("CUDA required")
    device = CUDA.name(CUDA.device())
    println("active device = ", device, ", threads = ", Threads.nthreads())
    occursin("A100", device) || error("the comparison requires an A100")
    CUDA.versioninfo()
' 2>&1 | tee -a "$out/environment.txt"
for script in probe repeat; do
    "${run[@]}" "$evidence/$script.jl" 2>&1 | tee "$out/$script.log"
done
# The frozen script reports a five-task median at both particle counts for
# each of its two solvers. Keep both full logs for the physics comparison.
grep -q 'kick error' "$out/probe.log"
test "$(grep -cE '^(pic128|gauss) +N=.+gain ' "$out/repeat.log")" -eq 4
(cd "$out" && sha256sum environment.txt probe.log repeat.log > SHA256SUMS)
echo "Completed both A100 runs in $out"
