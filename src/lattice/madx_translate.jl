export MADXSourceLocation, MADXDiagnostic, MADXTranslationError, MADXTranslation,
       translate_madx, write_madx_julia, madx_translation_option_schema

# The one source-family table drives acceptance and the table-coverage tests.
# Per-family conversion below consumes every accepted field or refuses it.
const _MADX_MAGNET_ATTRIBUTES = ("l","tilt",
    "e1","e2","fint","fintx","hgap","h1","h2","knl","ksl")
const _MADX_FAMILIES = Dict(
    "marker"=>(constructor=:MarkerSpec,attributes=("l",)),
    "drift"=>(constructor=:DriftSpec,attributes=("l",)),
    "quadrupole"=>(constructor=:QuadrupoleSpec,attributes=(_MADX_MAGNET_ATTRIBUTES...,"k0","k1","k1s")),
    "sextupole"=>(constructor=:SextupoleSpec,attributes=(_MADX_MAGNET_ATTRIBUTES...,"k2","k2s")),
    "octupole"=>(constructor=:OctupoleSpec,attributes=(_MADX_MAGNET_ATTRIBUTES...,"k3","k3s")),
    "sbend"=>(constructor=:SBendSpec,attributes=(_MADX_MAGNET_ATTRIBUTES...,"angle","k0","k0s","k1","k1s","k2","k2s","k3","k3s")),
    "rbend"=>(constructor=:RBendSpec,attributes=(_MADX_MAGNET_ATTRIBUTES...,"angle","k0","k0s","k1","k1s","k2","k2s","k3","k3s")),
    "multipole"=>(constructor=:ThinMultipoleSpec,attributes=("l","tilt","knl","ksl")),
    "solenoid"=>(constructor=:SolenoidSpec,attributes=("l","tilt","ks","ksi","knl","ksl")),
    "hkicker"=>(constructor=:CorrectorSpec,attributes=("l","tilt","kick","hkick")),
    "vkicker"=>(constructor=:CorrectorSpec,attributes=("l","tilt","kick","vkick")),
    "kicker"=>(constructor=:CorrectorSpec,attributes=("l","tilt","hkick","vkick")),
    "rfcavity"=>(constructor=:RFCavitySpec,attributes=("l","tilt","volt","freq","lag","harmon")),
    "crabcavity"=>(constructor=:CrabCavitySpec,attributes=("l","tilt","volt","freq","lag","harmon")),
    "translation"=>(constructor=:PatchSpec,attributes=("dx","dy","ds")),
    "xrotation"=>(constructor=:PatchSpec,attributes=("angle",)),
    "yrotation"=>(constructor=:PatchSpec,attributes=("angle",)),
    "srotation"=>(constructor=:PatchSpec,attributes=("angle",)),
    (family=>(constructor=:DriftSpec,attributes=("l",)) for family in
        ("monitor","hmonitor","vmonitor","instrument","placeholder","rcollimator","ecollimator","collimator"))...)

# The source-language species table, DERIVED (plan step 8, fix unit FX-CV, reviewer lead R1-3): the proton and
# the electron, and their antiparticles, from the reference presets (`_REFERENCE_SPECIES`, src/beam/reference.jl,
# which read src/constants: CODATA 2022), so a translated reference and `ReferenceParticle(:proton; E0)` are one
# particle; the muons and MAD-X's default ion from the language constants (`_MADX_CONSTANTS`, the one place
# those masses are written). Until then this table copied MAD-X 5.09.03's CODATA-2018 masses (proton
# 938.27208816 MeV, electron 0.51099895 MeV), 1.35e-9 from the constants, 13 times the beam-versus-cavity
# check's tolerance, and every translated cavity was refused on an Octopus `:proton` beam of its own energy.
# A translated lattice's rest energies (and so its derived strengths) moved by that 1.35e-9 relative.
const _MADX_SPECIES = let p = _REFERENCE_SPECIES.proton, e = _REFERENCE_SPECIES.electron
    Dict("proton"=>(charge=p.charge,mass=p.mc2),
         "antiproton"=>(charge=-p.charge,mass=p.mc2),
         "electron"=>(charge=e.charge,mass=e.mc2),
         "positron"=>(charge=-e.charge,mass=e.mc2),
         "negmuon"=>(charge=-1.0,mass=_MADX_CONSTANTS["mumass"]*1e9),
         "posmuon"=>(charge=1.0,mass=_MADX_CONSTANTS["mumass"]*1e9),
         "ion"=>(charge=1.0,mass=_MADX_CONSTANTS["nmass"]*1e9))
end

const _MADX_BEAM_ENERGY_ATTRIBUTES = ("energy","pc","gamma","beta","brho")
const _MADX_BEAM_ENSEMBLE_ATTRIBUTES = ("bunched","ex","exn","ey","eyn","et","sigt","sige",
    "kbunch","npart","bcurrent","freq0","circ","dtbyds","deltap","alfa","u0","qs","arad","pdamp","n1min")

