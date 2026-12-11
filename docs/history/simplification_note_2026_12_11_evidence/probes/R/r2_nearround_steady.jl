# (variant: the near-round strong beams, Float64, in the steady scale) Reviewer R, second pass (2026-12-11; tree 634d7d3). PROBE ONLY. CPU arm, 2000 particles, turns 1..3.
# The revised note (section 4.1) says every declared row but the lens compositions "stays B in the new metric", citing
# my first-pass re-read, which covered only the quarter / half turn, the 1 mrad markers, the 1 cm sextupole and
# octupole, the solenoid and the damping maps. For a single element the element-boundary scale is the turn-end steady
# scale (max |c| of the 256-bit reference over the input and every turn end up to t). Here the declared rows I did not
# re-read: R2-14's twins (the 35's weakest four and worst two), the 10 mrad pitched sextupole, the pitched sextupole
# inside the 1e-4 offset edge, the tilted face (Float32), the Float32 drift-kick dipole off h, the marker and the
# elliptic strong beam at 1 cm. Per row: X's ratio d / (64 max(envX_c, 1)) per coordinate, worst coordinate, in
# today's metric (scale at turn t) and in the steady scale, envX in each.
include("/tmp/claude-octopus-sn/M/probes/m_common.jl")
install_strong_route()
const TURNS = 1:3
amax(rep, k) = maximum((abs(Float64(v)) for v in coordinate_arrays(rep)[k] if isfinite(v)); init=0.0)
function dmax(arm, ref, k)
    a = coordinate_arrays(arm)[k]; r = coordinate_arrays(ref)[k]; d = 0.0
    for i in eachindex(a)
        (isfinite(a[i]) && isfinite(r[i])) && (d = max(d, Float64(abs(big(a[i]) - big(r[i])))))
    end
    d
end
u(d, s, ::Type{T}) where {T} = s == 0 ? (d == 0 ? 0.0 : Inf) : d / Float64(eps(T(s)))
tw(label, spec) = (label, T -> O._cross_backend_in_precision(spec, T))
rr(label) = (label, T -> regime_row(T, label).element)
near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
rows = [
    tw("near round eta 0.005", near_round(0.005)),
    tw("near round eta 0.02", near_round(0.02)),
    rr("strong beam near round, eta 5e-4"),
]
println("R2 singles: ", length(rows), " rows, threads ", Threads.nthreads())
for T in (Float64,)
    base = O._contract_default_initial_rep(2000, T)
    for (label, build) in rows
        try
            el = build(T)
            bl = widen_big(el)
            cs = series(el, CPU, base, collect(TURNS))
            inp = widen_rep(base, BigFloat)
            rs = series(bl, CPU, inp, collect(TURNS))
            ms = [series(bl, CPU, widen_rep(perturbed(base, m), BigFloat), collect(TURNS)) for m in 1:MEMBERS]
            st = [amax(inp, k) for k in 1:6]
            for t in TURNS
                for k in 1:6
                    st[k] = max(st[k], amax(rs[t], k))
                end
                now = [amax(rs[t], k) for k in 1:6]
                q(scale) = begin
                    d = [u(dmax(cs[t], rs[t], k), scale[k], T) for k in 1:6]
                    e = [maximum(u(dmax(ms[m][t], rs[t], k), scale[k], T) for m in 1:MEMBERS) for k in 1:6]
                    r = [d[k] / (64 * max(e[k], 1.0)) for k in 1:6]
                    k = argmax(r)
                    (COORDS[k], d[k], e[k], r[k])
                end
                a = q(now); b = q(st)
                println(@sprintf("ROW | %-52s | %s | t=%d | today: %s %.4g ulps envX %.3g ratio %.3g %s | steady: %s %.4g ulps envX %.3g ratio %.3g %s",
                    label, T, t, a[1], a[2], a[3], a[4], a[4] > 1 ? "B" : "pass", b[1], b[2], b[3], b[4], b[4] > 1 ? "B" : "pass"))
            end
        catch err
            println("ERROR | ", label, " | ", T, " | ", short(err))
        end
        flush(stdout)
    end
end
println("DONE")
