# The exit energy is refused when the Beam takes it, after tracking, and no longer at compile.
using Octopus, ForwardDiff
function Octopus._station_exit_reference(acc, context)
    n(x) = Float64(Octopus._primal(x))
    g1 = last(Octopus._accelerating_exit_pair(n(acc.strength), n(acc.phase), n(acc.beta0), n(acc.gamma0)))
    return ReferenceParticle(; charge=context.charge, mc2=context.mc2, E0=g1 * context.mc2)
end
function Octopus._accelerating_exit_reference(entries::Tuple, current::ReferenceParticle{Float64})
    ops = Any[]
    Octopus._foreach_unrolled(entry -> Octopus._collect_compiled_cavities!(ops, entry), entries)
    op = ops[findlast(o -> o isa Octopus.ThinAcceleratingCavity, ops)]
    Octopus._plain_number(op.strength, Octopus._DUAL_EXIT_REFERENCE)
    return Octopus._station_exit_reference(op, current)
end
