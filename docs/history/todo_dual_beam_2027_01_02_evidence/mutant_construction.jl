# A dual beam's factors keep the construction energy after the reference has moved.
using Octopus, ForwardDiff
function Octopus._strong_beam_factors(beam::Beam{B,<:Octopus.Phase6DRep{<:AbstractVector{<:ForwardDiff.Dual}}}) where {B}
    f = invoke(Octopus._strong_beam_factors, Tuple{Beam{B}}, beam)
    return merge(f, (; E0_current=f.E0))
end
