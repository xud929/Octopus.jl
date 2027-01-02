# The size of e0/mc2 is read from the quotient alone.
using Octopus, ForwardDiff
@eval Octopus _chain_declared_size(spec, gamma) = _primal(gamma) === gamma ? nothing : _chain_size(gamma, nothing, nothing)
