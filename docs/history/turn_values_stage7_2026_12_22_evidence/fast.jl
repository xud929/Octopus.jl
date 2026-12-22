@generated function _with_collision_kicks(solver::S, kicks) where S
    values = [name === :kbb1 ? :(kicks.kbb1) :
              name === :kbb2 ? :(kicks.kbb2) : :(getfield(solver,$i))
              for (i,name) in enumerate(fieldnames(S))]
    return :(S($(values...)))
end
# Resolve one marker in a concrete solver type via dispatch. Store the
# result within the function so no boxed pair crosses the dispatch.
function _write_collision_kicks!(kicks,j,solver,beam1,beam2,e1,e2,turn,label)
    k1,k2 = _solver_kick_scales(solver,beam1,beam2,e1,e2)
    k1 === nothing && throw(ArgumentError("collision $label needs a solver with kbb1 and kbb2"))
    isfinite(k1) && isfinite(k2) || throw(ArgumentError("nonfinite collision kick at turn $turn"))
    kicks[j] = _CollisionKicks(e1,e2,k1,k2)
    return nothing
end
function _prepare_collision_kicks!(kicks,solvers,blocks1,blocks2,refs,beam1,beam2,turn)
    for j in eachindex(kicks)
        e1 = _local_collision_energy(blocks1,refs[1],beam1,j,turn)
        e2 = _local_collision_energy(blocks2,refs[2],beam2,j,turn)
        _write_collision_kicks!(kicks,j,solvers[j],beam1,beam2,e1,e2,turn,blocks1[j].collision.label)
    end
    return nothing
end
