# Stage 4B-0, the run-time census (OCTOPUS_EXTRACT_PRELUDE for test/run_extracted_testsets.jl; nothing in src/
# changes). It records, at the call sites the suite reaches:
#  * every call of `_beam_params` (the one funnel of every count-taking and bounded Beam constructor): the
#    coordinate type, which of charge/mc2/E0/npart/reference were given and their types, whether a complete
#    flat triple is accepted by `ReferenceParticle`, a partial flat set, and whether a flat input or `npart`
#    rounds differently through Float64 (`T(Float64(x)) != T(x)`, the record's two roundings);
#  * every positional `Beam{...}(params, rep)` call (the two-argument method, redefined with its one-line body
#    plus the log) and every four-argument `Beam{...}(params, rep, reference, npart_given)` call from outside
#    src/beam/Beam.jl;
#  * every `.params` read of a `Beam` (`Base.getproperty` defined for `Beam`, which has none: field reads
#    otherwise compile to `getfield`), keyed by its call site.
# `_beam_params` is wrapped by a MORE SPECIFIC method (`T <: AbstractFloat`) that logs and `invoke`s the
# unchanged general one, so no body is copied. Counts per (category, detail, site) are written at exit to
# ENV["OCTOPUS_CENSUS_OUT"]. A positive control at the end exercises each category and resets the counters.
using Octopus
const _CENSUS = Dict{String,Int}()
const _CENSUS_LOCK = ReentrantLock()
_census!(key) = lock(() -> (_CENSUS[key] = get(_CENSUS, key, 0) + 1), _CENSUS_LOCK)
function _census_site(skip::Tuple)
    for fr in stacktrace()
        f = string(fr.file)
        (occursin("census_prelude", f) || startswith(f, ".") || occursin("/base/", f) || occursin("Base.jl", f) ||
         f == "none" || any(s -> occursin(s, f), skip)) && continue
        return string(replace(f, r"^.*?/(test|src|validation|examples)/" => s"\1/"), ":", fr.line)
    end
    return "unknown"
end
_census_rounds(T, x) = x isa Real && !(x isa Bool) ? (T(Float64(x)) != T(x)) : missing
@eval Octopus function _beam_params(::Type{T}, N::Int; kwargs...) where {T<:AbstractFloat}
    kw = Dict{Symbol,Any}(kwargs)
    site = Main._census_site(("src/beam/Beam.jl",))
    flat = [k for k in (:charge, :mc2, :E0) if haskey(kw, k)]
    ref = haskey(kw, :reference) && kw[:reference] !== nothing
    cat = ref ? "reference" : length(flat) == 3 ? "flat-complete" : isempty(flat) ? "flat-none" : "flat-PARTIAL"
    types = join(("$(k)::$(typeof(kw[k]))" for k in (:charge, :mc2, :E0, :npart) if haskey(kw, k)), ",")
    accepted = cat == "flat-complete" ? (try
            ReferenceParticle(; charge=Float64(kw[:charge]), mc2=Float64(kw[:mc2]), E0=Float64(kw[:E0])); "accepted"
        catch e
            "REFUSED:" * first(sprint(showerror, e), 90)
        end) : "-"
    rounds = [string(k) for k in (:charge, :mc2, :E0, :npart) if haskey(kw, k) && coalesce(Main._census_rounds(T, kw[k]), false)]
    Main._census!("beam_params | T=$(T) | $(cat) | $(isempty(flat) ? "-" : join(flat, "+")) | $(types) | $(accepted) | two-roundings-differ=$(isempty(rounds) ? "none" : join(rounds, "+")) | $(site)")
    return invoke(_beam_params, Tuple{Type,Int}, T, N; kwargs...)
end
@eval Octopus Beam{BTAG,BPAR,REP}(params::BPAR, rep::REP) where {BTAG,BPAR,REP} =
    (Main._census!("positional-2 | $(BTAG) | $(Main._census_site(("src/beam/Beam.jl",)))"); Beam{BTAG,BPAR,REP}(params, rep, nothing, true))
@eval Octopus function Beam{BTAG,BPAR,REP}(params::BPAR, rep::REP, reference, npart_given::Bool) where {BTAG,BPAR,REP}
    site = Main._census_site(())
    occursin("src/beam/Beam.jl", site) || Main._census!("positional-4 | $(BTAG) | $(site)")
    return Beam{BTAG,BPAR,REP}(params, rep, reference, npart_given, length(rep))
end
function Base.getproperty(b::Octopus.Beam, s::Symbol)
    s === :params && _census!("params-read | $(_census_site(()))")
    return getfield(b, s)
end
atexit() do
    out = get(ENV, "OCTOPUS_CENSUS_OUT", "")
    isempty(out) && return
    open(out, "w") do io
        for (k, v) in sort!(collect(_CENSUS); by=first)
            println(io, v, " | ", k)
        end
    end
end
# Positive control: each category registers, then the counters are reset.
let b = Beam(8, CPUThreadsBackend; charge=1.0, mc2=Octopus.PMASS_EV, E0=275.0e9, npart=1.0e10)
    Beam(8, CPUThreadsBackend; charge=1.0, E0=275.0e9)
    Beam{CPUThreadsBackend,typeof(b.params),typeof(b.rep)}(b.params, b.rep)
    hits = (any(k -> occursin("flat-complete", k) && occursin("accepted", k), keys(_CENSUS)),
            any(k -> occursin("flat-PARTIAL", k), keys(_CENSUS)), any(k -> startswith(k, "positional-2"), keys(_CENSUS)),
            any(k -> startswith(k, "params-read"), keys(_CENSUS)))
    println("CENSUS POSITIVE CONTROL: ", all(hits) ? "ok" : "FAILED", " ", hits, " keys=", length(_CENSUS))
    empty!(_CENSUS)
end
