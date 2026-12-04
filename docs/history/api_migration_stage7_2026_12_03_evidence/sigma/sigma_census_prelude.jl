# API migration stage 7 (ruling 47): the RUN-TIME part of the per-site `sigma` round-trip table, an
# OCTOPUS_EXTRACT_PRELUDE for test/run_extracted_testsets.jl (nothing in src/ changes). The static part
# (`sigma_roundtrip.jl`) values a site from its literals; a site whose `sigma` or `beta` is a variable, or
# whose beta is an optics point's, is valued here from the call itself: `Beam`'s `_beam_normalization(sigma,
# emit, T)` receives the RAW `sigma` keyword and `_tuple_typed(beta, 3, T; keyword = :beta)` the raw `beta`
# (the optics point's `twiss.beta` included) just before it, in the same constructor call, so the pair is
# logged as (site, T, beta, sigma) and the round trip is computed offline by the static script's merge mode.
# Both hooks are MORE SPECIFIC methods (`T <: AbstractFloat`) that log and `invoke` the unchanged general ones:
# no body is copied. Records are written at exit to ENV["OCTOPUS_SIGMA_CENSUS_OUT"] (TSV: site, T, beta,
# sigma, emit_given). A positive control exercises the hook and resets the records.
using Octopus, Test
const _SIG = Vector{String}()
const _SIG_LOCK = ReentrantLock()
const _SIG_LASTBETA = Dict{Int,Any}()
function _sig_site()
    for fr in stacktrace()
        f = string(fr.file)
        (occursin("sigma_census_prelude", f) || occursin("/src/", f) || occursin("/base/", f) || occursin("Base.jl", f) ||
         startswith(f, ".") || f == "none" || occursin("/share/julia/", f)) && continue
        return string(replace(f, r"^.*?/(test|validation|profiling|examples)/" => s"\1/"), ":", fr.line)
    end
    return "unknown"
end
_sig_record!(line) = lock(() -> push!(_SIG, line), _SIG_LOCK)
@eval Octopus function _tuple_typed(values, n::Int, ::Type{T}; keyword=nothing) where {T<:AbstractFloat}
    keyword === :beta && (Main._SIG_LASTBETA[Threads.threadid()] = values)
    return invoke(_tuple_typed, Tuple{Any,Int,Type}, values, n, T; keyword)
end
@eval Octopus function _beam_normalization(sigma, emit, ::Type{T}) where {T<:AbstractFloat}
    if sigma !== nothing
        beta = get(Main._SIG_LASTBETA, Threads.threadid(), nothing)
        Main._sig_record!(join((Main._sig_site(), string(T), repr(beta), repr(sigma), repr(emit)), '\t'))
    end
    return invoke(_beam_normalization, Tuple{Any,Any,Type}, sigma, emit, T)
end
# The radiation element's size path (`LumpedRadSpec{T}(; ...)`, radiation.jl): every tuple goes through
# `_fixed_tuple(values, n, T; who, keyword)`, `beta` (the optics point's included) before `sigma`, so the same
# pair is logged there; the hook is a more specific method (`T <: AbstractFloat`) that `invoke`s the general one.
const _SIG_LASTBETA_RAD = Dict{Int,Any}()
@eval Octopus function _fixed_tuple(values, n::Int, ::Type{T}; who=nothing, keyword=nothing) where {T<:AbstractFloat}
    keyword === :beta && (Main._SIG_LASTBETA_RAD[Threads.threadid()] = values)
    if keyword === :sigma
        beta = get(Main._SIG_LASTBETA_RAD, Threads.threadid(), nothing)
        Main._sig_record!(join((Main._sig_site(), string(T), repr(beta), repr(values), "nothing (LumpedRadSpec)"), '\t'))
    end
    return invoke(_fixed_tuple, Tuple{Any,Int,Type}, values, n, T; who, keyword)
end
atexit() do
    out = get(ENV, "OCTOPUS_SIGMA_CENSUS_OUT", "")
    isempty(out) && return
    open(out, "w") do io
        println(io, join(("site", "T", "beta", "sigma", "emit_given"), '\t'))
        foreach(l -> println(io, l), _SIG)
    end
end
# Positive control: a sigma beam with an explicit beta, one with an optics point, one on the unit default, and a
# radiation element with an optics point.
let
    Octopus._silence_deprecations() do
        Beam(8, CPUThreadsBackend; beta=(0.5, 0.25, 2.0), sigma=(1.0e-4, 2.0e-5, 1.0e-2))
        Beam(8, CPUThreadsBackend; optics=LinearOptics(; beta=(0.8, 0.072, 90.0)), sigma=(9.5e-5, 8.5e-6, 6.0e-2))
        Beam(8, CPUThreadsBackend, Float32; sigma=(1.0e-4, 2.0e-5, 1.0e-2))
    end
    LumpedRadSpec(; damping_turns=(4000.0, 4000.0, 2000.0), optics=LinearOptics(; beta=(0.8, 0.072, 90.0)), sigma=(1.0e-4, 1.0e-5, 1.0e-2), rng_id=1)
    ok = length(_SIG) == 4 && occursin("(0.5, 0.25, 2.0)", _SIG[1]) && occursin("(0.8, 0.072, 90.0)", _SIG[2]) &&
         occursin("Float32", _SIG[3]) && occursin("(1.0f0, 1.0f0, 1.0f0)", _SIG[3]) &&
         occursin("LumpedRadSpec", _SIG[4]) && occursin("(0.8, 0.072, 90.0)", _SIG[4]) && occursin("(0.0001, 1.0e-5, 0.01)", _SIG[4])
    println("SIGMA-CENSUS POSITIVE CONTROL: ", ok ? "ok" : "FAILED", " records=", length(_SIG))
    ok || foreach(println, _SIG)
    empty!(_SIG)
end