function _madx_update_beam!(p::_MADXProgram,attrs::Dict{String,_MADXBinding},loc)
    # MAD-X update_beam evaluates each command immediately, then stores a
    # consistent numeric beam. Keeping only its source expressions would
    # make an old ENERGY override a later PC and would invent live ramps.
    haskey(attrs,"sequence") && _madx_error(attrs["sequence"].location,
        "sequence-qualified BEAM is not implemented; one global reference cannot represent several sequence-associated beams")
    for (key,binding) in attrs
        key in ("particle","mass","charge","bv","radiate",_MADX_BEAM_ENERGY_ATTRIBUTES...,_MADX_BEAM_ENSEMBLE_ATTRIBUTES...) ||
            _madx_error(binding.location,"unsupported BEAM attribute $(key)")
    end
    current = isempty(p.beam) ? ReferenceParticle(;charge=1.0,mc2=_MADX_SPECIES["positron"].mass,E0=1e9) : _madx_reference(p)
    number(key,default) = if haskey(attrs,key)
        # These are closure-local temporaries, not the outer particle
        # binding `b` reassigned below (which would introduce Core.Box).
        local numeric_binding=attrs[key]
        local numeric_value=_madx_value(p,numeric_binding.expression,numeric_binding.location)
        numeric_value isa Real && isfinite(numeric_value) || _madx_error(numeric_binding.location,"BEAM $(key) must be a finite real value")
        Float64(numeric_value)
    else
        default
    end
    ignored=String[]
    species = isempty(p.beam) ? "positron" : String(p.beam["particle"].expression.value)
    mass,charge=current.mc2,current.charge
    if haskey(attrs,"particle")
        b=attrs["particle"]; particle=_madx_value(p,b.expression,b.location)
        particle isa String || _madx_error(b.location,"BEAM particle must be a name")
        species=lowercase(particle)
        if haskey(_MADX_SPECIES,species)
            preset=_MADX_SPECIES[species]; mass,charge=preset.mass,preset.charge
            if species=="ion"
                mass=number("mass",mass/1e9)*1e9
                charge=number("charge",current.charge)
            else
                append!(ignored,(key for key in ("mass","charge") if haskey(attrs,key)))
            end
        else
            haskey(attrs,"mass") && haskey(attrs,"charge") ||
                _madx_error(b.location,"unknown BEAM particle $(species); give explicit mass and charge")
            mass,charge=number("mass",0.0)*1e9,number("charge",0.0)
        end
    elseif haskey(attrs,"mass")
        species="default"
        mass,charge=number("mass",0.0)*1e9,number("charge",1.0)
    elseif species=="ion"
        charge=number("charge",charge)
    elseif haskey(attrs,"charge")
        push!(ignored,"charge")
    end
    # MAD-X treats zero MASS/CHARGE as "retain the previous value".
    if iszero(mass); mass=current.mc2; push!(ignored,"mass"); end
    if iszero(charge); charge=current.charge; push!(ignored,"charge"); end
    bv=number("bv",haskey(p.beam,"bv") ? p.beam["bv"].expression.value : 1.0)
    bv==1 || _madx_error(loc,"BEAM BV=$(bv) is not implemented; reverse-beam field signs may not be guessed")
    radiate=number("radiate",haskey(p.beam,"radiate") ? p.beam["radiate"].expression.value : 0.0)
    iszero(radiate) || _madx_error(loc,"radiative BEAM translation is not implemented; turn radiation off explicitly")
    supplied=[key for key in _MADX_BEAM_ENERGY_ATTRIBUTES if haskey(attrs,key)]
    key=isempty(supplied) ? "energy" : first(supplied)
    append!(ignored,Iterators.drop(supplied,1))
    energy=number(key,current.E0/1e9)
    reference = try
        if key=="energy"
            ReferenceParticle(;charge,mc2=mass,E0=energy*1e9)
        elseif key=="pc"
            ReferenceParticle(;charge,mc2=mass,p0c=energy*1e9)
        elseif key=="gamma"
            ReferenceParticle(;charge,mc2=mass,gamma0=energy)
        elseif key=="beta"
            0<energy<1 || _madx_error(loc,"BEAM beta must lie strictly between zero and one")
            ReferenceParticle(;charge,mc2=mass,gamma0=inv(sqrt(1-energy^2)))
        else
            ReferenceParticle(;charge,mc2=mass,brho=energy)
        end
    catch e
        e isa MADXTranslationError && rethrow()
        e isa ArgumentError || rethrow()
        _madx_error(loc,"invalid BEAM reference: $(sprint(showerror,e))")
    end
    for name in unique(ignored)
        _madx_diagnostic!(p,:info,:ignored_beam_attribute,"beam",attrs[name].location,
            "BEAM $(name) is ignored by MAD-X's particle/energy precedence or zero-value fallback")
    end
    ensemble=sort!([name for name in keys(attrs) if name in _MADX_BEAM_ENSEMBLE_ATTRIBUTES])
    isempty(ensemble) || _madx_diagnostic!(p,:warning,:untranslated_beam_attribute,"beam",loc,
        "BEAM ensemble settings are recognized but not translated into a lattice reference: $(join(ensemble,", "))")
    deferred=sort!([name for (name,b) in attrs if b.deferred])
    isempty(deferred) || _madx_diagnostic!(p,:info,:frozen_beam_reference,"beam",loc,
        "BEAM evaluates and snapshots its expressions when executed in MAD-X; native reference records that snapshot for $(join(deferred,", "))")
    empty!(p.beam)
    # All beam->reference attributes now read the same updated state.
    for (name,value) in (("particle",species),("mass",mass/1e9),("charge",charge),
        ("energy",reference.E0/1e9),("pc",reference.p0c/1e9),("gamma",reference.gamma0),
        ("beta",reference.beta0),("brho",reference.brho),("bv",bv),("radiate",radiate),
        ("__energy_key",String(reference.energy_key)),
        # the rest energy in eV as the reference holds it: `mass` is MAD-X's GeV (what `beam->mass` reads), and
        # GeV times 1e9 is not the eV value back in every last bit (EMASS_EV / 1e9 * 1e9 is one ulp off), so the
        # next BEAM reads the exact one and a species preset stays the Octopus constant (FX-CV, R1-3)
        ("__mc2_ev",reference.mc2))
        p.beam[name]=_MADXBinding(_MADXLiteral(value),false,loc)
    end
    return reference
end

function _madx_reference(p::_MADXProgram)
    loc = isempty(p.beam) ? MADXSourceLocation(isempty(p.sources) ? "<input>" : first(p.sources),1,1) : first(values(p.beam)).location
    isempty(p.beam) && _madx_error(loc,"BEAM is required; the reference particle is never inferred from a filename")
    value(key,default) = haskey(p.beam,key) ? _madx_value(p,p.beam[key].expression,p.beam[key].location) : default
    mass,charge=value("__mc2_ev",_MADX_SPECIES["positron"].mass),value("charge",1.0)
    key=Symbol(value("__energy_key","E0"))
    if key===:E0
        return ReferenceParticle(;charge,mc2=mass,E0=value("energy",0.0)*1e9)
    elseif key===:p0c
        return ReferenceParticle(;charge,mc2=mass,p0c=value("pc",0.0)*1e9)
    elseif key===:gamma0
        return ReferenceParticle(;charge,mc2=mass,gamma0=value("gamma",0.0))
    elseif key===:brho
        return ReferenceParticle(;charge,mc2=mass,brho=value("brho",0.0))
    end
    _madx_error(loc,"unsupported normalized BEAM energy key $(key)")
end

mutable struct _MADXConversion
    program::_MADXProgram
    root::Symbol
    variable_paths::Dict{String,Symbol}
    variable_values::Dict{Symbol,Float64}
    knob_definitions::Vector{Pair{Symbol,Any}}
    native_elements::Dict{String,ElementSpec}
    native_order::Vector{String}
    constructors::Dict{String,Symbol}
    length_expressions::Dict{String,Any}
    nst::Int
    order::Int
    reference::ReferenceParticle
    circumference::Float64
end

_madx_safe_name(s::String) = replace(replace(s,"_"=>"_u"),"."=>"_d")
function _madx_default_namespace(path::String)
    # Stable across processes, unlike Base.hash; no crypto/security meaning.
    h = UInt64(0xcbf29ce484222325)
    for b in codeunits(path); h = (h ⊻ UInt64(b))*UInt64(0x100000001b3); end
    return Symbol("madx_",string(h;base=16))
end
function _madx_native_call(op::Symbol, args...)
    if any(a->a isa AbstractKnobExpression,args)
        haskey(_KNOB_OPERATORS,op) || throw(ArgumentError("MAD-X conversion requires unsupported knob operator $(op)"))
        return KnobCall(op,AbstractKnobExpression[a isa AbstractKnobExpression ? a : KnobConst(Float64(a)) for a in args])
    end
    f = op==:+ ? (+) : op==:- ? (-) : op==:* ? (*) : op==:/ ? (/) : op==:^ ? (^) : _KNOB_OPERATORS[op][1]
    return f(args...)
