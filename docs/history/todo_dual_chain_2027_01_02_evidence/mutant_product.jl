# Each station multiplies the size.
using Octopus, ForwardDiff
@eval Octopus _chain_advance(size, gain) = size * (1 + gain/_primal(size))
