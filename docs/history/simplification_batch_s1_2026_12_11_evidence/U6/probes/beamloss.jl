# U6 probe: the three order-4 FX1b magnets whose on-momentum probe lives 100 passes under both models while the
# drift-kick model loses beam particles the twin keeps (kernel loss, the beam-only truth): the pass of each model's
# first beam loss, the lost particles' pz and amplitudes, and the probe (a, 0, a, 0, 0, d) off momentum.
# run: jl-U6 --project=. beamloss.jl
include(joinpath(@__DIR__, "lib.jl"))
dkspec(; angle, nst, k1, kfac, order=4) = MultipoleSpec(L=1.0, h=angle, kn=k1 == 0 ? (kfac * angle,) : (kfac * angle, k1), nst=nst, integrator_order=order)
exspec(; angle, nst, k1, kfac, order=4) = MultipoleSpec(L=1.0, h=angle, b0=kfac * angle, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=order)
function firstloss(op, n, passes)
    rep = O._contract_default_initial_rep(n, Float64)
    x0 = coordinate_arrays(O._contract_default_initial_rep(n, Float64))
    first = 0; lost = Int[]
    for t in 1:passes
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy(threads=1))
        x = coordinate_arrays(rep)
        l = [i for i in 1:n if !all(k -> isfinite(x[k][i]), 1:6)]
        if !isempty(l) && first == 0
            first = t; lost = l
        end
    end
    pzs = [x0[6][i] for i in lost]; zs = [x0[5][i] for i in lost]
    return first, length(lost), isempty(pzs) ? NaN : minimum(pzs), isempty(pzs) ? NaN : maximum(pzs), isempty(zs) ? NaN : maximum(abs, zs)
end
function probe6(op, v; npass=100)
    for k in 1:npass
        v = pass(op, v)
        any(x -> !isfinite(x), v) && return k
    end
    return 0
end
for kw in ((angle=0.6, nst=2, k1=-1.0, kfac=1.01), (angle=1.2, nst=2, k1=-3.0, kfac=1.01), (angle=0.8, nst=1, k1=-1.0, kfac=1.01))
    op = bare(build(dkspec(; kw...))); tw = bare(build(exspec(; kw...)))
    println(kw)
    println("   dk first beam loss (pass, n lost then, pz min/max of those, max |z|): ", firstloss(op, 400, 100), "  twin: ", firstloss(tw, 400, 100))
    for d in (-5e-4, 5e-4, -1e-3, 1e-3), z in (0.0, 1e-2)
        println("   probe (1e-4, 0, 1e-4, 0, $z, $d): dk ", probe6(op, (1e-4, 0.0, 1e-4, 0.0, z, d)), " twin ", probe6(tw, (1e-4, 0.0, 1e-4, 0.0, z, d)))
    end
end