end
function _madx_native_number(c,x)
    x isa KnobConst && return x.value
    x isa KnobRef && return c.variable_values[x.path]
    x isa KnobCall && return _KNOB_OPERATORS[x.op][1]((_madx_native_number(c,a) for a in x.args)...)
    return x
end
function _madx_zero_default(value,fallback)
    value isa AbstractKnobExpression || return iszero(value) ? fallback : value
    zero_weight=_madx_native_call(:-,1.0,_madx_native_call(:abs,_madx_native_call(:sign,value)))
    return _madx_native_call(:+,value,_madx_native_call(:*,zero_weight,fallback))
end
function _madx_negative_default(value,fallback)
    value isa AbstractKnobExpression || return value<0 ? fallback : value
    s=_madx_native_call(:sign,value)
    negative=_madx_native_call(:/,_madx_native_call(:-,_madx_native_call(:abs,s),s),2.0)
    return _madx_native_call(:+,_madx_native_call(:*,negative,fallback),
        _madx_native_call(:*,_madx_native_call(:-,1.0,negative),value))
end
function _madx_live_gap(gap)
    gap isa AbstractKnobExpression || return max(gap,0.0)
    # An identity on the valid domain, with an eagerly evaluated sqrt guard:
    # a retune that overlaps placements by more than export roundoff refuses
    # during knob resolution. The zero factor never changes a valid length.
    guard=_madx_native_call(:*,0.0,_madx_native_call(:sqrt,
        _madx_native_call(:+,gap,_MADX_POSITION_TOLERANCE)))
    return _madx_native_call(:+,_madx_native_call(:max,gap,0.0),guard)
end
function _madx_add_coefficient!(coefficients::Vector{Any},index,value)
    while length(coefficients)<index; push!(coefficients,0.0); end
    coefficients[index]=_madx_native_call(:+,coefficients[index],value)
    return coefficients
end

function _madx_native_variable!(c::_MADXConversion,name::String,loc,stack)
    p = c.program
    haskey(_MADX_CONSTANTS,name) && return Float64(_MADX_CONSTANTS[name])
    haskey(c.variable_paths,name) && return KnobRef(c.variable_paths[name])
    _madx_implicit_variable!(p,name,loc)
    name in stack && _madx_error(loc,"cyclic deferred definition: $(join(vcat(stack,name), " -> "))")
    binding = p.variables[name]
    value = _madx_native_expression!(c,binding.expression,binding.location,vcat(stack,name))
    value isa Union{Real,AbstractKnobExpression} || _madx_error(loc,"non-scalar variable $(name) cannot be a native knob")
    path = Symbol(string(c.root),".",_madx_safe_name(name))
    c.variable_paths[name]=path
    c.variable_values[path]=Float64(_madx_value(p,binding.expression,binding.location))
    push!(c.knob_definitions,path=>value)
    return KnobRef(path)
end

function _madx_native_expression!(c::_MADXConversion,x::_MADXExpression,loc,stack=String[])
    x isa _MADXLiteral && return x.value
    x isa _MADXUnresolved && throw(x.error)
    x isa _MADXName && return _madx_native_variable!(c,x.name,loc,stack)
    if x isa _MADXAttribute
        if x.element=="beam"
            # Beam fields are an immutable native reference in this stage.
            command="beam->"*x.attribute
            if !any(d->d.code==:frozen_beam_reference && d.command==command,c.program.diagnostics)
                _madx_diagnostic!(c.program,:warning,:frozen_beam_reference,command,loc,
                    "$(command) is resolved using the imported entrance reference; retranslate after changing the MAD-X beam/reference relationship")
            end
            return _madx_value(c.program,x,loc)
        end
        key = x.element*"->"*x.attribute
        key in stack && _madx_error(loc,"cyclic deferred attribute $(key)")
        haskey(c.program.elements,x.element) || _madx_error(loc,"undefined element $(x.element)")
        attrs = c.program.elements[x.element].attributes
        haskey(attrs,x.attribute) || return _madx_value(c.program,x,loc)
        b = attrs[x.attribute]
        return _madx_native_expression!(c,b.expression,b.location,vcat(stack,key))
    end
    op = x.operator
    op==:table && _madx_error(loc,"untranslated MAD-X computation TABLE($(only(x.arguments).value)) is required by this lattice")
    args = [_madx_native_expression!(c,a,loc,stack) for a in x.arguments]
    op == :array && return Tuple(args)
    # MAD-X sinc is unnormalised; the native knob operation is Julia's sinc.
    op == :sinc && return _madx_native_call(:sinc,_madx_native_call(:/,only(args),pi))
    if !haskey(_KNOB_OPERATORS,op)
        _madx_diagnostic!(c.program,:warning,:frozen_expression,string(op),loc,
            "$(op) is evaluated at translation because the native knob grammar cannot represent it")
        return _madx_value(c.program,x,loc)
    end
    return _madx_native_call(op,args...)
end
function _madx_attr!(c::_MADXConversion, d::_MADXElementDefinition, key::String, default=0.0)
    haskey(d.attributes,key) || return default
    b = d.attributes[key]
    value=_madx_value(c.program,b.expression,b.location)
    if key in ("knl","ksl")
        value isa Tuple && all(v->v isa Real && isfinite(v),value) || _madx_error(b.location,"$(key) must be an array of finite real strengths")
    else
        value isa Real && isfinite(value) || _madx_error(b.location,"$(key) must be a finite real value")
    end
    return _madx_native_expression!(c,b.expression,b.location)
end

function _madx_source_length(p::_MADXProgram,name::String)
    haskey(p.elements,name) || _madx_error(first(p.sources)=="" ? MADXSourceLocation("<input>",1,1) : MADXSourceLocation(first(p.sources),1,1),"undefined element $(name)")
    d = p.elements[name]
    L = haskey(d.attributes,"l") ? _madx_value(p,d.attributes["l"].expression,d.attributes["l"].location) : 0.0
    if d.family=="rbend" && p.rbarc
        a = haskey(d.attributes,"angle") ? _madx_value(p,d.attributes["angle"].expression,d.location) : 0.0
        L /= sinc(a/(2pi))
    end
    return L
end

