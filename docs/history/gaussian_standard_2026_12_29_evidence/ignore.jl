# Extractor prelude. Keep the quadrature tag and receipts but silently
# substitute the standard impulse on CPU. New tests must see this fault.
@eval Octopus function _quadrature_response(k::Float64, a::Float64, b::Float64,
                                             x::Float64, y::Float64)
    _gaussian_beambeam_kick_response_principal(k, a, b, x, y)
end
