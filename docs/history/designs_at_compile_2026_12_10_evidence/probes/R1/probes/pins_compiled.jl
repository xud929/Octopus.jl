# R1 probe: the suite's bend accuracy pins that call `_lattice_bend(h, b0, L, x...)` (the design formed ON THE
# FLY in T with the kernel's forms -- since plan step 9d no compiled Float64 element takes that path) re-run
# with the COMPILED element (stored design, 256-bit formed), same particles, same metric, same bounds:
#  (1) "Cancellation-free longitudinal updates..." the bend rows (z <= zb, transverse <= 32), and its exact
#      design-orbit pin (px === 0, z === 2e-3 at h = b0 = 0.3, L = 0.5);
#  (2) the F-161 rows (b0 near 2h, z <= zb, transverse <= 32) and its exact on-axis pin (z === 2e-3 at b0 = 2h);
#  (3) the WB testset's b0 -> 0 seam (b0 = 1e-12 vs the drift; seam ulps <= 4 / 32), Float64 and Float32.
# The reference is the 256-bit twin as the suite forms it (`_lattice_bend` on big inputs: the same kernel forms).
using Octopus, Random
const O = Octopus
kulps(got, ref, zin) = Float64(abs(big(got) - ref) / big(eps(max(abs(Float64(zin)), abs(Float64(big(zin) - ref))))))
cerr(got, ref, scale) = Float64(abs(big(got) - ref) / big(eps(Float64(scale))))
krng = Random.Xoshiro(2026)
kparts = [(1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3)]
for _ in 1:100
    push!(kparts, (1.0e-3 * randn(krng), 1.0e-3 * randn(krng), 1.0e-3 * randn(krng), 1.0e-3 * randn(krng),
                   rand(krng, (-1, 1)) * (2.0e-4 + 4.8e-3 * rand(krng)), 1.0e-3 * randn(krng)))
end
# the compiled body alone: a pure bend (one exact step, the stored design[1]), no faces, no fringe
body(h, b0, L) = compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))
function worst(f64, fbig)
    wz = 0.0; wt = 0.0
    for u in kparts
        r64 = f64(u); rb = fbig(big.(u))
        wz = max(wz, kulps(r64[5], rb[5], u[5]))
        for i in (1, 2, 3)
            wt = max(wt, cerr(r64[i], rb[i], max(abs(Float64(rb[i])), abs(u[i]))))
        end
    end
    return wz, wt
end
setprecision(BigFloat, 256) do
    println("(1) unit-K bend rows: (h, b0, L, zb): on-the-fly z / t ; compiled z / t")
    for (h, b0, L, zb) in ((0.3, 0.3, 0.5, 8), (0.3, 0.3, 2.0, 16), (0.05, 0.05, 0.5, 4),
                           (0.3, 0.25, 0.5, 8), (0.0, 0.3, 0.5, 8), (0.3, 1.0e-4, 0.5, 64))
        ref = u -> O._lattice_bend(big(h), big(b0), big(L), u...)
        a = worst(u -> O._lattice_bend(h, b0, L, u...), ref)
        op = body(h, b0, L)
        c = worst(u -> op(u...), ref)
        flag = (c[1] > zb || c[2] > 32) ? "  EXCEEDS (zb $zb, t 32)" : ""
        println("   ", (h, b0, L, zb), ": ", round.(a; digits=2), " ; ", round.(c; digits=2), flag)
    end
    op = body(0.3, 0.3, 0.5); r = op(0.0, 0.0, 0.0, 0.0, 2.0e-3, 0.0)
    println("   design-orbit pin compiled: px === 0 ", r[2] === 0.0, ", z === 2e-3 ", r[5] === 2.0e-3, " ", r)
    println("(2) F-161 rows: worst over the band on the compiled route vs the bound")
    for (h, L, zb) in ((0.3, 0.5, 16), (0.3, 1.0, 64), (0.3, 1.4, 64), (0.3, 2.0, 64), (0.3, 2.5, 64), (0.05, 2.0, 64)),
        ratio in (2.0, 1.99, 2.01, 1.95, 2.05, 1.9375, 2.0625, 1.93, 2.07)
        b0 = ratio * h
        ref = u -> O._lattice_bend(big(h), big(b0), big(L), u...)
        a = worst(u -> O._lattice_bend(h, b0, L, u...), ref)
        op = body(h, b0, L)
        c = worst(u -> op(u...), ref)
        (c[1] > zb || c[2] > 32) && println("   EXCEEDS ", (h, ratio, L), " bound z ", zb, ": on-the-fly ", round.(a; digits=2), " compiled ", round.(c; digits=2))
        println("   ", (h, ratio, L), " on-the-fly ", round.(a; digits=2), " compiled ", round.(c; digits=2))
    end
    for L in (1.4, 2.0)
        r = body(0.3, 0.6, L)(0.0, 0.0, 0.0, 0.0, 2.0e-3, 0.0)
        println("   on-axis b0 = 2h, L = $L compiled: z === 2e-3 ", r[5] === 2.0e-3, " (", r[5], ")")
    end
    println("(3) the b0 -> 0 seam on the compiled route (bound 4, 4, 32)")
    base = O._contract_default_initial_rep(400, Float64)
    names = (:x, :px, :y, :py, :z, :pz)
    for T in (Float64, Float32), (h, L, bound) in ((0.0, 0.5, 4), (2.0e-5, 0.5, 4), (0.18, 1.1, 32))
        h, L, b0 = T(h), T(L), T(1.0e-12)
        inputs = [Tuple(T(getfield(base, k)[i]) for k in names) for i in 1:400]
        drift(hh, LL, v) = iszero(hh) ? O._lattice_drift(Val(false), hh, LL, v...) : O._lattice_drift(Val(true), hh, LL, v...)
        op = compile_runtime(O._cross_backend_in_precision(SBendSpec(L=Float64(L), h=Float64(h), b0=Float64(b0), bend_fringe=false), T))
        typeof(op).parameters[2] === T || error("precision")
        w1 = 0.0; w2 = 0.0; scale = 0.0
        for v in inputs
            vb = BigFloat.(v)
            rb = O._lattice_bend(big(h), big(b0), big(L), vb...)
            exact = rb[5] - drift(big(h), big(L), vb)[5]
            got1 = BigFloat(O._lattice_bend(h, b0, L, v...)[5]) - BigFloat(drift(h, L, v)[5])
            got2 = BigFloat(op(v...)[5]) - BigFloat(drift(h, L, v)[5])
            w1 = max(w1, Float64(abs(got1 - exact))); w2 = max(w2, Float64(abs(got2 - exact))); scale = max(scale, Float64(abs(rb[5])))
        end
        s1 = w1 / eps(T(scale)); s2 = w2 / eps(T(scale))
        println("   ", T, " h ", h, " L ", L, ": on-the-fly ", round(s1; digits=2), " compiled ", round(s2; digits=2), s2 > bound ? "  EXCEEDS $bound" : "")
    end
end
