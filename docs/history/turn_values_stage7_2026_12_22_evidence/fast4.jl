struct _KickInputs{T}
    kbb1::Union{Nothing,T}
    kbb2::Union{Nothing,T}
end
struct _PairedTurn{P,R,T}
    plans::P
    refs::R
    inputs::Vector{_KickInputs{T}}
    values::Vector{_CollisionKicks{T}}
end
function _collision_handles(task,a,b,beam1,beam2,solvers)
    all(isnothing,task.reference_programs) && isempty(a.stations) && isempty(b.stations) && return nothing
    T = _collide_working_type(beam1,beam2)
    inputs = _KickInputs{T}[]
    for j in 1:length(a)-1
        s = _kick_solver(solvers[j])
        hasproperty(s,:kbb1) && hasproperty(s,:kbb2) || throw(ArgumentError(
            "collision $(a[j].collision.label) needs a solver with kbb1 and kbb2"))
        push!(inputs,_KickInputs{T}(s.kbb1,s.kbb2))
    end
    return _PairedTurn((a.turn_plan,b.turn_plan),task.reference_programs,inputs,
                       Vector{_CollisionKicks{T}}(undef,length(inputs)))
end

function _local_collision_energy(blocks,plan,ref,beam,j,turn)
    if ref !== nothing
        plan.links isa _ProgrammedRing && return plan.links.refs[blocks.stations[j]::Int].E0
        return _reference_at(ref,plan.program,turn).E0
    end
    station = isempty(blocks.stations) ? nothing : blocks.stations[j]
    (station === nothing || beam.reference === nothing) && return _collision_energy(beam)
    op = station isa _TurnCell ? station.value : station
    return _turn_exit_gamma(op)*beam.reference.mc2
end

function _prepare_collision_kicks!(h,a,b,beam1,beam2,turn)
    for j in eachindex(h.values)
        e1 = _local_collision_energy(a,h.plans[1],h.refs[1],beam1,j,turn)
        e2 = _local_collision_energy(b,h.plans[2],h.refs[2],beam2,j,turn)
        k1,k2 = _solver_kick_scales(h.inputs[j],beam1,beam2,e1,e2)
        isfinite(k1) && isfinite(k2) || throw(ArgumentError("nonfinite collision kick at turn $turn"))
        h.values[j] = _CollisionKicks(e1,e2,k1,k2)
    end
    return nothing
end

function _refresh_collision_turn!(task,a,b,beam1,beam2,h,turn)
    if h === nothing
        _refresh_plan!(a.turn_plan,nothing,turn,b.turn_plan)
        _refresh_plan!(b.turn_plan,nothing,turn)
        return nothing,nothing
    end
    p,q = h.plans
    refs = h.refs
    s1 = p === nothing ? nothing : _refresh_plan!(p,refs[1],turn,q,task,beam1.rep)
    s2 = q === nothing ? nothing : _refresh_plan!(q,refs[2],turn,nothing,task,beam2.rep)
    if _mp_nranks() > 1
        signature = try
            _prepare_collision_kicks!(h,a,b,beam1,beam2,turn)
            _turn_digest(h.values,length(h.values))
        catch err
            _turn_vote(false,nothing,turn,UInt64(0),err)
            rethrow()
        end
        _turn_vote(true,nothing,turn,signature,"")
    else
        _prepare_collision_kicks!(h,a,b,beam1,beam2,turn)
    end
    return s1,s2
end
