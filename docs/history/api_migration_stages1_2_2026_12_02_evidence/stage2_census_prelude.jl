# Dynamic census prelude (stage 2 Part A): log every keyword-form Lattice construction with the
# record name, the line's name and the first suite frame, by redefining the method with its
# unchanged body plus one logging line. Scratch only; never loaded outside this census.
using ForwardDiff
const _LATTICE_LOG = Tuple{String,String,String}[]
@eval Octopus begin
function Lattice(name::AbstractString; line, reference::Union{Nothing,ReferenceParticle}=nothing,
                 knob_root=nothing, eltype::Type=Float64)
    let frames = stacktrace(), site = "?"
        for fr in frames
            f = string(fr.file)
            if occursin(".jl[", f) || occursin("/test/", f) || occursin("/examples/", f) || occursin("/validation/", f)
                site = string(f, ":", fr.line); break
            end
        end
        if !occursin("/src/", site)
            push!(Main._LATTICE_LOG, (String(name), line isa ElementSpec{:line} ? line_name(line) : "<not a line>", site))
        end
    end
    if !(line isa ElementSpec{:line})
        what = line isa ElementSpec ? "a bare ElementSpec{$(repr(kind(line)))}" :
               line isa Tuple ? "a Tuple of $(length(line)) element(s)" :
               line isa AbstractVector ? "a Vector of $(length(line)) element(s)" :
               "a value of type $(typeof(line))"
        throw(ArgumentError(
            "Lattice($(repr(String(name)))): `line` must be an ElementSpec{:line} built by " *
            "BeamLine; got $(what). Wrap the elements in a line first: " *
            "BeamLine($(repr(String(name))), element1, element2, ...)"))
    end
    (eltype isa Type && eltype <: Number) || throw(ArgumentError(
        "Lattice($(repr(String(name)))): `eltype` must be a Number type such as Float64 or " *
        "Float32, the numeric type every element of the lattice must share; got " *
        "$(repr(eltype))"))
    isconcretetype(eltype) || throw(ArgumentError(
        "Lattice($(repr(String(name)))): `eltype` must be a concrete Number type such as " *
        "Float64 or Float32; got $(repr(eltype)) (" *
        (isabstracttype(eltype) ? "abstract" : "not a concrete type") *
        ": every element must share ONE type)"))
    roots = _lattice_knob_roots(knob_root)
    _lattice_check_eltype(line, eltype)
    _lattice_check_knob_roots(line, roots)
    _lattice_check_reference_knob_roots(reference, roots)
    return Lattice(String(name), line, reference, roots, eltype)
end
end
atexit() do
    open("/tmp/claude-320114/api_migration/stage2_census_raw.tsv", "w") do io
        for (n, l, s) in _LATTICE_LOG
            println(io, n, "\t", l, "\t", s)
        end
    end
end
println("census prelude loaded")
