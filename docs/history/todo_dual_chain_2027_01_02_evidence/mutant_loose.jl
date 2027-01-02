# The size of the terms is held to the tolerance of the values (the first repair).
using Octopus, ForwardDiff
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
@eval X function _fd_energies_agree(gamma, exit, declared, carried, a, b)
    near, far = _fd_size(gamma), _fd_size(exit)
    allowed = Octopus._cavity_reference_rtol(a, b) * (something(declared, near) + something(carried, far))
    return _fd_partials_within(promote(gamma - exit, allowed)...)
end