function _madx_native_element!(c::_MADXConversion,name::String)
    haskey(c.native_elements,name) && return c.native_elements[name]
    p = c.program
    haskey(p.elements,name) || _madx_error(MADXSourceLocation(first(p.sources),1,1),"undefined element $(name)")
    d = p.elements[name]; f = d.family; table = _MADX_FAMILIES[f]
    for key in keys(d.attributes)
        key in table.attributes || _madx_error(d.attributes[key].location,"unsupported $(f) attribute $(key) on $(name)")
    end
    a(key,default=0.0) = _madx_attr!(c,d,key,default)
    L = a("l")
    _madx_native_number(c,L)>=0 || _madx_error(d.location,"negative element length on $(name)")
    args = Dict{Symbol,Any}(:name=>name)
    constructor = table.constructor
    if f=="marker"
        iszero(_madx_native_number(c,L)) || _madx_error(d.location,"a MARKER with nonzero length cannot be translated as an identity")
    elseif f in ("translation","xrotation","yrotation","srotation")
        args[:misalign_convention]=:madx
        if f=="translation"
            args[:dx]=a("dx"); args[:dy]=a("dy"); args[:dz]=a("ds")
            args[:t_offset]=_madx_native_call(:-,a("ds"))
        else
            args[f=="xrotation" ? :angle_x : f=="yrotation" ? :angle_y : :angle_s] = _madx_native_call(:-,a("angle"))
        end
    else
        args[:L]=L
        if f in ("quadrupole","sextupole","octupole","sbend","rbend")
            args[:nst]=c.nst; args[:integrator_order]=c.order
            args[:bend_model]=:drift_kick
            for key in ("e1","e2")
                haskey(d.attributes,key) && (args[Symbol(key)]=a(key))
            end
            if f in ("sbend","rbend")
                angle=a("angle")
                if f=="rbend" && p.rbarc
                    L=_madx_native_call(:/,L,_madx_native_call(:sinc,_madx_native_call(:/,angle,2pi)))
                    args[:L]=L
                end
                _madx_native_number(c,L)>0 || _madx_error(d.location,"zero-length bend translation is unsupported")
                curvature=_madx_native_call(:/,angle,L)
                args[:h]=curvature
                # Current PTC (unlike the historical 5.03.06 reference)
                # consumes K0 through SUMM_MULTIPOLES_AND_ERRORS. An exactly
                # zero K0 is its sentinel for the design angle/L field.
                args[:b0]=haskey(d.attributes,"k0") ? _madx_zero_default(a("k0"),curvature) : curvature
                if f=="rbend"
                    half=_madx_native_call(:/,angle,2.0)
                    args[:e1]=_madx_native_call(:+,get(args,:e1,0.0),half)
                    args[:e2]=_madx_native_call(:+,get(args,:e2,0.0),half)
                    constructor=:SBendSpec
                end
            end
            for (source,target) in (("fint",:fint1),("hgap",:hgap1),("hgap",:hgap2),("h1",:hface1),("h2",:hface2))
                haskey(d.attributes,source) && (args[target]=a(source))
            end
            if haskey(d.attributes,"fintx")
                fintx = a("fintx")
                args[:fint2]=_madx_negative_default(fintx,a("fint"))
                args[:kill_exi_fringe]=fintx isa AbstractKnobExpression ?
                    _madx_native_call(:-,1.0,_madx_native_call(:abs,_madx_native_call(:sign,fintx))) : iszero(fintx)
            elseif haskey(d.attributes,"fint")
                args[:fint2]=a("fint")
            end
            normal=Any[]; skew=Any[]
            for (source,coefficients) in (("knl",normal),("ksl",skew))
                if haskey(d.attributes,source)
                    iszero(_madx_native_number(c,L)) && _madx_error(d.location,"integrated $(source) on a zero-length thick magnet is unsupported")
                    # L can be replaced by the RBEND arc above. A generator
                    # capturing that reassigned local would box it.
                    for x in a(source)
                        push!(coefficients,_madx_native_call(:/,x,L))
                    end
                end
            end
            for (key,index,coefficients) in (("k1",2,normal),("k1s",2,skew),("k2",3,normal),("k2s",3,skew),("k3",4,normal),("k3s",4,skew),("k0s",1,skew))
                if haskey(d.attributes,key)
                    _madx_add_coefficient!(coefficients,index,a(key))
                end
            end
            f=="quadrupole" && haskey(d.attributes,"k0") && _madx_add_coefficient!(normal,1,a("k0"))
            isempty(normal) || (args[:kn]=Tuple(normal))
            isempty(skew) || (args[:ks]=Tuple(skew))
        elseif f=="multipole"
            iszero(_madx_native_number(c,L)) || _madx_error(d.location,"finite-length MAD-X MULTIPOLE is unsupported; specify a thick magnetic family")
            pop!(args,:L)
            for key in ("knl","ksl")
                coefficients=a(key,())
                if !isempty(coefficients) && (first(coefficients) isa AbstractKnobExpression || !iszero(first(coefficients)))
                    _madx_error(d.attributes[key].location,
                        "MULTIPOLE $(uppercase(key))[1] has PTC reference-orbit/dipole-geometry semantics that a native thin field kick does not represent; nonzero or live first coefficients are unsupported")
                end
                args[Symbol(key)]=coefficients
            end
        elseif f=="solenoid"
            args[:ks]=a("ks")
            haskey(d.attributes,"ksi") && !iszero(_madx_native_number(c,a("ksi"))) &&
                _madx_error(d.location,"integrated solenoid KSI translation is not implemented")
            for (source,target) in (("knl",:kn),("ksl",:kskew))
                if haskey(d.attributes,source)
                    iszero(_madx_native_number(c,L)) && _madx_error(d.location,"integrated multipoles on a zero-length solenoid are unsupported")
                    integrated_coefficients=Any[]
                    for x in a(source)
                        push!(integrated_coefficients,_madx_native_call(:/,x,L))
                    end
                    args[target]=Tuple(integrated_coefficients)
                end
            end
            args[:nst]=c.nst
            if c.order!=2 && any(key->haskey(args,key) && any(x->x isa AbstractKnobExpression || !iszero(_madx_native_number(c,x)),args[key]),(:kn,:kskew))
                _madx_error(d.location,"SolenoidSpec with multipoles has a fixed second-order map; integrator_order=4 cannot be honored")
            end
        elseif f in ("hkicker","vkicker","kicker")
            args[:hkick]=f=="hkicker" ? a("kick",a("hkick")) : a("hkick")
            args[:vkick]=f=="vkicker" ? a("kick",a("vkick")) : a("vkick")
            args[:nst]=c.nst; args[:integrator_order]=c.order
        elseif f in ("rfcavity","crabcavity")
            sourcefreq=a("freq"); harmonic=a("harmon")
            harmonicfreq=0.0
            if harmonic isa AbstractKnobExpression || !iszero(harmonic)
                c.circumference>0 || _madx_error(d.location,"harmonic cavity requires a positive selected-line circumference")
                harmonicfreq=_madx_native_call(:*,harmonic,c.reference.beta0*CLIGHT/c.circumference/1e6)
            end
            freq=_madx_zero_default(sourcefreq,harmonicfreq)
            iszero(_madx_native_number(c,freq)) && !iszero(_madx_native_number(c,a("volt"))) &&
                _madx_error(d.location,"active cavity $(name) needs FREQ or HARMON")
            args[:frequency]=_madx_native_call(:*,freq,1e6)
            args[:phase]=_madx_native_call(:*,a("lag"),-2pi)
            # The cavity's ONE reference input is gamma0 (hygiene batch, the
            # owner's decision of 2026-12-05); beta0 is derived at compile.
            args[:gamma0]=c.reference.gamma0
            # Default PTC NOCHARGE uses the positive rigidity normalization,
            # even for electron/antiproton BEAM; no extra beam charge factor.
            amplitude = _madx_native_call(:*,a("volt"),-1e6/c.reference.p0c)
            if freq isa AbstractKnobExpression || iszero(freq)
                amplitude=_madx_native_call(:*,amplitude,_madx_native_call(:abs,_madx_native_call(:sign,freq)))
                _madx_diagnostic!(p,:info,:frequency_domain,f,d.location,
                    "PTC cavity $(name) is inactive at zero resolved frequency; the native voltage factor remains zero there. Active source translation requires positive FREQ/HARMON")
            end
            if f=="rfcavity"
                args[:strength]=amplitude
            else
                # MAD-X's finite crab is an RF dipole FIELD density; its
                # source VOLT is not divided by L when PTC builds BN(1).
                args[:strengthX]=_madx_native_call(:*,amplitude,_madx_zero_default(L,1.0))
                args[:strengthY]=0.0
            end
            args[:nst]=c.nst; args[:integrator_order]=c.order
            args[:cavity_totalpath]=true
        elseif f!="drift"
            _madx_diagnostic!(p,:info,:field_free_element,f,d.location,
                "$(uppercase(f)) $(name) is represented by its field-free length; diagnostic/aperture workflows are not translated")
        end
    end
    if haskey(d.attributes,"tilt")
        if f=="crabcavity"
            _madx_diagnostic!(p,:warning,:ptc_inert_attribute,"tilt",d.attributes["tilt"].location,
                "MAD-X PTC 5.09.03 ignores CRABCAVITY.TILT on $(name); it is not applied as a native rotation")
        else
            args[:ref_tilt]=a("tilt")
        end
    end
    isdefined(@__MODULE__,constructor) || _madx_error(d.location,"native $(constructor) is not available")
    # Physics was resolved at definition time. Retain the immediate parent
    # without re-reading it after a possible later assignment.
    d.template === nothing || (args[:template] = d.template)
    spec = getfield(@__MODULE__,constructor)(;args...)
    c.native_elements[name]=spec
    c.constructors[name]=constructor
    c.length_expressions[name]=get(args,:L,0.0)
    push!(c.native_order,name)
    return spec
