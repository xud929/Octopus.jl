# numactl --cpunodebind=1 --membind=1 jl-RV2 --project=<tree> --threads=4 rv2_widen.jl (reviewer RV2, 2026-12-12; a copy of the
# first pass's rv_widen.jl, reviewer RV, the tree line read from the environment for an exported tree): the widening
# through T (`_cross_backend_in_precision(spec, BigFloat)`, `_widen_through`) re-run on its neighbours. (1) Every
# Float32 instance of the rounding set that is a spec: the 256-bit reference's spec, walked to every float leaf at any
# depth (a struct's fields included), each leaf a Float64 or BigFloat that Float32 cannot represent reported (the rule:
# every stored float rounded through T first). (2) Specs the set does not hold: a SpectralNoise rule on a crab and an RF
# cavity, a knob-bearing quadrupole; for each, the compiled reference's turn-table entries or strength checked for
# Float32 representability, and the reader run on the CPU arm in both precisions.
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(get(ENV, "RV2_TREE", "?")), pkgdir $(pkgdir(Octopus)), threads $(Threads.nthreads())")

function narrow_leaves!(acc, x, path, depth=0)
    depth > 14 && return acc
    if x isa Union{Float64,BigFloat}
        (isfinite(x) && Float32(x) != x) && push!(acc, (path, typeof(x), Float64(x)))
    elseif x isa AbstractFloat
    elseif x isa Complex
        narrow_leaves!(acc, real(x), path * ".re", depth + 1); narrow_leaves!(acc, imag(x), path * ".im", depth + 1)
    elseif x isa O.ElementSpec
        for (k, v) in getfield(x, :params)
            narrow_leaves!(acc, v, path * "." * string(k), depth + 1)
        end
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        for (i, v) in pairs(x)
            narrow_leaves!(acc, v, path * "[$(i)]", depth + 1)
        end
    elseif x isa AbstractDict
        for (k, v) in x
            narrow_leaves!(acc, v, path * "[$(repr(k))]", depth + 1)
        end
    elseif isstructtype(typeof(x)) && !(x isa Union{Module,Function,DataType,Symbol,AbstractString,Task,IO,Type})
        for f in fieldnames(typeof(x))
            isdefined(x, f) && narrow_leaves!(acc, getfield(x, f), path * "." * string(f), depth + 1)
        end
    end
    return acc
end

# (1) the set
inst = with_logger(() -> O._rounding_instances(Float32), NullLogger())
nspec = 0; nflag = 0
for r in inst
    el = r.element
    el isa O.AbstractTrackOp && continue
    global nspec += 1
    big = O._with_exact_reference(Float32) do
        setprecision(BigFloat, 256) do
            O._cross_backend_exact_reference(el, Float32; label=r.runtime_label)
        end
    end
    acc = narrow_leaves!(Any[], big, "ref")
    isempty(acc) && continue
    global nflag += 1
    println("UNROUNDED ", r.label, ": ", length(acc), " leaves; first: ", join(("$(p) $(t) $(v)" for (p, t, v) in acc[1:min(4, end)]), "; "))
end
println("# (1) the set: $(nspec) spec instances in Float32, $(nflag) with a float leaf Float32 cannot represent in the reference's spec")

# (2) specs outside the set
set_global_rng!(seed=42)
crab = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.1,),
                             phase_noise=(SpectralNoise(1.0e-3, (1.0e-3, 0.3), :pink; rng_id=9_300_001, turns=64),),
                             strength_noise=(SpectralNoise(3.0e-2, (1.0e-3, 0.3), :flat; rng_id=9_300_002, turns=64),))
rf = ThinRFCavitySpec(197.0e6; strength=1.0e-4, gamma0=reference_gamma(51.1e6, 0.511e6),
                      strength_noise=SpectralNoise(3.0e-2, (1.0e-3, 0.3), :flat; rng_id=9_300_003, turns=64))
quadk = QuadrupoleSpec(L=0.3, k1=knob_expression("0.3 * 4"))
extras = [("crab cavity, SpectralNoise phase and strength", crab), ("rf cavity, SpectralNoise strength", rf),
          ("quadrupole, k1 a knob expression 0.3 * 4", quadk)]
