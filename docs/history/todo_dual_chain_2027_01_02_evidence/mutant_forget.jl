# The size of the terms is forgotten after each link.
using Octopus, ForwardDiff
@eval Octopus _chain_larger(a::Union{Real,Nothing}, b::Real) = a
@eval Octopus _chain_larger(a::Real, b::Real) = a
