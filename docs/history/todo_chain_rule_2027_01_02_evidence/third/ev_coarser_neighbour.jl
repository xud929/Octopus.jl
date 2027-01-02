using Octopus, ForwardDiff
# the eV clause at the eps of the coarser neighbour instead of this cavity's own
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
@eval X _fd_energies_agree(gamma, exit, declared, a, b) = begin
    tol = Octopus._cavity_reference_rtol(a, b)
    (declared === nothing || declared.e0 === nothing) && return _fd_all((g, x) -> _fd_near(g, x, tol), promote(gamma, exit)...)
    return _fd_all((g, x, e, y) -> _fd_near(g, x, tol) || _fd_near(e, y, 4max(a, b)), promote(gamma, exit, declared.e0, exit * declared.mc2)...)
end
