# A column is a view of the register the realiser actually reads. The
# traversal supplies the physical input's name, never another evaluation.
function _turn_columns!(out, request, row, x=request.spec, path="")
    index, k = request.placement
    _has_turn_value(x) || return
    if x isa ElementSpec
        for key in sort!(collect(keys(params(x))))
            key in _TURN_RECORD_KEYS && continue
            _turn_columns!(out, request, row, param(x,key), isempty(path) ? string(key) : "$path.$key")
        end
        if x isa ElementSpec{:gaussian_strong_beam}
            inputs = _gaussian_turn_inputs(x)
            if inputs !== nothing
                # Only the covariance derivation loses its inputs in
                # construction. The other fields above are authoritative
                # after placement and spec overrides.
                _turn_columns!(out, request, row, _gaussian_derivation(inputs),path)
                if inputs.sigma_delta !== nothing && :sigz in getparam(x,:_turn_overrides,())
                    _turn_columns!(out, request, row, inputs.sigz,"covariance.sigz")
                end
            end
        end
    elseif x isa NamedTuple
        for (key, v) in pairs(x)
            _turn_columns!(out, request, row, v, isempty(path) ? string(key) : "$path.$key")
        end
    elseif x isa Union{Tuple,AbstractArray}
        for (j,v) in enumerate(x)
            _turn_columns!(out, request, row, v,"$path[$j]")
        end
    elseif x isa AbstractKnobExpression && haskey(row.readers,x)
        slot = _TurnSlot(row.values,row.readers[x])
        inputs = [v.source for v in knob_dependencies(x; transitive=true, turn_sources=true).sources]
        push!(out,(;index, name=request.name, kind=k, field=path, slot, inputs))
    end
    return nothing
end

_turn_site(beam,c) = "beam$(beam)/$(c.name)@$(c.index).$(c.field)"
_turn_header(::Nothing) = nothing
_turn_header(layout) = layout.header

# A beam is checked even against a completely declared RF reference.
# That check leaves the arithmetic unchanged. Key the declaration, and
# include the beam when it supplies a physical input, constrains a live
# declaration, or provides the species for an accelerating exit.
_turn_reference_operand(x) = x
_turn_reference_operand(x::_TurnSlot) = (:slot, x.index)
# At a zero nominal displacement the faces alone cannot identify the
# convention, fixed geometry or precision used on a later turn. Key the
# immutable recipe, substituting slot numbers for changing registers.
_line_key(x::_TurnSlot) = _turn_reference_operand(x)
function _turn_binding_reference_key(b)
    b.refresh isa _TurnPlacement && return _line_key(b.refresh)
    b.refresh isa Union{_TurnThinRF,_TurnPTCCavity} || return nothing
    d = b.refresh.reference
    physical = d.e0 === nothing && d.gamma0 === nothing
    uses_context = physical || d.dynamic || b.base isa ThinAcceleratingCavity
    return (operands=map(_turn_reference_operand, (d.e0,d.gamma0,d.mc2,d.charge)),
            context=uses_context ? _line_key(d.context) : nothing)
end

# Two compiled lines with the same nominal maps may use different
# stochastic streams or different expressions. Keep the immutable input
# projection with the measured CUDA split point. The RNG is judged by
# the caller, the spectral table by its actual resolved digest.
function _turn_plan_key(plan)
    row = plan.row
    return (sources=map(_turn_key,row.sources), offsets=copy(row.offsets),
            tables=map(t -> t === nothing ? nothing : t.digest,row.tables),
            registers=copy(row.nominal), tape=copy(row.tape),
            references=map(_turn_binding_reference_key,plan.bindings),
            fields=[(c.index,c.kind,c.field,c.slot.index) for c in plan.columns])
end

function _turn_layout(plans; first_beam=1)
    all(isnothing, plans) && return nothing
    sources, placements = NamedTuple[], NamedTuple[]
    value_labels, field_labels = String[], String[]
    W = eltype(first(p.row.values for p in plans if p !== nothing))
    fields, values = _TurnSlot{W}[], _TurnSlot{W}[]
    ids = IdDict{Any,Int}()
    for (position, plan) in enumerate(plans)
        plan === nothing && continue
        beam = first_beam + position - 1
        row = plan.row
        for (i,source) in pairs(row.sources)
            haskey(ids,source) && continue
            id = length(sources)+1
            ids[source] = id
            outputs = _turn_count(source)
            meta = _source_receipt(row,i)
            push!(sources,(; id, beam, outputs, meta...))
            for j in 1:outputs
                push!(values,_TurnSlot(row.values,row.offsets[i]+j-1))
            end
        end
        for c in plan.columns
            push!(placements,(;beam,c.index,c.name,c.kind,c.field,source_ids=Tuple(ids[s] for s in c.inputs)))
            push!(field_labels,_turn_site(beam,c))
            push!(fields,c.slot)
        end
    end
    for s in sources
        sites = join((field_labels[i] for (i,c) in pairs(placements) if s.id in c.source_ids), ",")
        for j in 1:s.outputs
            push!(value_labels,"$sites/$(s.name)#$(s.id)[$j]")
        end
    end
    return (;header=(;sources,placements,value_labels,field_labels),values,fields)
