# A placement is a second consumer of the same row. Keep only its two
# frames in the cell. The enclosed map can be rebound by the task (RF,
# apertures), updated by another binding or shared with a device workspace.
const _TURN_FRAME_KEYS = filter(k -> _PLACEMENT_PARAMS[k].type === Real, _PLACEMENT_PARAM_KEYS)
const _TURN_ALIGNMENT_KEYS = filter(!=(:ref_tilt), _TURN_FRAME_KEYS)
_frame_inputs(spec) = NamedTuple{_TURN_FRAME_KEYS}(map(k -> getparam(spec,k,0), _TURN_FRAME_KEYS))
_has_alignment(spec) = any(k -> !iszero(getparam(spec,k,0)), _TURN_ALIGNMENT_KEYS)

mutable struct _TurnFrameCell{F}
    value::F
end

struct _TurnPlacement{T,I,D}
    inputs::I
    design::D
    L::T
    h::T
    madx::Bool
    identity::Bool
end

function (f::_TurnPlacement{T})(base, ref) where T
    v = f.inputs
    dx = _turn_number(T,v.x_offset,:x_offset)
    dy = _turn_number(T,v.y_offset,:y_offset)
    dz = _turn_number(T,v.z_offset,:z_offset)
    xp = _turn_number(T,v.x_pitch,:x_pitch)
    yp = _turn_number(T,v.y_pitch,:y_pitch)
    tl = _turn_number(T,v.tilt,:tilt)
    psi = _turn_number(T,v.ref_tilt,:ref_tilt)
    aligned = f.identity || (dx == 0 && dy == 0 && dz == 0 && xp == 0 && yp == 0 && tl == 0)
    frames = if aligned
        id = map(T, _FP_IDENTITY)
        z = (zero(T),zero(T),zero(T))
        (id,z,id,z)
    else
        _placement_frames(T,dx,dy,dz,xp,yp,tl,psi,f.madx,f.L,f.h,f.design)
    end
    # Literal fields keep the unequal-length tuples unboxed.
    all(isfinite,frames[1]) && all(isfinite,frames[2]) &&
        all(isfinite,frames[3]) && all(isfinite,frames[4]) ||
        throw(ArgumentError("nonfinite placement frame in $T"))
    body = MisalignedElement(nothing,frames...,!aligned)
    R = _misalign_matrix(T,zero(T),zero(T),psi,false)
    return RefTilted(body,R[1],R[4],psi != 0)
end

@inline _placed_body(frame, body) =
    _with_roll_inner(frame, _with_alignment_inner(frame.inner, body))
@inline function _update(w::TurnModulated{E,<:_TurnFrameCell}, ctx::TrackingContext) where E
    body = _update(w.base.inner.inner,ctx)
    return TurnModulated(w.base,_placed_body(w.dependence.value,body),w.dependence)
end

# Separate effective body inputs before collecting columns. In particular,
# sharing the very same expression between the two must not duplicate it.
function _bind_moving_placement(spec::ElementSpec{K}, resolved, request, nominal) where K
    d = copy(params(spec))
    for key in _TURN_FRAME_KEYS
        haskey(d,key) && (d[key] = param(resolved,key))
    end
    body = ElementSpec{K}(d)
    dyn = _has_turn_value(body)
    op = if dyn || request.active
        _bind_turn_request(body,(dynamic=dyn, fields=_turn_input_keys(body)),nominal)
    else
        nominal
    end
    build = _TURN_BUILD[]
    return _bind_frame(spec,resolved,op,build === nothing ? 1 : build.position)
end

function _bind_frame(spec, geom, op, index; line=nothing)
    conv = getparam(geom,:misalign_convention,:bmad)
    _check_misalign_convention(conv, () -> "compile_runtime of $(kind(spec))")
    T = _wrap_numeric_type(geom,op)
    L, h = T(getparam(geom,:L,0)), T(getparam(geom,:h,0))
    identity = _misaligned_identity(op,T,L,h)
    madx = conv === :madx
    inputs = _frame_inputs(spec)
    design = _turn_design(nothing,line,madx)
    initial = _TurnPlacement(_frame_inputs(geom),design,L,h,madx,identity)
    frame = initial(nothing,nothing)
    cell = _TurnFrameCell(frame)
    build = _TURN_BUILD[]
    if build !== nothing
        path = _render_entry_path(_TURN_PLACEMENT[])
        name = isempty(path) ? string(something(getparam(spec,:name,nothing),"")) : path
        isempty(name) && (name = "#$index")
        fields = join([string(k) for (k,v) in pairs(inputs) if _has_turn_value(v)],", ")
        label = "$(kind(spec)) $name ($(isempty(fields) ? "member design roll" : fields))"
        push!(build.requests,(;spec,base=frame,cell,label,name,placement=(index,kind(spec)),
                              inputs,line,L,h,madx,identity))
    end
    base = _placed_body(frame,op)
    return TurnModulated(base,base,cell)
end

function _finish_frame_binding!(row, columns, req)
    inputs = map(v -> _turn_field!(row,v), req.inputs)
    _check_turn_readers(req.inputs,row.readers,req.label)
    _turn_columns!(columns,req,row,req.inputs)
    design = _turn_design(row,req.line,req.madx)
    f = _TurnPlacement(inputs,design,req.L,req.h,req.madx,req.identity)
    return _TurnBinding(f,req.base,req.cell,req.label,req.placement)
