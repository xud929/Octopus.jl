# M2: the drawing instances measured against a 256-bit reference that consumes the SAME draws as the arm it shadows
# (tree 634d7d3). The seam (m_common.jl, install_draw_seam): in BigFloat, `octopus_normal` / `octopus_normal_pair` /
# `octopus_uniform01` draw in DRAW_SHADOW[] (the arm's type, Box-Muller in that type as the CPU arm computes it) and
# widen exactly; the draw preflight lets the BigFloat line through while a shadow is set. A turn table (TurnTable{T})
# on a widened element is converted exactly to TurnTable{BigFloat} (same offsets, same name): a BigFloat element
# refuses a narrower table by name (src/elements/rf_cavity.jl:400). The strong beams' route is installed too (the
# composed line holds one). Per instance and precision: CPU and CUDA against the reference, envT, envX (the eight
# perturbed inputs with the same draws), CPU-CUDA, E, the reference's three checks; classified by the triage's rule
# as a row with a reference.
# Env: M_N (default 2000), M_ONLY (label substring; default: the drawing instances of the triage's list), M_TAG.
include(joinpath(@__DIR__, "m_common.jl"))
install_strong_route()
install_draw_seam()
# the turn-table seam: the compile re-digests a table's entries by reinterpreting them as bytes
# (`_resolve_turn_rule(::TurnTable)`, src/elements/turn_modulated.jl:906-907), which a BigFloat vector cannot be; a
# widened table carries the digest of the table it was widened from, so the probe skips the re-digest for it
@eval Octopus._resolve_turn_rule(rule::Octopus.TurnTable{BigFloat}, slot::Integer, ::Type{T}) where {T} = rule

const MN = parse(Int, get(ENV, "M_N", "2000"))
const MONLY = get(ENV, "M_ONLY", "")
const MTAG = get(ENV, "M_TAG", "m2")
const DRAWING = ("rf modulated", "crab modulated", "radiation exciting", "radiation exciting in maps",
                 "the backend-consistency script's composed line")

# TurnTable(::Vector{BigFloat}; name) throws (its digest reinterprets the values as bytes, which a BigFloat is not), so
# the widened table is built by the inner constructor with the source table's digest, name and remaining field.
big_table(t::Octopus.TurnTable) = Octopus.TurnTable{BigFloat}(BigFloat.(t.offsets), t.digest, t.name, getfield(t, 4))
big_table(t::Tuple) = map(big_table, t)
big_table(t) = t
function widen_big_tables(el)
    el isa Tuple && return map(widen_big_tables, el)
    el isa ElementSpec || throw(ArgumentError("a $(nameof(typeof(el))) is built by its row, not widened"))
    K = typeof(el).parameters[1]
    p = Dict{Symbol,Any}(k => big_table(v) for (k, v) in getfield(el, :params))
    return O._cross_backend_in_precision(ElementSpec{K}(p), BigFloat)
end