end

function _madx_flat_line(p::_MADXProgram,name::String,stack=String[])
    name in stack && _madx_error(MADXSourceLocation(first(p.sources),1,1),"cyclic LINE definition $(join(vcat(stack,name), " -> "))")
    # MAD-X has separate element and LINE namespaces. In a LINE expression,
    # a LINE wins over an element of the same label (HSR o06w_ffdet).
    if haskey(p.lines,name)
        return _madx_line_tokens(p,p.lines[name],vcat(stack,name))
    end
    haskey(p.elements,name) && return [name]
    _madx_error(MADXSourceLocation(first(p.sources),1,1),"undefined LINE or element $(name)")
end
function _madx_line_tokens(p,ts::Vector{_MADXToken},stack)
    isempty(ts) && return String[]
    if first(ts).text=="(" && last(ts).text==")"
        groups = _madx_split(ts[2:end-1],",")
        return reduce(vcat,(_madx_line_tokens(p,g,stack) for g in groups);init=String[])
    end
    negative = first(ts).text=="-"
    negative && (ts=ts[2:end])
    if length(ts)>=3 && ts[1].kind==:number && ts[2].text=="*"
        value = parse(Float64,ts[1].text)
        isinteger(value) && value>=0 || _madx_error(first(ts),"LINE repetition must be a nonnegative integer")
        part = repeat(_madx_line_tokens(p,ts[3:end],stack),Int(value))
    elseif length(ts)==1 && first(ts).kind==:identifier
        part = _madx_flat_line(p,first(ts).text,stack)
    elseif length(ts)>=2 && first(ts).text=="(" && last(ts).text==")"
        part = _madx_line_tokens(p,ts,stack)
    else
        _madx_error(first(ts),"unsupported LINE expression")
    end
    return negative ? reverse(part) : part
end

const _MADX_POSITION_TOLERANCE = 1e-8 # m: decimal export roundoff only
function _madx_sequence(c::_MADXConversion,name::String)
    p = c.program; seq = p.sequences[name]
    attrs = seq.attributes
    for k in keys(attrs)
        k in ("l","refer") || _madx_error(attrs[k].location,"unsupported SEQUENCE attribute $(k)")
    end
    refer = haskey(attrs,"refer") ? _madx_value(p,attrs["refer"].expression,seq.location) : "centre"
    refer in ("entry","centre","center","exit") || _madx_error(seq.location,"unsupported SEQUENCE REFER=$(refer)")
    factor = refer=="entry" ? 0.0 : refer=="exit" ? 1.0 : 0.5
    placed = Tuple{String,Any,Any,MADXSourceLocation,Int}[]
    anchors = Dict{String,Vector{Any}}()
    for (placement_index,(element,where,loc)) in enumerate(seq.placements)
        all(k->k in ("at","from"),keys(where)) || _madx_error(loc,"unsupported SEQUENCE placement attribute")
        haskey(where,"at") || _madx_error(loc,"SEQUENCE placement $(element) requires AT")
        b = where["at"]; at = _madx_native_expression!(c,b.expression,b.location)
        if haskey(where,"from")
            from = _madx_value(p,where["from"].expression,where["from"].location)
            haskey(anchors,from) && length(anchors[from])==1 || _madx_error(loc,"FROM $(from) must name one earlier unambiguous placement")
            at = _madx_native_call(:+,at,only(anchors[from]))
        end
        _madx_native_element!(c,element)
        L = c.length_expressions[element]
        entrance = _madx_native_call(:-,at,_madx_native_call(:*,factor,L))
        push!(placed,(element,entrance,L,loc,placement_index))
        push!(get!(anchors,element,Any[]),at)
    end
    # MAD-X expands a sequence by physical entrance; equal positions remain
    # stable so colocated marker/multipole order follows the source.
    sort!(placed;by=x->_madx_native_number(c,x[2]),alg=Base.Sort.MergeSort)
    # Exported decimal positions put a zero-length face a few picometres
    # after the following body's computed entrance. Those are one entrance,
    # and their source order matters to the field map. Group within the same
    # documented rounding tolerance before restoring their source order.
    firstidx=1
    while firstidx<=length(placed)
        lastidx=firstidx
        entrance=_madx_native_number(c,placed[firstidx][2])
        while lastidx<length(placed) && _madx_native_number(c,placed[lastidx+1][2])-entrance<=_MADX_POSITION_TOLERANCE
            lastidx+=1
        end
        sort!(view(placed,firstidx:lastidx);by=x->x[5],alg=Base.Sort.MergeSort)
        firstidx=lastidx+1
    end
    children = ElementSpec[]; previous = 0.0; driftindex=0
    for (element,entrance,L,loc,_) in placed
        gap = _madx_native_call(:-,entrance,previous)
        numericgap = _madx_native_number(c,gap)
        numericgap >= -_MADX_POSITION_TOLERANCE || _madx_error(loc,"overlapping element $(element): entrance precedes prior exit by $(-numericgap) m")
        if gap isa AbstractKnobExpression || numericgap>_MADX_POSITION_TOLERANCE
            driftindex+=1; push!(children,DriftSpec(L=_madx_live_gap(gap),name="__madx_gap_$(driftindex)"))
        end
        if numericgap<0
            _madx_diagnostic!(p,:info,:rounded_placement,"sequence",loc,"decimal placement gap $(numericgap) m rounded to zero (tolerance $(_MADX_POSITION_TOLERANCE) m)")
        end
        push!(children,c.native_elements[element])
        previous = _madx_native_call(:+,entrance,L)
    end
    haskey(attrs,"l") || _madx_error(seq.location,"SEQUENCE requires L")
    b = attrs["l"]; fullL = _madx_native_expression!(c,b.expression,b.location)
    gap = _madx_native_call(:-,fullL,previous)
    _madx_native_number(c,gap)>=-_MADX_POSITION_TOLERANCE || _madx_error(seq.location,"elements extend past declared SEQUENCE length")
    (gap isa AbstractKnobExpression || _madx_native_number(c,gap)>_MADX_POSITION_TOLERANCE) && push!(children,DriftSpec(L=_madx_live_gap(gap),name="__madx_gap_end"))
    return BeamLine(name,children)
