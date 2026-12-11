# M3: a 256-bit route for the particle-tune Linear6D (and with it the backend-consistency script's composed line),
# tree 634d7d3. `ParticleLinear6D(spec, ::Symplectic6DMap)` refuses every type but Float32/Float64 by name
# (src/elements/particle_tunes.jl:376; the typed constructor's twin at src/elements/linear6d.jl:175, not reached by a
# widened spec). The probe re-evaluates that constructor's own source text inside Octopus with BigFloat added to the
# allowed list (nothing else changed), installs the strong beams' route, the draw seam and the turn-table seam
# (m2_measure.jl), and measures the two rows as the triage does (N = M_N, the class's turns).
include(joinpath(@__DIR__, "m_common.jl"))
install_strong_route()
install_draw_seam()
@eval Octopus._resolve_turn_rule(rule::Octopus.TurnTable{BigFloat}, slot::Integer, ::Type{T}) where {T} = rule
let src = read("/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aebc18b9cdddd166b/src/elements/particle_tunes.jl", String)
    i = first(findfirst("function ParticleLinear6D(spec::ElementSpec{:linear6d}, method::Symplectic6DMap)", src))
    j = last(findnext("\nend\n", src, i))
    body = src[i:j]
    occursin("T in (Float32, Float64) ||", body) || error("the refusal is not where the probe expects it")
    body = replace(body, "T in (Float32, Float64) ||" => "T in (Float32, Float64, BigFloat) ||")
    Core.eval(Octopus, Meta.parse(body))
    println("re-evaluated ParticleLinear6D(spec, ::Symplectic6DMap) with BigFloat allowed (", count(==('\n'), body), " lines)")
end
const MN = parse(Int, get(ENV, "M_N", "2000"))
big_table(t::Octopus.TurnTable) = Octopus.TurnTable{BigFloat}(BigFloat.(t.offsets), t.digest, t.name, t.resolved_seed)
big_table(t::Tuple) = map(big_table, t)
big_table(t) = t
function widen_big_tables(el)
    el isa Tuple && return map(widen_big_tables, el)
    K = typeof(el).parameters[1]
    p = Dict{Symbol,Any}(k => big_table(v) for (k, v) in getfield(el, :params))
    return O._cross_backend_in_precision(ElementSpec{K}(p), BigFloat)
end
for label in ("linear6d particle tunes", "the backend-consistency script's composed line"), T in PRECISIONS
    base = O._contract_default_initial_rep(MN, T)
    el = regime_row(T, label).element
    cls = O._tracked_rounding_class(el); ct = cls.turns
    c1 = tracked(el, CPU, base, ct)
    g1 = with_gpu_lock(() -> tracked(el, GPU, base, ct))
    DRAW_SHADOW[] = T
    try
        big_el = widen_big_tables(el)
        ref = tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
        rec = Dict{Symbol,Any}(:notes => String[])
        verify_reference!(rec, big_el, base, ct)
        dc = nt_ulps(distance(c1, ref, base, T)); dg = nt_ulps(distance(g1, ref, base, T))
        members = [perturbed(base, m) for m in 1:MEMBERS]
        envX = maxenv([distance(tracked(big_el, CPU, widen_rep(pb, BigFloat), ct), ref, base, T) for pb in members])
        envT = maxenv([distance(tracked(el, CPU, pb, ct), c1, base, T; scale_from=ref) for pb in members])
        cc = cc_ulps(O._cross_backend_agreement(c1, g1))
        q(d) = maximum(getfield(d, c) / (C_A * max(getfield(envX, c), 1.0)) for c in COORDS)
        println(@sprintf("ROW | %s | %s | t=%d | bound %s | cpu %s (%.3g x C_A max(envX,1)) | gpu %s (%.3g x) | cc %s | envT %s | envX %s | ref: %s",
            label, T, ct, something(O._cross_backend_bound(cls, T), "-"), nt_text(dc), q(dc), nt_text(dg), q(dg), nt_text(cc), nt_text(envT),
            nt_text(envX), rec[:ref_check]))
    catch err
        println("ROW | ", label, " | ", T, " | no reference: ", short(err))
        for (i, fr) in enumerate(stacktrace(catch_backtrace()))
            i > 8 && break
            println("     ", fr)
        end
    finally
        DRAW_SHADOW[] = nothing
    end
    flush(stdout)
end
println("M3 particle tunes DONE")
