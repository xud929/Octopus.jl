# Unit F3 of the rounding simplification batch's third session (2026-12-12): lead RV-6, the widening through T
# (`_cross_backend_in_precision(spec, BigFloat)`, `_widen_through`) re-read on the spec it builds.
#   (1) every spec instance of `_rounding_instances(T)`, both precisions: the widened spec walked to every float at any
#       depth (a struct's fields included), each one T cannot represent reported, the fields a type declares read in
#       Float64 by the arm's compile (`_widening_kept_fields`, when the tree has it) skipped and listed;
#   (2) every value the widening's recursion hands its fallback `x -> x`: the type and whether it holds a float;
#   (3) RV's three cases outside the set (a crab cavity with SpectralNoise on phase and strength, an RF cavity with
#       SpectralNoise on strength, a quadrupole with k1 the knob expression 0.3 * 4), built in Float32: the widened
#       spec's walk, the compiled reference's tables against the arm's widened, the knob quadrupole's compiled
#       reference against its literal twin (k1 = 1.2);
#   (4) why the SpectralNoise's synthesis inputs are not rounded through T: the arm's Float32 table synthesised from
#       sigma and band as given against from sigma and band rounded through Float32 first.
# Run from the repository root: numactl --cpunodebind=1 --membind=1 jl-F3 --project=. --threads=4 <this file>
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)), threads $(Threads.nthreads()), ",
        "pinning: numactl --cpunodebind=1 --membind=1")

const KEPT = isdefined(O, :_widening_kept_fields) ? O._widening_kept_fields : (x -> ())
const OPAQUE = Union{Module,Function,DataType,UnionAll,Symbol,AbstractString,Task,IO,Type}

# Every float of `x` at any depth that `T` cannot represent: (path, type, value).
function narrow_leaves!(acc, x, path, ::Type{T}, kept, depth=0) where {T}
    depth > 24 && (push!(acc, (path, "DEPTH", NaN)); return acc)
    if x isa AbstractFloat
        (isfinite(x) && T(x) != x) && push!(acc, (path, string(typeof(x)), Float64(x)))
    elseif x isa Complex
        narrow_leaves!(acc, real(x), path * ".re", T, kept, depth + 1)
        narrow_leaves!(acc, imag(x), path * ".im", T, kept, depth + 1)
    elseif x isa O.ElementSpec
        for (k, v) in getfield(x, :params)
            narrow_leaves!(acc, v, path * "." * string(k), T, kept, depth + 1)
        end
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        for (i, v) in pairs(x)
            narrow_leaves!(acc, v, path * "[$(i)]", T, kept, depth + 1)
        end
    elseif x isa AbstractDict
        for (k, v) in x
            narrow_leaves!(acc, v, path * "[$(repr(k))]", T, kept, depth + 1)
        end
    elseif x isa OPAQUE || x isa Number || x === nothing
    elseif isstructtype(typeof(x))
        skip = KEPT(x)
        isempty(skip) || push!(kept, "$(nameof(typeof(x))) at $(path): $(skip)")
        for f in fieldnames(typeof(x))
            f in skip && continue
            isdefined(x, f) && narrow_leaves!(acc, getfield(x, f), path * "." * string(f), T, kept, depth + 1)
        end
    end
    return acc
end
function has_float(x, depth=0)
    depth > 24 && return true
    x isa AbstractFloat && return true
    x isa Complex && return true
    x isa O.ElementSpec && return any(v -> has_float(v, depth + 1), values(getfield(x, :params)))
    x isa Union{Tuple,NamedTuple,AbstractArray} && return any(v -> has_float(v, depth + 1), x)
    x isa AbstractDict && return any(v -> has_float(v, depth + 1), values(x))
    (x isa OPAQUE || x isa Number || x === nothing) && return false
    isstructtype(typeof(x)) || return false
    return any(f -> isdefined(x, f) && has_float(getfield(x, f), depth + 1), fieldnames(typeof(x)))
end