tables(x, acc=Any[], depth=0) = begin
    depth > 12 && return acc
    if x isa O.TurnTable
        push!(acc, x)
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        foreach(v -> tables(v, acc, depth + 1), x)
    elseif isstructtype(typeof(x)) && !(x isa Union{Module,Function,DataType,Symbol,AbstractString,Type})
        for f in fieldnames(typeof(x)); isdefined(x, f) && tables(getfield(x, f), acc, depth + 1); end
    end
    acc
end
for (label, spec) in extras
    s32 = O._cross_backend_in_precision(spec, Float32)
    out = O._with_exact_reference(Float32) do
        setprecision(BigFloat, 256) do
            big = O._cross_backend_exact_reference(s32, Float32)
            ops = O._rounding_compiled_ops(big)
            arm_ops = O._rounding_compiled_ops(s32)
            (spec_leaves=narrow_leaves!(Any[], big, "ref"), ref_tables=tables(ops), arm_tables=tables(arm_ops), ops=ops, arm_ops=arm_ops)
        end
    end
    println("EXTRA ", label, ": reference spec leaves Float32 cannot represent: ", length(out.spec_leaves),
            isempty(out.spec_leaves) ? "" : " (" * join(("$(p) $(t) $(v)" for (p, t, v) in out.spec_leaves[1:min(4, end)]), "; ") * ")")
    for (i, (tr, ta)) in enumerate(zip(out.ref_tables, out.arm_tables))
        nrep = count(v -> Float32(v) != v, tr.offsets)
        ndiff = count(k -> tr.offsets[k] != BigFloat(ta.offsets[k]), eachindex(tr.offsets))
        @printf("      table %d: %s entries, %d of them not Float32 values in the reference; %d differ from the Float32 arm's entry widened (largest relative %.3g)\n",
                i, eltype(tr.offsets), nrep, ndiff,
                maximum(k -> ta.offsets[k] == 0 ? 0.0 : Float64(abs(tr.offsets[k] - BigFloat(ta.offsets[k])) / abs(BigFloat(ta.offsets[k]))), eachindex(tr.offsets); init=0.0))
    end
    if label == "quadrupole, k1 a knob expression 0.3 * 4"
        # the compiled reference against the literal twin's (k1 = 1.2 written out): equal float leaves when the knob's
        # value is rounded through Float32 as a literal is
        leaves(x, acc=BigFloat[], depth=0) = begin
            depth > 14 && return acc
            if x isa AbstractFloat
                push!(acc, BigFloat(x))
            elseif x isa Union{Tuple,NamedTuple,AbstractArray}
                foreach(v -> leaves(v, acc, depth + 1), x)
            elseif isstructtype(typeof(x)) && !(x isa Union{Module,Function,DataType,Symbol,AbstractString,Type})
                for f in fieldnames(typeof(x)); isdefined(x, f) && leaves(getfield(x, f), acc, depth + 1); end
            end
            acc
        end
        lit = O._with_exact_reference(Float32) do
            setprecision(BigFloat, 256) do
                only(O._rounding_compiled_ops(O._cross_backend_exact_reference(O._cross_backend_in_precision(QuadrupoleSpec(L=0.3, k1=1.2), Float32), Float32)))
            end
        end
        a, b = leaves(only(out.ops)), leaves(lit)
        nd = length(a) == length(b) ? count(i -> a[i] != b[i], eachindex(a)) : -1
        @printf("      compiled reference against the literal twin's (k1 = 1.2): %d float leaves, %d differ%s\n", length(a), nd,
                nd > 0 ? " (largest relative " * string(round(maximum(i -> a[i] == b[i] ? 0.0 : Float64(abs(a[i] - b[i]) / abs(b[i])), eachindex(a)); sigdigits=3)) * ")" : "")
    end
    for T in (Float64, Float32)
        el = O._cross_backend_in_precision(spec, T)
        res = try
            with_logger(NullLogger()) do
                O._rounding_read(label, el, T; turns=3, arms=:cpu, n=400)
            end
        catch err
            println("      $(T): THREW ", first(sprint(showerror, err), 300)); continue
        end
        worst = maximum(r -> isnan(r.d_cpu) ? 0.0 : r.d_cpu, res.rows; init=0.0)
        @printf("      %s: verified %s, %d violations, %d named, worst CPU distance from exact %.3g ulps\n", T, res.verified,
                length(res.violations), length(res.named), worst)
        foreach(v -> println("        RED ", v), res.violations)
    end
end
