# An active partial is dropped where a plain number is stored.
using Octopus, ForwardDiff
Octopus._chain_active(x::ForwardDiff.Dual) = false