function measure_d(inst, ::Type{T}, base) where {T}
    rec = Dict{Symbol,Any}(:label => inst.label, :group => inst.group, :kind => inst.kind, :T => T, :notes => String[],
                           :error => nothing, :N => length(base.x))
    el = try
        inst.build(T)
    catch err
        rec[:error] = "build: " * short(err); return rec
    end
    cls = O._tracked_rounding_class(el)
    ct = cls.turns
    rec[:turns] = ct; rec[:bound] = O._cross_backend_bound(cls, T); rec[:regime] = cls.regime; rec[:measured] = cls.measured
    gpu = nothing
    if GPU !== nothing
        try
            gpu = with_gpu_lock() do
                g1 = tracked(el, GPU, base, ct); g2 = tracked(el, GPU, base, ct)
                (g1=g1, g2=g2)
            end
        catch err
            push!(rec[:notes], "CUDA: " * short(err))
        end
    end
    c1 = tracked(el, CPU, base, ct)
    c2 = tracked(el, CPU, base, ct)
    rec[:E_cpu] = !bitwise_all(O._cross_backend_agreement(c1, c2))
    rec[:draws_seen] = !bitwise_all(O._cross_backend_agreement(c1, tracked(el, CPU, base, ct; seed=RNG_POINT.seed + 1)))
    rec[:draws] = false   # classified as a row with a reference: the reference consumes the arm's draws
    rec[:E_gpu] = gpu === nothing ? missing : !bitwise_all(O._cross_backend_agreement(gpu.g1, gpu.g2))
    rec[:cc] = gpu === nothing ? missing : cc_ulps(O._cross_backend_agreement(c1, gpu.g1))
    ref = nothing; big_el = nothing; rec[:ref] = :none
    DRAW_SHADOW[] = T
    try
        try
            big_el = widen_big_tables(el)
            t0 = time()
            ref = tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
            rec[:t_ref] = time() - t0
            rec[:ref] = :big256
        catch err
            rec[:ref_reason] = short(err)
        end
        if ref !== nothing
            verify_reference!(rec, big_el, base, ct)
            rec[:d_cpu] = distance(c1, ref, base, T)
            gpu === nothing || (rec[:d_gpu] = distance(gpu.g1, ref, base, T))
        end
        members = [perturbed(base, m) for m in 1:MEMBERS]
        rec[:envT] = maxenv([distance(tracked(el, CPU, pb, ct), c1, base, T; scale_from=ref === nothing ? c1 : ref) for pb in members])
        rec[:envX] = ref === nothing ? nothing :
            maxenv([distance(tracked(big_el, CPU, widen_rep(pb, BigFloat), ct), ref, base, T) for pb in members])
        # the control the seam exists for: the same reference with its draws made in BigFloat-exact arithmetic is not
        # available (the counter RNG refuses BigFloat); instead, a reference shadowing the OTHER precision's draws shows
        # how far a reference drawing its own numbers would sit (the triage's old "draws" caveat), on 1 turn
        if ref !== nothing
            S = T === Float64 ? Float32 : Float64
            DRAW_SHADOW[] = S
            r_other = tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
            DRAW_SHADOW[] = T
            rec[:d_cpu_vs_other_draws] = distance(c1, r_other, base, T)
        end
    finally
        DRAW_SHADOW[] = nothing
    end
    return rec
end

function main_m2()
    insts = [i for i in all_instances() if (isempty(MONLY) ? i.label in DRAWING : occursin(MONLY, i.label))]
    println("M2: ", length(insts), " instances, N = ", MN, ", threads ", Threads.nthreads(), ", gpu ", GPU_OK)
    bases = Dict(T => O._contract_default_initial_rep(MN, T) for T in PRECISIONS)
    recs = Any[]; byk = Dict{Tuple{String,DataType},Any}()
    for inst in insts
        for T in PRECISIONS
            t0 = time()
            rec = measure_d(inst, T, bases[T])
            rec[:seconds] = time() - t0
            byk[(inst.label, T)] = rec; push!(recs, rec)
        end
        for T in PRECISIONS
            rec = byk[(inst.label, T)]
            rec[:category], rec[:reason], rec[:flags] = classify(rec, byk[(inst.label, T === Float64 ? Float32 : Float64)])
            if rec[:error] !== nothing
                println("ROW | ", inst.label, " | ", T, " | ERROR ", rec[:error]); continue
            end
            q(key) = (haskey(rec, key) && rec[:envX] !== nothing) ? (w = worst_of(rec[key]); @sprintf("%s %s (%.3g x C_A max(envX,1))", fmt(w.ulps), w.coord,
                        maximum(getfield(nt_ulps(rec[key]), c) / (C_A * max(getfield(rec[:envX], c), 1.0)) for c in COORDS))) : "-"
            println(@sprintf("ROW | %s | %s | t=%d | bound=%s | draws seen %s | cpu=%s | gpu=%s | cc=%s | envT=%s | envX=%s | %s | ref=%s %s | cpu vs a reference with the other precision's draws: %s | t_ref %s | %s",
                inst.label, T, rec[:turns], something(rec[:bound], "-"), rec[:draws_seen], q(:d_cpu), q(:d_gpu), nt_text(rec[:cc]),
                nt_text(rec[:envT]), nt_text(rec[:envX]), rec[:category], rec[:ref], get(rec, :ref_check, get(rec, :ref_reason, "")),
                haskey(rec, :d_cpu_vs_other_draws) ? arm_text(rec, :d_cpu_vs_other_draws) : "-",
                haskey(rec, :t_ref) ? @sprintf("%.2f", rec[:t_ref]) : "-", rec[:reason] * " " * join(rec[:notes], "; ")))
            flush(stdout)
        end
        serialize("/tmp/claude-octopus-sn/M/out/$(MTAG)_records.jls", recs)
    end
    println("M2 DONE: ", length(recs), " rows")
end
main_m2()
