# Include in a script-mode Octopus module. Candidate adds a Float64 specialization.
# The preexisting untyped method stays available as the standard path.
@inline function u3_standard(kbb,s1,s2,x,y)
    invoke(_gaussian_beambeam_kick_response_principal, Tuple{Any,Any,Any,Any,Any}, kbb,s1,s2,x,y)
end
@inline function u3_cuda_standard(kbb,s1,s2,x,y)
    invoke(_cuda_gaussian_beambeam_kick_response_principal, Tuple{Any,Any,Any,Any,Any}, kbb,s1,s2,x,y)
end
@inline function _gaussian_beambeam_kick_response_principal(k::Float64,s1::Float64,s2::Float64,x::Float64,y::Float64)
    campaign_response(k,s1,s2,x,y,u3_standard)
end
@inline function _cuda_gaussian_beambeam_kick_response_principal(k::Float64,s1::Float64,s2::Float64,x::Float64,y::Float64)
    campaign_response(k,s1,s2,x,y,u3_cuda_standard)
end