end

function _madx_apply_range(p::_MADXProgram,names::Vector{String})
    isempty(p.selected_range) && return names
    parts = _madx_split(p.selected_range,"/")
    length(parts)==2 || _madx_error(first(p.selected_range),"USE RANGE needs start/end")
    function index(part)
        length(part) in (1,4) || _madx_error(first(part),"unsupported occurrence selector")
        name = part[1].text
        name=="#s" && return 1
        name=="#e" && return length(names)
        ordinal = length(part)==1 ? 1 : tryparse(Int,part[3].text)
        if length(part)==4
            part[2].text=="[" && part[4].text=="]" || _madx_error(first(part),"invalid occurrence selector")
        end
        hits = findall(==(name),names)
        ordinal!==nothing && 1<=ordinal<=length(hits) || _madx_error(first(part),"RANGE occurrence $(name) is absent")
        return hits[ordinal]
    end
    lo,hi=index(parts[1]),index(parts[2])
    lo<=hi || _madx_error(first(p.selected_range),"wrapping USE RANGE is not implemented")
    return names[lo:hi]
end

# Definitions are staged without touching the process-global knob registry.
# Only a fully parsed and converted lattice reaches this installation seam.
# Re-importing never silently rewires a live knob to another definition.
function _madx_install_knobs!(c::_MADXConversion)
    declared=Symbol[]
    lock(_KNOB_LOCK) do
        for (path,value) in c.knob_definitions
            _check_namespace_collision_locked(path)
            entry=get(_KNOB_TABLE,path,nothing)
            entry===nothing && continue
            expr=value isa AbstractKnobExpression ? value : nothing
            same=_toml_knob_same_definition(entry,(type=Float64,expr=expr,value=expr===nothing ? Float64(value) : nothing,unset=false))
            same || throw(ArgumentError("MAD-X knob $(path) already exists with another definition; use a fresh namespace or redefine it explicitly before translating"))
        end
        try
            for (path,value) in c.knob_definitions
                haskey(_KNOB_TABLE,path) && continue
                if value isa AbstractKnobExpression
                    _install_dependent_locked!(path,Float64,value)
                else
                    _install_independent_locked!(path,Float64,Float64(value))
                end
                push!(declared,path)
            end
        catch
            for path in reverse(declared); _forget_knob!(path); end
            rethrow()
        end
    end
    return declared
end

"""
    MADXTranslation

Result of [`translate_madx`](@ref). `machine` and `lattice` are native
Octopus records. `reference` is the BEAM command's reference particle, the
snapshot MAD-X takes when BEAM executes: an explicit export result for the
caller, who builds the beam on it (`Beam(...; reference = t.reference)`). A
lattice carries no reference (API migration stage 4C,
`docs/design/api_reference_and_task_interfaces.md`, ruling 16): `machine`
saves it as the design reference `data[:design_references][:NAME]`, `NAME`
the lattice's, so a written snapshot keeps the physics context (a design
snapshot, not a current beam reference). `diagnostics` reports every
recognized untranslated command with a source location. `sources` lists files actually read. `elements` maps
source labels to native specs; `variables` maps reachable source scalar names
to native knob paths under `knob_root`. `options` records the integration
settings actually assigned to the generated elements. `julia` is a complete
editable Julia script, also written when `output` was supplied.
"""
struct MADXTranslation
    machine::Machine
    lattice::Lattice
    reference::ReferenceParticle{Float64}
    diagnostics::Vector{MADXDiagnostic}
    sources::Vector{String}
    elements::Dict{String,ElementSpec}
    variables::Dict{String,Symbol}
    knob_root::Symbol
    options::NamedTuple
    julia::String
end
function Base.show(io::IO,t::MADXTranslation)
    commands=sort!(unique(d.command for d in t.diagnostics if d.code==:untranslated_command))
    print(io,"MADXTranslation(",repr(t.lattice.name),", ",length(t.lattice.line)," placements, ",length(t.sources),
          " source file(s), ",length(t.diagnostics)," diagnostic(s)")
    isempty(commands) || print(io,"; untranslated: ",join(commands,", "))
    print(io,")")
end

"""
    madx_translation_option_schema()

Structured options for [`translate_madx`](@ref), including each consumer and
invalid/inactive behavior. These options configure source conversion and the
native element construction, not a MAD-X subprocess.
"""
madx_translation_option_schema() = (
    output=ConfigurationOptionMeta(Union{Nothing,AbstractString},nothing,"Julia output path; nothing returns code without writing. A path naming an input source is refused.";category=:output,consumer=:madx_julia_writer),
    sequence=ConfigurationOptionMeta(Union{Nothing,AbstractString,Symbol},nothing,"Selected SEQUENCE/LINE; nothing uses the final USE or the sole sequence. Missing/ambiguous selection is refused.";category=:construction,consumer=:madx_lattice_selection),
    namespace=ConfigurationOptionMeta(Union{Nothing,AbstractString,Symbol},nothing,"Native knob root; nothing derives a stable root from the input path. Nonidentifier roots are refused.";category=:construction,consumer=:madx_knob_construction),
    nst=ConfigurationOptionMeta(Integer,8,"Positive integration slices assigned to each native thick element; inactive on field-free/thin elements. Nonpositive values are refused.";category=:numerics,consumer=:madx_native_elements),
    integrator_order=ConfigurationOptionMeta(Integer,2,"Native PTC-compatible splitting order, 2 or 4; inactive on field-free/thin elements and exact pure solenoids. A solenoid with multipoles has fixed order 2 and refuses order 4. Other orders are refused.";category=:numerics,consumer=:madx_native_elements))

