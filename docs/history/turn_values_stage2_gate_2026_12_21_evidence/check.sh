#!/usr/bin/env bash
# From the repository root. Requires Julia, Bash and ripgrep.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
check_blocks() {
    local pattern=$1 expected=$2
    local -a names
    mapfile -t names < <(rg -I "^@testset \"($pattern)" test/suite/ | cut -d '"' -f2)
    test "${#names[@]}" = "$expected"
    julia --project=. --startup-file=no --threads=4 --check-bounds=yes \
        test/run_extracted_testsets.jl "${names[@]}"
}
(
    export CUDA_VISIBLE_DEVICES=
    export OCTOPUS_EXTRACT_PRELUDE="$here/split-probe.jl"
    check_blocks 'The measured CUDA split point includes|GPU line segments: the four forms|A compiled line.s key holds|The Float(32|64) instance set is one|Radiation turn values preserve|Radiation validates moving inputs|A drawing element on a beam type' 8
)
julia --project=. --startup-file=no --threads=4 -e 'import CUDA; @assert CUDA.functional()'
check_blocks 'GPU line segments: measure_execution judges|Execution measurement on CUDA: a variant changing the launch geometry' 2