# The values the widening's recursion hands its fallback, mirroring `_widen_through`'s methods.
const FALLBACK = which(O._widen_through, Tuple{Type{Float32},Any})
function fallback_types!(acc, ::Type{S}, x, path) where {S}
    m = which(O._widen_through, Tuple{Type{S},typeof(x)})
    if m == FALLBACK
        key = string(typeof(x) isa DataType ? nameof(typeof(x)) : typeof(x))
        rec = get!(() -> [0, false, path], acc, key)
        rec[1] += 1; rec[2] |= has_float(x)
        return acc
    end
    if x isa O.ElementSpec
        for (k, v) in getfield(x, :params)
            k === :numeric_type && continue
            k === :entries ? foreach(e -> fallback_types!(acc, S, e, path * ".entries"), v) :
                             fallback_types!(acc, S, v, path * "." * string(k))
        end
    elseif x isa O.LineEntry
        fallback_types!(acc, S, getfield(x, :spec), path * ".spec")
        for (k, v) in getfield(x, :overrides)
            fallback_types!(acc, S, v, path * ".overrides." * string(k))
        end
    elseif x isa Union{Tuple,NamedTuple,AbstractArray} && !(x isa AbstractArray{<:AbstractFloat})
        for (i, v) in pairs(x)
            fallback_types!(acc, S, v, path * "[$(i)]")
        end
    end
    return acc
end

widened(el, ::Type{T}) where {T} = O._with_exact_reference(T) do
    setprecision(BigFloat, 256) do
        O._cross_backend_exact_reference(el, T)
    end
end

# (1) and (2): the set
for T in (Float64, Float32)
    inst = with_logger(() -> O._rounding_instances(T), NullLogger())
    nspec = 0; nflag = 0; fb = Dict{String,Any}(); kept = String[]
    for r in inst
        el = r.element
        el isa O.AbstractTrackOp && continue
        nspec += 1
        for e in (el isa Tuple ? el : (el,))
            fallback_types!(fb, el isa O.ElementSpec ? O._widening_source_type(e) : T, e, "spec")
        end
        acc = narrow_leaves!(Any[], widened(el, T), "ref", T, kept)
        isempty(acc) && continue
        nflag += 1
        println("NOT A $(T) VALUE ", r.label, ": ", length(acc), " leaves; first: ",
                join(("$(p) $(t) $(v)" for (p, t, v) in acc[1:min(4, end)]), "; "))
    end
    println("# (1) $(T): $(nspec) spec instances, $(nflag) with a float in the widened spec that $(T) cannot represent",
            isempty(kept) ? "" : "; declared kept fields: " * join(unique(kept), " | "))
    println("# (2) $(T): the types the widening's recursion hands its fallback x -> x (count, holds a float, first path):")
    for (k, (n, f, p)) in sort!(collect(fb); by=first)
        @printf("      %-28s %5d  %-5s  %s\n", k, n, f ? "FLOAT" : "none", p)
    end
end

# (3) RV's cases
set_global_rng!(seed=42)
crab = with_logger(NullLogger()) do
    ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.1,),
                          phase_noise=(SpectralNoise(1.0e-3, (1.0e-3, 0.3), :pink; rng_id=9_300_001, turns=64),),
                          strength_noise=(SpectralNoise(3.0e-2, (1.0e-3, 0.3), :flat; rng_id=9_300_002, turns=64),))
end
rf = with_logger(NullLogger()) do
    ThinRFCavitySpec(197.0e6; strength=1.0e-4, gamma0=reference_gamma(51.1e6, 0.511e6),
                     strength_noise=SpectralNoise(3.0e-2, (1.0e-3, 0.3), :flat; rng_id=9_300_003, turns=64))
end
quadk = QuadrupoleSpec(L=0.3, k1=knob_expression("0.3 * 4"))
function tables(x, acc=Any[], depth=0)
    depth > 12 && return acc
    if x isa O.TurnTable
        push!(acc, x)
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        foreach(v -> tables(v, acc, depth + 1), x)
    elseif isstructtype(typeof(x)) && !(x isa OPAQUE)
        for f in fieldnames(typeof(x)); isdefined(x, f) && tables(getfield(x, f), acc, depth + 1); end
    end
    acc