function _madx_julia_value(x)
    x isa AbstractKnobExpression && return "@knob_expr("*string(x)*")"
    x isa AbstractTrackingMethod && return string(nameof(typeof(x)))*"()"
    x isa Symbol && return repr(x)
    x isa Tuple && return "("*join((_madx_julia_value(a) for a in x),", ")*(length(x)==1 ? "," : "")*")"
    return repr(x)
end

# Diagnostics and source labels belong to one comment line. Constructor
# strings use Julia's repr independently, preserving their original bytes.
_madx_julia_comment(text::AbstractString) = replace(text,
    '\n'=>' ', '\r'=>' ', '\u2028'=>' ', '\u2029'=>' ')

function _madx_emit_julia(c::_MADXConversion,lattice::Lattice)
    io = IOBuffer()
    println(io,"# Generated native Octopus lattice; review diagnostics below.")
    println(io,"# PTC model=1, time=false, exact=true; nst=$(c.nst), integrator_order=$(c.order).")
    println(io,"using Octopus\n")
    for d in c.program.diagnostics
        println(io,"# ",_madx_julia_comment(sprint(show,d)))
    end
    println(io)
    for (path,rhs) in c.knob_definitions
        println(io,"@knob ",path," = ",rhs isa AbstractKnobExpression ? string(rhs) : repr(rhs))
    end
    ref = c.reference
    energykey=ref.energy_key
    println(io,"\nreference = ReferenceParticle(charge=",repr(ref.charge),", mc2=",repr(ref.mc2),", ",energykey,"=",repr(getproperty(ref,energykey)),")")
    identifiers = IdDict{Any,String}()
    for (i,name) in enumerate(c.native_order)
        spec = c.native_elements[name]; id="element_$(i)"; identifiers[spec]=id
        # The friendly constructor for a bend would re-fold geometry; the
        # flexible native constructor prints the already canonical params.
        params = getfield(spec,:params)
        println(io,"\n# MAD-X ",_madx_julia_comment(name))
        println(io,id," = ElementSpec{",repr(kind(spec)),"}(; ",
            join((string(k)*"="*_madx_julia_value(params[k]) for k in sort!(collect(keys(params));by=string)),", "),")")
    end
    println(io,"\nplacements = [")
    for entry in line_entries(lattice.line)
        spec = getfield(entry,:spec)
        if haskey(identifiers,spec)
            println(io,"    ",identifiers[spec],",")
        else
            params = getfield(spec,:params)
            println(io,"    ElementSpec{",repr(kind(spec)),"}(; ",join((string(k)*"="*_madx_julia_value(params[k]) for k in sort!(collect(keys(params));by=string)),", "),"),")
        end
    end
    println(io,"]")
    println(io,"line = BeamLine(",repr(lattice.name),", placements)")
    roots = isempty(c.knob_definitions) ? "nothing" : repr(c.root)
    println(io,"lattice = Lattice(line; knob_root=",roots,")")
    println(io,"machine = Machine(lattice; data=Dict(:design_references => Dict{Symbol,Any}(",
            repr(Symbol(lattice.name))," => reference)))")
    println(io,"machine")
    return String(take!(io))
end

_madx_output_is_source(target,sources) = target in sources ||
    (isfile(target) && any(source->isfile(source) && samefile(target,source),sources))

"""
    translate_madx(path; output=nothing, sequence=nothing, namespace=nothing,
                   nst=8, integrator_order=2) -> MADXTranslation

Translate MAD-X source into a native Octopus lattice and an editable Julia
script. This is a standalone Julia parser: MAD-X, cpymad and Python are not
required. `=` snapshots a value immediately; `:=` retains a dependency.
Names are case insensitive. Supported construction includes inheritance,
nested/repeated/reflected LINEs, SEQUENCE placements, BEAM, USE, attribute
assignments and CALL/CHDIR with a virtual working directory.

MATCH blocks and macros are never executed. TWISS, SURVEY, SAVEBETA and known
presentation commands are recognized and source-located in `diagnostics` and
generated comments. Supplied pre-match values are retained. MAD-X's implicit
zero for an ordinary undefined scalar is reported and kept as an independent
input. Missing outputs of skipped computations, unknown commands and unsupported physics attributes throw
`MADXTranslationError`; they are not dropped. A present `output` writes native
Julia, not TOML. The script exposes `reference`, `lattice` and `machine` and
returns the Machine as its last expression. Input sources cannot be
overwritten. The BEAM reference is the result's `reference` and the machine's
saved design reference `data[:design_references][:NAME]`; the lattice carries
none (API migration stage 4C).

A user-defined parent supplies the element's `template` label in canonical
lowercase. A chain keeps its immediate parent. Built-in families have no
label. Resolved parameters and deferred expressions remain independent of
this provenance.

The physics reference is MAD-X PTC model=1, exact=true, time=false, default
NOCHARGE (source normalized magnetic fields and cavity voltage are not
multiplied by beam charge again). `nst` and `integrator_order` reach native
thick constructors. Radiation, reverse-beam BV and unsupported fringe/RF
attributes are refused. Translation does not claim physical agreement before
the PTC validation campaign's tolerances pass. Decimal exported placement
overlaps up to 1e-8 m are rounded to zero and reported.

See `madx_translation_option_schema()`, `docs/design/madx_translation.md` and
the finite-length map and field-convention theory notes.
"""
function translate_madx(path::AbstractString;output=nothing,sequence=nothing,namespace=nothing,nst::Integer=8,integrator_order::Integer=2)
    !(nst isa Bool) && nst>0 || throw(ArgumentError("translate_madx nst must be a positive integer"))
    !(integrator_order isa Bool) && integrator_order in (2,4) || throw(ArgumentError("translate_madx integrator_order must be 2 or 4"))
    input = abspath(path)
    isfile(input) || throw(ArgumentError("MAD-X input file does not exist: $(input)"))
    p = _MADXProgram(dirname(input))
    _madx_read!(p,input,MADXSourceLocation(input,1,1))
    p.matching && _madx_error(MADXSourceLocation(input,1,1),"unterminated MATCH block")
    isempty(p.active_sequence) || _madx_error(MADXSourceLocation(input,1,1),"unterminated SEQUENCE")
    if output!==nothing
        output isa AbstractString || throw(ArgumentError("translate_madx output must be a path or nothing"))
        target=abspath(output)
        _madx_output_is_source(target,p.sources) && throw(ArgumentError("MAD-X output cannot overwrite an input source"))
    end
    selected = sequence===nothing ? p.selection : lowercase(string(sequence))
    if isempty(selected)
        length(p.sequence_order)==1 || _madx_error(MADXSourceLocation(input,1,1),"select one lattice with sequence= or USE; defined $(join(p.sequence_order,", "))")
        selected=only(p.sequence_order)
    end
    haskey(p.sequences,selected) || haskey(p.lines,selected) || _madx_error(MADXSourceLocation(input,1,1),"undefined selected lattice $(selected)")
    sequence!==nothing && sequence!=p.selection && empty!(p.selected_range)
    root = namespace===nothing ? _madx_default_namespace(realpath(input)) : Symbol(namespace)
    # This bounded identifier check concerns a Julia API option, never MAD-X
    # source. Base.isidentifier alone also accepts keywords such as `while`.
    validroot=occursin(r"^[A-Za-z_][A-Za-z_0-9]*$",string(root)) &&
        Meta.parse(string(root);raise=false)===root && !haskey(_KNOB_NAMED_CONSTANTS,root)
    validroot || throw(ArgumentError("translate_madx namespace must be one nonreserved Julia identifier"))
    reference = _madx_reference(p)
    circumference = if haskey(p.sequences,selected)
        seq=p.sequences[selected]
        haskey(seq.attributes,"l") ? Float64(_madx_value(p,seq.attributes["l"].expression,seq.location)) : 0.0
    else
        sum(_madx_source_length(p,name) for name in _madx_flat_line(p,selected))
    end
    c = _MADXConversion(p,root,Dict(),Dict(),Pair{Symbol,Any}[],Dict(),String[],Dict(),Dict(),Int(nst),Int(integrator_order),reference,circumference)
    line = if haskey(p.sequences,selected)
        isempty(p.selected_range) || _madx_error(first(p.selected_range),"USE RANGE on SEQUENCE is not implemented")
        _madx_sequence(c,selected)
    else
        names = _madx_apply_range(p,_madx_flat_line(p,selected))
        BeamLine(selected,[_madx_native_element!(c,name) for name in names])
    end
    roots = isempty(c.knob_definitions) ? nothing : root
    declared=_madx_install_knobs!(c)
    try
        # The BEAM reference is an explicit export result and the machine's saved
        # design reference; a lattice carries none (API migration stage 4C, ruling 16).
        lattice = Lattice(line;knob_root=roots)
        machine = Machine(lattice;data=Dict(:design_references=>Dict{Symbol,Any}(Symbol(lattice.name)=>reference)))
        julia = _madx_emit_julia(c,lattice)
        result = MADXTranslation(machine,lattice,reference,copy(p.diagnostics),copy(p.sources),c.native_elements,c.variable_paths,root,
            (nst=Int(nst),integrator_order=Int(integrator_order),sequence=selected,namespace=root,
             ptc_reference=(version="5.09.03",model=1,time=false,exact=true,nocharge=true,totalpath=0)),julia)
        output!==nothing && write_madx_julia(output,result)
        return result
    catch
        for path in reverse(declared); _forget_knob!(path); end
        rethrow()
    end
