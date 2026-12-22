set -eu
export CUDA_VISIBLE_DEVICES=
export JULIA_DEPOT_PATH="$D/noise-depot:$HOME/.julia:"
julia --startup-file=no --project=. --threads=4 "$E/coherence.jl" >"$D/coherence.tsv"
julia --startup-file=no --project=. --threads=4 "$E/edges.jl" >"$D/edges.log"
julia --startup-file=no --project=. --threads=4 validation/crab_cavity_noise_response.jl noise out="$D/noise" > "$D/noise.log" 2>&1
julia --startup-file=no --project=. --threads=4 examples/crab_cavity_noise.jl > "$D/example.log" 2>&1
for law in fixed rayleigh; do
    OCTOPUS_RESULT_DIR="$D/harness-$law" OCTOPUS_NOISE_RULE=spectral OCTOPUS_SPECTRUM=flat OCTOPUS_BAND=0,.001 OCTOPUS_TURNS=256 OCTOPUS_N_MACRO=64 OCTOPUS_RECORD_TURN_VALUES=1 OCTOPUS_SPECTRAL_AMPLITUDES="$law" julia --startup-file=no --project=. --threads=4 test/examples/crab_cavity_noise.jl >"$D/$law.log" 2>&1
done
