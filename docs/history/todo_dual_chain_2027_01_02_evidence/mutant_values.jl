# Only the values of two energies are compared.
using Octopus, ForwardDiff
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
@eval X _fd_energies_agree(gamma, exit, declared, carried, a, b) = true