end

# A hook moved a static knob or a spec inside a programmed window. Dynamic
# fields record its effect. A static element's new setting has no column.
# The knob and spec epochs do not say which element, if any, reads the change.
_warn_unrecorded_retune(::Nothing, turn) = nothing
function _warn_unrecorded_retune(art, turn)
    art.record_turn_values && _mp_is_root() || return nothing
    @warn("A static knob or a spec changed before turn $turn inside this window. The recorded turn values hold " *
          "the dynamic inputs only. If a static element reads the change, they do not reproduce it from there on. " *
          "Start a new window for it, or give the field a turn value.",
          maxlog=1, _id=Symbol(:octopus_unrecorded_retune_, objectid(art)))
    return nothing
end

function _same_turn_layout(layout, next, turn)
    isequal(_turn_header(layout),_turn_header(next)) || throw(ArgumentError(
        "turn-value columns or source provenance changed before turn $turn. Start a new execution window."))
    return nothing
end

# Turn inputs always draw Float64 normals. The exact reference widens
# those normals before evaluating the source and expression in BigFloat.
_counter_draw_type(source::_TurnInput,::Type) =
    isempty(_turn_components(_base_turn_source(source))) ? nothing : Float64
const _RECOMPILE_ROW = Base.ScopedValues.ScopedValue{Any}(nothing)
function _prepare_turn_window!(plan, first_turn, turns, seed=global_rng_seed(), method=global_rng_method_code())
    row = plan.row
    empty!(row.shared)
    row.live_seed = seed
    row.live_method = method
    try
        _check_turn_window(row, first_turn, turns)
    catch err
        err isa ArgumentError || rethrow()
        i = row.reading
        columns = i == 0 ? plan.columns : [c for c in plan.columns if any(t -> t === row.sources[i],c.inputs)]
        throw(ArgumentError("turn value for $(_reader_sites(columns)): $(err.msg)"))
    end
    for s in row.sources
        T = _counter_draw_type(s,eltype(row.values))
        T === nothing || T in _COUNTER_RNG_FLOAT_TYPES || throw(ArgumentError(
            "turn source $(_turn_name(s)) needs an unsupported draw type $T"))
    end
    return nothing
end

# A run divided into contiguous windows reads the same cells as one long
# window. Extend each source back to the first turn it read under this seed
# and method. A repositioned window or a new seed starts again.
_source_since(::Nothing, row, source, first_turn) = Int(first_turn)
function _source_since(streams, row, source, first_turn)
    current = get(streams.reading,source,nothing)
    current === nothing || return current.since
    prior = get(streams.read,source,nothing)
    (prior === nothing || prior.next != first_turn || prior.seed != row.live_seed ||
        prior.method != row.live_method) && return Int(first_turn)
    return prior.since
end

# Component and time are separate dimensions. A pink generator k reads
# floor(n / 2^k), so every key in its interval occurs at least once.
function _turn_overlap(a, b, first_turn, turns, sequences=nothing, since=(first_turn,first_turn))
    sa, sb = _base_turn_source(a), _base_turn_source(b)
    sa isa _TurnNoise && sb isa _TurnNoise && sa.rng_id == sb.rng_id || return nothing
    if sa isa _SpectralNoise && sb isa _SpectralNoise
        lanes = intersect(_turn_lanes(sa),_turn_lanes(sb))
        isempty(lanes) && return nothing
        bins = intersect(sa.bins,sb.bins)
        isempty(bins) && return nothing
        both = sa.amplitudes === sb.amplitudes === :rayleigh
        components = both ? (1,3,4) : (1,)
        cells = if first(bins) == 0 && both
            "DC components (1, 2)" * (last(bins) == 0 ? "" : ", bins 1:$(last(bins)), components $components")
        else
            "bins $bins, components $components"
        end
        return "rng_id $(sa.rng_id), Philox turn $(join(lanes,",")), $cells"
    end
    turns == 0 && return nothing
    function times(source, i, start)
        base = _base_turn_source(source)
        if _is_turn_generator(base)
            # Earlier innovations with this same seed and method still
            # drive the state. A delayed white draw may reuse one now.
            from = sequences === nothing ? first_turn : sequences[base.owner].since
            return from:(first_turn+turns-1)
        end
        lag = _source_delay(source)
        k = base isa _PinkNoise ? i-1 : 0
        return (max(0,start-lag) >> k):((first_turn+(turns-1)-lag) >> k)
    end
    ca,cb = _turn_components(sa),_turn_components(sb)
    common = Int[]
    for (i,c) in pairs(ca)
        j = findfirst(==(c),cb)
        j === nothing || isempty(intersect(times(a,i,since[1]),times(b,j,since[2]))) || push!(common,c)
    end
    isempty(common) && return nothing
    return "rng_id $(sa.rng_id), particle 0, components $common"
end

function _warn_turn_overlap!(reported, left, right, detail)
    msg = "Turn sources at $left and $right overlap on $detail. " *
          "Share one source explicitly or choose disjoint lanes or rng_id values."
    msg in reported && return
    push!(reported,msg)
    @warn msg
