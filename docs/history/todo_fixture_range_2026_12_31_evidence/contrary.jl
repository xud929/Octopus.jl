# Run in a separate process. Restore the former per-consumer lookup for the
# four artifact constructors only. The unmodified verifier must exit nonzero.
using Octopus
function Octopus._fixture_streams(builders::typeof(Octopus._ARTIFACT_STREAM_BUILDERS))
    map(builders) do build
        build(Octopus._unheld_rng_id(Octopus._GLOBAL_RNG_ID_COUNTER[] + 1_000_000))
    end
end
include("verify.jl")
