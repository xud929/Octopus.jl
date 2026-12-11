# builds scan_impl.jl from scan.jl: one arm, the implemented kernel (src/), against its 256-bit twin through the
# same (implemented) kernel in BigFloat; survival, envX, envI as scan.jl
s = open('/tmp/claude-octopus-s9d/O4/probes/scan.jl').read()
a = s.index('function measure(')
b = s.index('println("SET $SET')
m = '''function measure(lbl, spec, ::Type{T}) where {T}
    e, eB = instance(spec, T)
    _bend(e) === :drift_kick || return println(rpad(lbl, 58), rpad(T, 8), " route ", _bend(e), ": skipped")
    vin = beam(N, T)
    ref = Vector{Any}(undef, N)
    Threads.@threads for i in 1:N
        ref[i] = trk(eB, big.(vin[i]), TURNS)
    end
    out = [trk(e, v, TURNS) for v in vin]
    if !alive(ref) || !alive(out)
        println(rpad(lbl, 58), rpad(T, 8), " DEAD (reference alive ", alive(ref), ", kernel ", alive(out), ")")
        return nothing
    end
    d = dist(out, ref, T)
    w = maximum(d)
    env = w > 64 ? envelope(eB, vin, ref, T) : [NaN]
    envX = env[1]; envI = maximum(env)
    CA = 64 * max(isnan(envX) ? 1.0 : envX, 1.0)
    CI = 64 * max(isnan(envI) ? 1.0 : envI, 1.0)
    cat = (w <= CA ? "A" : "B") * (w <= CI ? "a" : "b")
    println(rpad(lbl, 58), rpad(T, 8), @sprintf(" new %s %-8.4g", NAMES[argmax(d)], w),
            " | envX ", isnan(envX) ? "-" : @sprintf("%.3g", envX), " envI ", isnan(envI) ? "-" : @sprintf("%.3g", envI),
            " cat ", cat, "  | new [", join((@sprintf("%.3g", v) for v in d), " "), "]")
    return w
end

'''
s = s[:a] + m + s[b:]
s = s.replace('# O4 phase 1: each body', '# O4 phase 2 (generated from scan.jl by mk_scan_impl.py): the IMPLEMENTED kernel only. Phase 1 text: each body', 1)
open('/tmp/claude-octopus-s9d/O4/probes/scan_impl.jl', 'w').write(s)
print('ok')