end

# Read the actual BPM occurrence at the draw. Predicting it at prepare
# would have to execute arbitrary schedule predicates a second time.
const _SPECTRAL_DRAWS = Base.ScopedValues.ScopedValue{Any}(nothing)
_check_bpm_draw(::Nothing, bpm, ctx, occ) = nothing
function _check_bpm_draw(draws, bpm, ctx, occ)
    for (s,label,lane) in draws.spectral
        s.rng_id == bpm.rng_id && lane == ctx.turn && occ in s.bins || continue
        detail = occ == 0 && s.amplitudes === :rayleigh ? "components (1, 2)" : "component 1"
        _warn_turn_overlap!(draws.reported,label,"BPM $(bpm.name)",
            "rng_id $(s.rng_id), turn $lane, occurrence $occ, $detail")
    end
    return nothing
end

function _check_radiation_draws!(reported, spectral, x, site, particles)
    if x isa Tuple
        for (j, item) in pairs(x)
            _check_radiation_draws!(reported, spectral, item,"$site/$j",particles)
        end
    elseif x isa Union{MisalignedElement,RefTilted,TurnModulated}
        _check_radiation_draws!(reported, spectral, x.inner,site,particles)
    elseif x isa CompositeLine
        _check_radiation_draws!(reported, spectral, x.ops,site,particles)
    elseif x isa LumpedRad && _lumped_rad_draws(x)
        for (s,label,lane) in spectral
            x.rng_id == s.rng_id || continue
            bins = intersect(s.bins,1:particles)
            isempty(bins) && continue
            components = s.amplitudes === :rayleigh ? (1,3,4) : (1,)
            _warn_turn_overlap!(reported,label,"$site radiation",
                "rng_id $(s.rng_id), turn $lane, particles $bins, components $components")
        end
    end
    return nothing
end

function _check_turn_sources!(reported, plans, first_turn, turns, lines, reps, streams=nothing)
    all(isnothing,plans) && return nothing
    sequences = streams === nothing ? nothing : streams.pending
    owners = IdDict{Any,Tuple{Any,Int}}()
    seen = Tuple{_TurnInput,String,Any,UInt64,Int}[]
    spectral = Tuple{_SpectralNoise,String,Int}[]
    # A delay changes the table index, never its synthesis seed. Check
    # even differently delayed uses before emitting a seed-drift warning.
    seeds = IdDict{Any,UInt64}()
    for plan in plans
        plan === nothing && continue
        for source in plan.row.sources
            s = _base_turn_source(source)
            s isa _SpectralNoise || continue
            get!(seeds,s,plan.row.seed) == plan.row.seed || throw(ArgumentError(
                "shared spectral source $(_turn_name(s)) was compiled under two seeds. Rebuild the task."))
        end
    end
    for (beam,plan) in pairs(plans)
        plan === nothing && continue
        row = plan.row
        for (i,source) in pairs(row.sources)
            s = _base_turn_source(source)
            if haskey(owners,source)
                other,j = owners[source]
                row.shared[i] = (other.values,other.offsets[j])
                continue
            end
            owners[source] = (row,i)
            s isa Union{_TurnNoise,_TurnTable} || continue
            site = join((_turn_site(beam,c) for c in plan.columns if any(t -> t === source,c.inputs)),", ")
            if s isa _SpectralNoise
                if row.seed != row.live_seed
                    @warn "SpectralNoise at $site was synthesised under seed $(row.seed), current seed $(row.live_seed). Rebuild the task to change its table."
                elseif row.live_method == RNG_PHILOX
                    for lane in _turn_lanes(s)
                        0 <= lane - first_turn < turns && push!(spectral,(s,site,lane))
                    end
                end
            end
            table = row.inputs[i]
            digest = table isa _TurnTable ? table.digest : nothing
            since = _source_since(streams,row,source,first_turn)
            streams === nothing || (streams.reading[source] =
                (;since,next=Int(first_turn)+turns,seed=row.live_seed,method=row.live_method))
            for (other,label,hash,seed,began) in seen
                b = _base_turn_source(other)
                b === s && continue
                _is_turn_generator(b) && _is_turn_generator(s) && b.owner === s.owner && continue
                s isa _SpectralNoise && b isa _SpectralNoise && seed != row.seed && continue
                overlap = _turn_overlap(source,other,first_turn,turns,sequences,(since,began))
                if overlap !== nothing
                    _warn_turn_overlap!(reported,label,site,overlap)
                elseif digest !== nothing && digest == hash && (s isa _TurnTable || b isa _TurnTable)
                    _warn_turn_overlap!(reported,label,site,"identical table data (SHA-256 $digest)")
                end
            end
            push!(seen,(source,site,digest,row.seed,since))
        end
    end
    isempty(spectral) && return nothing
    for (beam,line) in pairs(lines)
        _check_radiation_draws!(reported,spectral,line,"beam$beam",last(_mp_current_shard(reps[beam])))
    end
    return (;reported,spectral)
end
