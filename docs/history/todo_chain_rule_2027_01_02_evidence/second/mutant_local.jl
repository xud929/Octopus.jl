# The rule I would ship, as a prelude over the patched tree: a partial agrees with the last cavity AS COMPILED within
# 1e-10 + 4 eps of the two partials. A declared quotient e0/mc2 is also good to four roundings of its two terms, in the
# precision they were given in. Nothing is carried along the line and no phase is moved.
using Octopus, ForwardDiff
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
@eval X begin
    _size(x) = _fd_each(v -> abs(Float64(v)), x)
    function Octopus._chain_terms(gamma::ForwardDiff.Dual, op, source, ref)
        g = Octopus._chain_given(source, ref)
        near = _fd_each(v -> _Rounded(v, 0.0), gamma)
        if g.e0 !== nothing
            m = _size(g.mc2)
            e = 4*max(Octopus._chain_eps(typeof(gamma)), map(x -> Octopus._chain_eps(typeof(x)), (g.e0, g.mc2, op === nothing ? gamma : op.gamma0))...)
            near = _fd_each((v, s) -> _Rounded(v, e*s), promote(gamma, _size(g.e0)/(2Octopus._primal(m) - m))...)
        end
        exit = op isa Octopus.ThinAcceleratingCavity ? _fd_each(v -> _Rounded(v, 0.0), Octopus._chain_number(op.gamma1)) : nothing
        return (; near, exit)
    end
    Octopus._chain_leave(link::NamedTuple, last) = (something(link.exit, link.near),)
    Octopus._chain_leave(link::NamedTuple, last::Tuple) = (something(link.exit, link.near),)
end
