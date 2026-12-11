# Author N, the simplification note (2026-12-11), section 6: the pre-existing items of the owner's answer 3, CPU only,
# tree 634d7d3. Run from the repository root (PART = survival | twins | both):
#   PART=survival result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=8 /tmp/claude-octopus-sn/N/probes/preexisting.jl \
#       > /tmp/claude-octopus-sn/N/probes/preexisting_survival.out 2>&1
#   PART=twins TW_N=2000 result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=8 /tmp/claude-octopus-sn/N/probes/preexisting.jl \
#       > /tmp/claude-octopus-sn/N/probes/preexisting_twins.out 2>&1
#
# survival (review lead R2-13, the class point of strong long magnets): R2's dead list (docs/history/
#   designs_at_compile_2026_12_10_evidence/probes/R2/probes/edgecc.jl, SET=dead: L = 2.5, the drift-kick bodies at both
#   orders, the `:exact` twin and a straight quadrupole of k1 2.5), CPU, the point's first 2000 particles in Float64:
#   particles alive and the largest |px|, |py| after 1, 2 and 3 passes; FX1's survival edge quantity
#   (`_dk_design_departure`, the on-axis particle, horizontal); and a both-planes probe check (the on-axis particle and
#   four probes at the point beam's amplitude in x and in y, +-1e-4 and +-8e-5, the largest |px|, |py|, |h x| over the
#   passes, Inf when one is lost), to see which reads the loss.
# twins (review lead R2-14, Major): R2's SET=twins (`:exact` bends off the curvature, b0 = f h, with a gradient; straight
#   frames with b0 and a gradient), CPU, the point's first TW_N particles, 3 turns, both precisions: the CPU arm's distance
#   from a 256-bit run of the same instance (the triage's T2 by `_cross_backend_in_precision(spec, BigFloat)`, the
#   precision's own inputs widened), envT (8 members, each input moved one ulp, tracked in the precision on the CPU,
#   against the unperturbed CPU run) and envX (the same members tracked in 256 bits, against the 256-bit run; computed only
#   where the CPU arm is more than 64 ulps of scale from exact, since below that the exact check holds whatever envX is),
#   in ulps of each coordinate's scale (the reference's) in the precision. CPU against CUDA is not run here (no GPU): R2's
#   readings at 2000 particles (out/edgecc_twins.out) are joined by label in the note.
using Octopus, Printf, Random, Logging
const O = Octopus
const PART = get(ENV, "PART", "both")
quiet(f) = with_logger(f, NullLogger())
coords = O._COORDINATE_NAMES

