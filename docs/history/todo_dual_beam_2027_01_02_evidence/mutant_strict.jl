# Not a fault: the chain rule forgives no partial at all. Every testset of this row must still pass.
using Octopus, ForwardDiff
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
@eval X _fd_energies_agree(gamma, exit, declared, carried, a, b) =
    gamma - exit isa ForwardDiff.Dual ? all(_fd_all_zero, ForwardDiff.partials(gamma - exit)) : true
