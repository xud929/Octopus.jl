# Only the values of the outer partials are judged, so a mixed or an inner one is missed.
using Octopus, ForwardDiff
Octopus._chain_active(x::ForwardDiff.Dual) = any(p -> !iszero(Octopus._primal(p)), ForwardDiff.partials(x))