end

# Splitting a long assembly must retain the two live faces. This is
# the large CPU line planner's counterpart of the fused map above.
struct _HostTurnFace{Entrance,C}
    cell::C
end
_host_batchable(::_HostTurnFace) = true
@inline function (face::_HostTurnFace{Entrance})(x,px,y,py,z,pz) where Entrance
    r = face.cell.value
    m = r.inner
    if Entrance && r.active
        x,px,y,py = _s_rotate(r.c,r.s,x,px,y,py)
    end
    if m.active
        q,o = Entrance ? (m.qin,m.oin) : (m.qout,m.oout)
        x,px,y,py,z,pz = _frame_change(q,o,x,px,y,py,z,pz)
    end
    if !Entrance && r.active
        x,px,y,py = _s_rotate(r.c,-r.s,x,px,y,py)
    end
    return x,px,y,py,z,pz
end
@inline (face::_HostTurnFace)(::TrackingContext,id,x,px,y,py,z,pz) = face(x,px,y,py,z,pz)
_append_host_turn!(out,w) = _append_host_line_plan!(out,w.inner)
function _append_host_turn!(out,w::TurnModulated{E,C}) where {E,C<:_TurnFrameCell}
    push!(out,_HostTurnFace{true,C}(w.dependence))
    _append_host_line_plan!(out,w.inner.inner.inner)
    push!(out,_HostTurnFace{false,C}(w.dependence))
    return out
end

# A design roll can move an enclosing girder's faces without changing
# any arc length. Freeze unrolled steps and paths at compile, then use
# the floor plan's own composition order, including the partial arc at
# the girder centre. The step's local roll never rotates a straight.
function _moving_design(line)
    for e in line_entries(line)
        spec = e.spec
        spec isa AbstractElementSpec || continue
        _has_turn_value(getparam(e,:ref_tilt,0)) && return true
        spec isa ElementSpec{:line} && _moving_design(spec) && return true
    end
    return false
end

struct _DesignRoll{W}
    value::Union{Float64,_TurnSlot{W}}
    narrow::Bool
end
function _design_roll(row,entry)
    v = getparam(entry,:ref_tilt,0)
    live = _has_turn_value(v)
    # A numeric typed constructor stores its roll in the chosen precision.
    # A placement override instead stores the supplied number as given.
    # BeamLine stores its keywords unchanged even with a typed composite.
    narrow = live && getparam(entry,:_turn_typed_roll,false)
    x = row === nothing ? _turn_nominal(v) : _turn_field!(row,v)
    W = row === nothing ? Float64 : eltype(row.values)
    return _DesignRoll{W}(x isa _TurnSlot ? x : Float64(x),narrow)
end
function _design_angle(r::_DesignRoll)
    x = _turn_read(r.value)
    return r.narrow ? Float64(Float32(x)) : Float64(x)
end
function _girder_axes(rolls::Vector{<:_DesignRoll})
    Q = _FP_IDENTITY
    for r in rolls
        psi = _design_angle(r)
        iszero(psi) || (Q = _fp_mul(Q,_fp_rz(psi)))
    end
    return Q
end

struct _TurnFloorStep{W}
    length::Float64
    d::NTuple{3,Float64}
    R::NTuple{9,Float64}
    roll::_DesignRoll{W}
    straight::Bool
    h::Float64
end
_placement_length(s::_TurnFloorStep) = s.length
_floor_param(s::_TurnFloorStep, key::Symbol) = key === :h ? s.h : _design_angle(s.roll)
_floor_step(s::_TurnFloorStep) = s.straight ? (s.d,s.R) : _floor_roll(_design_angle(s.roll),s.d,s.R)

struct _GirderDesign{S}
    steps::S
    target::Float64
end
function (d::_GirderDesign)(::Type{T},which) where T
    Wr,Vr,We,Ve = _compose_girder(d.steps,d.target)
    return map(T,Wr),map(T,Vr),map(T,We),map(T,Ve)
end
struct _FixedDesign{F}
    frames::F
end
(d::_FixedDesign)(::Type{T},which) where T = map(x -> map(T,x), d.frames)
_turn_design(row,::Nothing,madx) = nothing
function _turn_design(row,line,madx)
    target = madx ? 0.0 : Float64(total_length(line))/2
    _moving_design(line) || return _FixedDesign(_girder_design_frames(line,target))
    W = row === nothing ? Float64 : eltype(row.values)
    addroll(Q,e) = [Q; _design_roll(row,e)]
    flat = _girder_flat_entries!(Any[],line_entries(line),_DesignRoll{W}[],addroll)
    steps = Tuple{_TurnFloorStep{W},Vector{_DesignRoll{W}}}[]
    for (e,axes) in flat
        d,R = _floor_step(e,0.0)
        L,h = Float64(_placement_length(e)),_floor_param(e,:h)
        straight = !(e.spec isa ElementSpec{:patch}) && (iszero(h) || iszero(L))
        push!(steps,(_TurnFloorStep(L,d,R,_design_roll(row,e),straight,h),axes))
    end
    return _GirderDesign(steps,target)
end
