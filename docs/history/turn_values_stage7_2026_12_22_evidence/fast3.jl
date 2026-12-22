function _local_collision_energy(blocks,ref,beam,j,turn)
    plan = blocks.turn_plan
    if ref !== nothing
        plan.links isa _ProgrammedRing && return plan.links.refs[blocks.stations[j]].E0
        return _reference_at(ref,plan.program::_TurnProgram,turn).E0
    end
    station = isempty(blocks.stations) ? nothing : blocks.stations[j]
    (station === nothing || beam.reference === nothing) && return _collision_energy(beam)
    op = station isa _TurnCell ? station.value : station
    return _turn_exit_gamma(op)*beam.reference.mc2
end

function _prepare_collision_kicks!(kicks,solvers,blocks1,blocks2,refs,beam1,beam2,turn)
    for j in eachindex(kicks)
        e1 = _local_collision_energy(blocks1,refs[1],beam1,j,turn)
        e2 = _local_collision_energy(blocks2,refs[2],beam2,j,turn)
        k1,k2 = _solver_kick_scales(solvers[j],beam1,beam2,e1,e2)
        k1 === nothing && throw(ArgumentError("collision $(blocks1[j].collision.label) needs a solver with kbb1 and kbb2"))
        isfinite(k1) && isfinite(k2) || throw(ArgumentError("nonfinite collision kick at turn $turn"))
        kicks[j] = _CollisionKicks(e1,e2,k1,k2)
    end
    return nothing
end

function _refresh_collision_turn!(task,a,b,beam1,beam2,solvers,kicks,turn)
    p,q = a.turn_plan,b.turn_plan
    refs = task.reference_programs
    # The first plan fills both chunks in order, including any shared
    # generator. Each plan then validates its own maps and boundary.
    owner = _mp_nranks() > 1 ? task : nothing
    s1 = p === nothing ? nothing : _refresh_plan!(p,refs[1],turn,q,owner,beam1.rep)
    s2 = q === nothing ? nothing : _refresh_plan!(q,refs[2],turn,nothing,owner,beam2.rep)
    if kicks !== nothing
        if _mp_nranks() > 1
            signature = try
                _prepare_collision_kicks!(kicks,solvers,a,b,refs,beam1,beam2,turn)
                _turn_digest(kicks,length(kicks))
            catch err
                _turn_vote(false,nothing,turn,UInt64(0),err)
                rethrow()
            end
            _turn_vote(true,nothing,turn,signature,"")
        else
            _prepare_collision_kicks!(kicks,solvers,a,b,refs,beam1,beam2,turn)
        end
    end
    return s1,s2
end
