# R1 probe: dump BigFloat (256) references and Float64/Float32 CPU outputs of the bend kernel and of
# drift-kick / exact elements, on the tree whose Octopus is loaded; compare.jl reads two dumps.
using Octopus
const O = Octopus
out = ARGS[1]
setprecision(BigFloat, 256)
get(ENV, "R1_OVERRIDE", "") == "1" && include(joinpath(@__DIR__, "override.jl"))
const FILT = Regex(get(ENV, "R1_FILTER", "."))
# beams: the point's (small), a scaled one, and single extreme particles
function beams()
    b = O._contract_default_initial_rep(120, Float64)
    small = [Tuple(getfield(b, k)[i] for k in (:x, :px, :y, :py, :z, :pz)) for i in 1:120]
    big_ = [(100v[1], 150v[2], 100v[3], 130v[4], v[5], 20v[6]) for v in small]
    wild = [(0.0, 0.3, 0.0, 0.0, 0.0, 0.0), (0.0, -0.3, 0.0, 0.0, 0.0, 0.0), (1e-3, 1e-3, 0.0, 0.0, 0.0, -0.3),
            (1e-3, 1e-3, 0.0, 0.0, 0.0, 0.5), (0.0, 0.0, 0.0, 0.4, 0.0, 0.0), (0.05, 0.1, -0.02, 0.05, 0.0, 0.1),
            (-0.5, 0.0, 0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (-0.0, -0.0, -0.0, -0.0, -0.0, -0.0),
            (0.0, 0.69, 0.0, 0.0, 0.0, -0.3), (0.0, -0.69, 0.0, 0.0, 0.0, -0.3), (0.0, 0.95, 0.0, 0.2, 0.0, 0.0),
            (2e-3, -1e-3, 1e-3, 5e-4, 0.0, -0.05), (0.0, 0.0, 0.0, 0.0, 0.0, 1e-12), (1e-9, 1e-9, 0.0, 0.0, 0.0, 0.0)]
    return vcat(small, big_, wild)
end
const P = beams()
# kernel instances: (label, h, b0, L)
kern = Tuple{String,Float64,Float64,Float64}[]
for (h, b0) in ((0.3, 0.3), (1e-3, 1e-3), (1e-5, 1e-5), (1e-9, 1e-9), (2e-12, 2e-12),
                (0.3, 0.16), (0.3, 0.1500001), (0.3, 0.1499999), (0.3, 0.14), (0.3, 0.6), (0.3, 0.59), (0.3, -0.3),
                (0.3, -0.16), (0.3, -0.14), (-0.3, 0.3), (-0.3, -0.3), (0.0, 0.3), (0.0, -1e-9), (0.0, 1e-12),
                (2e-5, 1.1e-5), (2e-5, 0.9e-5), (2e-5, -0.9e-5), (0.3, 1e-4), (0.3, 1e-12), (0.3, -1e-12),
                (1.0, 1.4), (1.0, 0.45), (0.18, 1e-12)),
    L in (0.5, 2.0, -0.4)
    push!(kern, ("kernel h=$h b0=$b0 L=$L", h, b0, L))
end
# near and past the quarter turn per step (cfree branch edge), both b0 regimes
for (h, b0, L) in ((1.0, 1.0, 1.55), (1.0, 1.0, 1.6), (1.0, 0.4, 1.55), (1.0, 0.4, 1.6), (1.0, 1.0, -1.55))
    push!(kern, ("kernel h=$h b0=$b0 L=$L", h, b0, L))
end
# element instances
elem = Tuple{String,Any}[
    ("dk triage faces", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
    ("dk angle -0.1", SBendSpec(L=1.0, angle=-0.1, nst=4, bend_model=:drift_kick)),
    ("dk angle 1.0 nst1", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick, bend_fringe=false)),
    ("dk angle 0.3 nst7 o4", SBendSpec(L=1.0, angle=0.3, nst=7, integrator_order=4, bend_model=:drift_kick)),
    ("dk angle 0.3 nst1 o4", SBendSpec(L=1.0, angle=0.3, nst=1, integrator_order=4, bend_model=:drift_kick)),
    ("dk h0.1 b0 0.06", SBendSpec(L=1.0, h=0.1, b0=0.06, nst=4, bend_model=:drift_kick)),
    ("dk h0.1 b0 0.149", SBendSpec(L=1.0, h=0.1, b0=0.149, nst=4, bend_model=:drift_kick)),
    ("dk h0.1 b0 -0.1 (out)", SBendSpec(L=1.0, h=0.1, b0=-0.1, nst=4, bend_model=:drift_kick)),
    ("dk h-0.1 b0 -0.1", SBendSpec(L=1.0, h=-0.1, b0=-0.1, nst=4, bend_model=:drift_kick)),
    ("dk k1 k2 ks1 skew dipole", SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, ks=(0.01,), nst=4, bend_model=:drift_kick)),
    ("dk ks1 only (curved pot)", SBendSpec(L=1.0, angle=0.1, ks=(0.01,), nst=4, bend_model=:drift_kick)),
    ("dk k1 o4 curved_order 2", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, curved_order=2, bend_model=:drift_kick)),
    ("dk k1 curved_order 1", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, curved_order=1, bend_model=:drift_kick)),
    ("dk angle 1e-9", SBendSpec(L=0.5, angle=1.0e-9, nst=4, bend_model=:drift_kick)),
    ("dk angle 1e-9 faces 0.05", SBendSpec(L=0.5, angle=1.0e-9, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
    ("dk angle 1e-5 o4", SBendSpec(L=0.5, angle=1.0e-5, nst=2, integrator_order=4, bend_model=:drift_kick)),
    ("dk angle 1e-12", SBendSpec(L=0.5, angle=1.0e-12, nst=2, bend_model=:drift_kick)),
    ("dk sad faces", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.03, fint1=0.5, hgap1=0.02, bend_fringe_model=:sad)),
    ("multipole h0.1 K0 0.1 ks0 0.01", MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 0.2), ks=(0.01,), nst=4)),
    ("quad h0.05 K0 0.05 k1 1.7", QuadrupoleSpec(L=0.4, h=0.05, kn=(0.05, 1.7), nst=4)),
    ("exact 1e-9 faces", SBendSpec(L=0.5, angle=1.0e-9, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
    ("exact 1e-7 nst4 o4", SBendSpec(L=1.0, angle=1.0e-7, nst=4, integrator_order=4)),
    ("exact 0.1 k1 o4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4)),
    ("exact h0.3 b0 0.14 L2 nst3", SBendSpec(L=2.0, h=0.3, b0=0.14, nst=3)),
    ("exact h0.3 b0 0.16 L2 o4", SBendSpec(L=2.0, h=0.3, b0=0.16, nst=2, integrator_order=4)),
    ("exact rbend-like h0 b0 0.05", SBendSpec(L=1.0, h=0.0, b0=0.05, nst=4)),
    ("quad b0 0.01 o4", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
    ("sext b0 -0.02", SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3)),
    ("exact angle 1.5 nst1", SBendSpec(L=1.0, angle=1.5, nst=1)),
    ("exact angle 3.0 nst2", SBendSpec(L=2.0, angle=3.0, nst=2)),
]
fmt(v::BigFloat) = string(v)
fmt(v) = repr(v)
open(out, "w") do io
    for (lbl, h, b0, L) in kern, T in (Float64, Float32)
        occursin(FILT, lbl) || continue
        hT, bT, LT = T(h), T(b0), T(L)
        for (i, p) in enumerate(P)
            pT = T.(p)
            r = try O._lattice_bend(big(hT), big(bT), big(LT), big.(pT)...) catch e; ntuple(_ -> big(NaN), 6) end
            f = try O._lattice_bend(hT, bT, LT, pT...) catch e; ntuple(_ -> T(Inf), 6) end
            println(io, lbl, "|", T, "|", i, "|", join(fmt.(r), ","), "|", join(fmt.(f), ","))
        end
    end
    for (lbl, spec) in elem, T in (Float64, Float32)
        occursin(FILT, lbl) || continue
        specT = O._cross_backend_in_precision(spec, T)
        op = compile_runtime(specT)
        opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
        typeof(opB).parameters[2] === BigFloat || error("not BigFloat: $lbl")
        println(io, "#ROUTE ", lbl, " ", T, " ", typeof(op).parameters[end], " big ", typeof(opB).parameters[end])
        for (i, p) in enumerate(P)
            pT = T.(p)
            r = try opB(big.(pT)...) catch e; ntuple(_ -> big(NaN), 6) end
            f = try op(pT...) catch e; ntuple(_ -> T(Inf), 6) end
            println(io, lbl, "|", T, "|", i, "|", join(fmt.(r), ","), "|", join(fmt.(f), ","))
        end
    end
end
println("dumped ", out)