end
function float_leaves(x, acc=BigFloat[], depth=0)
    depth > 14 && return acc
    if x isa AbstractFloat
        push!(acc, BigFloat(x))
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        foreach(v -> float_leaves(v, acc, depth + 1), x)
    elseif isstructtype(typeof(x)) && !(x isa OPAQUE)
        for f in fieldnames(typeof(x)); isdefined(x, f) && float_leaves(getfield(x, f), acc, depth + 1); end
    end
    acc
end
for (label, spec) in (("crab cavity, SpectralNoise phase and strength", crab), ("rf cavity, SpectralNoise strength", rf),
                      ("quadrupole, k1 the knob expression 0.3 * 4", quadk))
    s32 = O._cross_backend_in_precision(spec, Float32)
    kept = String[]
    out = with_logger(NullLogger()) do
        O._with_exact_reference(Float32) do
            setprecision(BigFloat, 256) do
                big = O._cross_backend_exact_reference(s32, Float32)
                (leaves=narrow_leaves!(Any[], big, "ref", Float32, kept), ref_tables=tables(O._rounding_compiled_ops(big)),
                 arm_tables=tables(O._rounding_compiled_ops(s32)), ops=O._rounding_compiled_ops(big))
            end
        end
    end
    println("CASE ", label, ": widened-spec floats Float32 cannot represent: ", length(out.leaves),
            isempty(out.leaves) ? "" : " (" * join(("$(p) $(t) $(v)" for (p, t, v) in out.leaves[1:min(4, end)]), "; ") * ")",
            isempty(kept) ? "" : "; declared kept fields: " * join(unique(kept), " | "))
    for (i, (tr, ta)) in enumerate(zip(out.ref_tables, out.arm_tables))
        nrep = count(v -> Float32(v) != v, tr.offsets)
        ndiff = count(k -> tr.offsets[k] != BigFloat(ta.offsets[k]), eachindex(tr.offsets))
        @printf("      compiled table %d: %s entries %d, %d of them not Float32 values; %d differ from the arm's entry widened (largest relative %.3g)\n",
                i, eltype(tr.offsets), length(tr.offsets), nrep, ndiff,
                maximum(k -> ta.offsets[k] == 0 ? 0.0 : Float64(abs(tr.offsets[k] - BigFloat(ta.offsets[k])) / abs(BigFloat(ta.offsets[k]))),
                        eachindex(tr.offsets); init=0.0))
    end
    if spec === quadk
        lit = O._with_exact_reference(Float32) do
            setprecision(BigFloat, 256) do
                only(O._rounding_compiled_ops(O._cross_backend_exact_reference(O._cross_backend_in_precision(QuadrupoleSpec(L=0.3, k1=1.2), Float32), Float32)))
            end
        end
        a, b = float_leaves(only(out.ops)), float_leaves(lit)
        nd = length(a) == length(b) ? count(i -> a[i] != b[i], eachindex(a)) : -1
        @printf("      compiled reference against the literal twin's (k1 = 1.2): %d float leaves, %d differ%s\n", length(a), nd,
                nd > 0 ? " (largest relative " * string(round(maximum(i -> a[i] == b[i] ? 0.0 : Float64(abs(a[i] - b[i]) / abs(b[i])), eachindex(a)); sigdigits=3)) * ")" : "")
    end
end

# (4) the synthesis inputs rounded through Float32 change the arm's table
for (name, spectrum, sigma, band) in (("pink", :pink, 1.0e-3, (1.0e-3, 0.3)), ("flat", :flat, 3.0e-2, (1.0e-3, 0.3)),
                                      ("flat 2^16 turns, band 1e-3..0.3", :flat, 3.0e-2, (1.0e-3, 0.3)))
    N = occursin("2^16", name) ? 2^16 : 64
    mk(s, b) = O._spectral_table("probe", spectrum, s, b, N, 42, 9_300_001, 1, nothing, :fixed, Float32, nothing, false)
    a = mk(sigma, band)
    b = mk(Float64(Float32(sigma)), (Float64(Float32(band[1])), Float64(Float32(band[2]))))
    nd = count(k -> a.offsets[k] != b.offsets[k], eachindex(a.offsets))
    @printf("(4) %s, %d turns: the Float32 table from sigma and band as given against from both rounded through Float32 first: %d of %d entries differ\n",
            name, N, nd, length(a.offsets))
end