end

"""
    write_madx_julia(path, translation::MADXTranslation)

Write the complete editable native Julia code returned by `translate_madx`.
Returns `path`. Source inputs are protected against overwriting. Translation
diagnostics remain in generated comments and the translation result.
"""
function write_madx_julia(path::AbstractString,result::MADXTranslation)
    target=abspath(path)
    _madx_output_is_source(target,result.sources) &&
        throw(ArgumentError("MAD-X output cannot overwrite an input source"))
    open(target,"w") do io; write(io,result.julia); end
    return path
end

function _madx_translation_metadata_errors()
    errors=String[]
    for (key,meta) in pairs(madx_translation_option_schema())
        meta.consumer===:unspecified && push!(errors,"MAD-X $(key) has no consumer")
        isempty(strip(meta.meaning)) && push!(errors,"MAD-X $(key) has no meaning")
        meta.default isa meta.option_type || push!(errors,"MAD-X $(key) default has the wrong type")
    end
    return errors
end

function _madx_translation_effectiveness()
    errors=String[]; probes=Set{Symbol}(); declared=Symbol[]
    try
        mktempdir() do dir
            input=joinpath(dir,"input.madx")
            write(input,"beam,energy=3; k=.3; q:quadrupole,l=.4,k1:=k; ring:line=(q); other:line=(q,q); use,sequence=ring;")
            base=translate_madx(input)
            append!(declared,values(base.variables))
            defaults=madx_translation_option_schema()
            base.options.nst==defaults.nst.default || push!(errors,"MAD-X declared nst default disagrees with actual conversion")
            base.options.integrator_order==defaults.integrator_order.default || push!(errors,"MAD-X declared order default disagrees with actual conversion")
            base.options.sequence=="ring" || push!(errors,"MAD-X final USE did not select the lattice")
            base.knob_root==_madx_default_namespace(realpath(input)) || push!(errors,"MAD-X default namespace was ignored")
            length(readdir(dir))==1 || push!(errors,"MAD-X output=nothing wrote a file")
            namespace=Symbol(string(base.knob_root),"_alternate")
            output=joinpath(dir,"native.jl")
            alternate=translate_madx(input;sequence=:other,namespace,nst=3,integrator_order=4,output)
            append!(declared,values(alternate.variables))
            length(alternate.lattice.line)==2 && alternate.lattice.name=="other" || push!(errors,"MAD-X explicit sequence did not reach selection")
            push!(probes,:sequence)
            alternate.knob_root==namespace && all(path->startswith(string(path),string(namespace)*"."),values(alternate.variables)) || push!(errors,"MAD-X namespace did not reach stored knob expressions")
            set_knob!(alternate.variables["k"],0.8)
            compile_runtime(base.elements["q"]).kn[2]==0.3 && compile_runtime(alternate.elements["q"]).kn[2]==0.8 ||
                push!(errors,"MAD-X alternate namespace did not isolate the field at its compiled consumer")
            push!(probes,:namespace)
            runtime2=compile_runtime(base.elements["q"])
            runtime4=compile_runtime(alternate.elements["q"])
            runtime2.nst==defaults.nst.default && runtime4.nst==3 || push!(errors,"MAD-X nst did not reach compiled magnetic runtime")
            push!(probes,:nst)
            typeof(runtime2).parameters[4]==defaults.integrator_order.default && typeof(runtime4).parameters[4]==4 || push!(errors,"MAD-X integrator_order did not reach compiled runtime specialization")
            push!(probes,:integrator_order)
            isfile(output) && read(output,String)==alternate.julia && occursin("ElementSpec{",read(output,String)) || push!(errors,"MAD-X output did not publish native Julia")
            push!(probes,:output)
        end
    catch e
        push!(errors,sprint(showerror,e))
    finally
        for path in reverse(declared); _forget_knob!(path); end
    end
    expected=Set(keys(madx_translation_option_schema()))
    probes==expected || push!(errors,"MAD-X option/probe coverage disagrees: $(setdiff(expected,probes))")
    return ContractResult(isempty(errors),isempty(errors) ?
        "MAD-X translation options reached source selection, native knob construction, compiled integration and Julia output." : join(errors,"; ");
        metrics=Dict{Symbol,Any}(:checked=>length(probes),:errors=>errors))
end