if PART in ("survival", "both")
    println("== survival: R2's dead list, CPU, 2000 particles of the point's beam, Float64")
    list = Any[]
    for (order, L, a, nst, k1, kf) in ((2, 2.5, 0.15514842972932752, 9, 2.9679478205175007, 1.0008469656188312),
                                       (2, 2.5, 0.3414882051208875, 8, 3.022650460244286, 0.9997675072482544),
                                       (2, 2.5, 0.2234549056104224, 9, 2.1684030312633062, 0.999780592476087),
                                       (4, 2.5, 0.005932523564084499, 4, -1.642276764335755, 1.000529455126105),
                                       (4, 2.5, 0.01435608513209507, 6, 2.633688278904428, 1.0001687345335293),
                                       (4, 2.5, 0.4242736163870796, 8, 1.6888595074284414, 1.0008072273410928),
                                       (4, 2.5, 0.7487497930439341, 8, 3.424400181241859, 1.0008331621344169),
                                       (4, 2.5, 0.2, 8, 2.5, 1.0), (2, 2.5, 0.2, 8, 2.5, 1.0))
        h = a / L
        push!(list, ("L2.5 o$order a$(round(a; sigdigits=4)) nst$nst k1 $(round(k1; sigdigits=4)) K0/h $(round(kf; sigdigits=6))",
                     MultipoleSpec(L=L, h=h, kn=(kf * h, k1), nst=nst, integrator_order=order)))
    end
    push!(list, ("exact twin L2.5 o4 a0.2 nst8 k1 2.5", SBendSpec(L=2.5, angle=0.2, k1=2.5, nst=8, integrator_order=4, bend_fringe=false)))
    push!(list, ("straight quadrupole L2.5 o4 nst8 k1 2.5", QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4)))
    push!(list, ("straight quadrupole L2.5 o4 nst8 k1 1.0", QuadrupoleSpec(L=2.5, k1=1.0, nst=8, integrator_order=4)))
    push!(list, ("straight quadrupole L0.4 o2 nst2 k1 0.8 (a class point)", QuadrupoleSpec(L=0.4, k1=0.8, nst=2)))
    push!(list, ("sbend L1.1 angle 0.05 k1 0.2 nst 2 (a row)", SBendSpec(L=1.1, angle=0.05, k1=0.2, nst=2)))
    pass(op, v) = O.track_particle(op.method, op, v...)
    bad(v) = any(x -> !isfinite(x), v)
    function probes(op, turns)
        h = Float64(real(getfield(op, :h)))
        worst = 0.0
        for v0 in ((0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1.0e-4, 0.0, 0.0, 0.0, 0.0, 0.0), (-1.0e-4, 0.0, 0.0, 0.0, 0.0, 0.0),
                   (0.0, 0.0, 8.0e-5, 0.0, 0.0, 0.0), (0.0, 0.0, -8.0e-5, 0.0, 0.0, 0.0))
            v = v0
            for _ in 1:turns
                v = pass(op, v)
                bad(v) && return Inf
                worst = max(worst, abs(v[2]), abs(v[4]), abs(h * v[1]), abs(h * v[3]))
            end
        end
        return worst
    end
    for (label, spec) in list
        op = quiet(() -> compile_runtime(spec))
        cells = String[]
        for t in 1:3
            rep = O._contract_default_initial_rep(2000, Float64)
            track!(rep, (op,), t; policy=CPUThreadsExecutionPolicy())
            a = coordinate_arrays(rep)
            alive = [i for i in 1:2000 if all(k -> isfinite(a[k][i]), 1:6)]
            mpx = isempty(alive) ? NaN : maximum(abs(a[2][i]) for i in alive)
            mpy = isempty(alive) ? NaN : maximum(abs(a[4][i]) for i in alive)
            push!(cells, @sprintf("t%d alive %4d max|px| %-9.3g max|py| %-9.3g", t, length(alive), mpx, mpy))
        end
        dep = try @sprintf("%.3g", O._dk_design_departure(op, 3)) catch; "-" end
        println(rpad(label, 58), " | ", join(cells, " | "), " | FX1 dep(3) ", dep, " | probes both planes(3) ",
                @sprintf("%.3g", probes(op, 3)), " (1: ", @sprintf("%.3g", probes(op, 1)), ")")
    end
end

