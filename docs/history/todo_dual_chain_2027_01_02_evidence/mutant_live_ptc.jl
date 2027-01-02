# The live PTC link drops its partials.
using Octopus, ForwardDiff
@eval Octopus function _ptc_link_gamma(f::_TurnPTCCavity{R,F,P,A,V},ref,::Type{T}) where {R,F,P,A,V,T}
    d = merge(f.reference,(dynamic=false,))
    return _chain_value(_turn_cavity_pair(d,ref,T,"reference chain",V).gamma0)
end