if PART in ("twins", "both")
    NT = parse(Int, get(ENV, "TW_N", "2000"))
    setprecision(BigFloat, 256)
    println("\n== twins: R2-14's set, CPU, $(NT) particles of the point's beam, 3 turns, both precisions")
    specs = Any[]
    for order in (2, 4), a in (0.3, 1.0), k1 in (1.0, -1.0, 3.0), f in (0.5, 0.95, 1.0, 1.05, 1.5)
        push!(specs, ("exact o$order a$a k1 $k1 b0/h $f", SBendSpec(L=1.0, h=a, b0=f * a, k1=k1, nst=3, integrator_order=order, bend_fringe=false)))
    end
    for order in (2, 4), k1 in (1.0, 3.0)
        push!(specs, ("straight frame b0 0.3 o$order k1 $k1", SBendSpec(L=1.0, h=0.0, b0=0.3, k1=k1, nst=3, integrator_order=order, bend_fringe=false)))
        push!(specs, ("quadrupole b0 0.05 o$order k1 $k1", QuadrupoleSpec(L=1.0, b0=0.05, k1=k1, nst=3, integrator_order=order)))
    end
    cpu = CPUThreadsExecutionPolicy()
    function tracked(el, rep, turns)
        r = O.Phase6DRep((copy(a) for a in coordinate_arrays(rep))...)
        O._cross_backend_track!(r, el, cpu, turns)
        return r
    end
    widen(rep, W) = O.Phase6DRep((W.(a) for a in coordinate_arrays(rep))...)
    function perturbed(rep, m)
        rng = Random.Xoshiro(0x0074726961676500 + UInt64(m))
        O.Phase6DRep((map(v -> rand(rng, Bool) ? nextfloat(v) : prevfloat(v), a) for a in coordinate_arrays(rep))...)
    end
    # per coordinate: largest |arm - ref| over particles finite on both, in ulps of the scale (max |scale_from|) in T
    function dist(arm, ref, ::Type{T}; scale_from=ref) where {T}
        out = Float64[]
        for k in 1:6
            a, r, s = coordinate_arrays(arm)[k], coordinate_arrays(ref)[k], coordinate_arrays(scale_from)[k]
            d = 0.0; sc = 0.0
            for i in eachindex(a)
                (isfinite(a[i]) && isfinite(r[i])) || continue
                d = max(d, Float64(abs(big(a[i]) - big(r[i]))))
                isfinite(s[i]) && (sc = max(sc, abs(Float64(s[i]))))
            end
            push!(out, sc == 0 ? (d == 0 ? 0.0 : Inf) : d / Float64(eps(T(sc))))
        end
        out
    end
    worst(v) = (k = argmax(v); (coords[k], v[k]))
    for T in (Float64, Float32), (label, spec0) in specs
        t0 = time()
        el = O._cross_backend_in_precision(spec0, T)
        base = O._contract_default_initial_rep(NT, T)
        c1 = quiet(() -> tracked(el, base, 3))
        alive = count(i -> all(k -> isfinite(coordinate_arrays(c1)[k][i]), 1:6), 1:NT)
        if alive < NT
            println(@sprintf("%-40s %-7s alive %4d/%d: a dying beam, not a rounding result (skipped)", label, T, alive, NT))
            continue
        end
        members = [perturbed(base, m) for m in 1:8]
        big_el = O._cross_backend_in_precision(el, BigFloat)
        ref = quiet(() -> tracked(big_el, widen(base, BigFloat), 3))
        dcpu = dist(c1, ref, T)
        envT = maximum(reduce(hcat, [dist(quiet(() -> tracked(el, pb, 3)), c1, T; scale_from=ref) for pb in members]); dims=2)[:]
        envX = fill(NaN, 6)
        if maximum(dcpu) > 64
            envX = maximum(reduce(hcat, [dist(quiet(() -> tracked(big_el, widen(pb, BigFloat), 3)), ref, T) for pb in members]); dims=2)[:]
        end
        wc, wd = worst(dcpu)
        k = findfirst(==(wc), coords)
        exact_ok = all(i -> dcpu[i] <= 64 * max(isnan(envX[i]) ? 1.0 : envX[i], 1.0), 1:6)
        println(@sprintf("%-40s %-7s alive %4d | CPU from exact %-8.4g %-2s | envT %s | envX %s | exact check (CPU arm) %s | 32 x max(envT,1) per coord %s | %.0f s",
                         label, T, alive, wd, wc,
                         join((@sprintf("%s %.3g", coords[i], envT[i]) for i in 1:6), " "),
                         all(isnan, envX) ? "not needed" : join((@sprintf("%s %.3g", coords[i], envX[i]) for i in 1:6), " "),
                         exact_ok ? "holds" : "FAILS", join((@sprintf("%s %.0f", coords[i], 32 * max(envT[i], 1)) for i in 1:6), " "),
                         time() - t0))
    end
end
