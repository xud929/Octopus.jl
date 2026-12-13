# numactl --cpunodebind=1 --membind=1 jl-D --project=. --threads=4 d_read.jl <Float64|Float32> <N> <cpu|both> <scan>[,<scan>...] [k/m]
# (unit D, the rounding simplification batch's fourth session, 2026-12-13; after unit F7's f7_read.jl): the rounding reader
# `_rounding_read` (witness=true: envX run on every coordinate a declaration bounds) at N particles, every turn up to the
# instance's survival turns (`_rounding_survival_turns`), on the scans below (instances built here in T). `k/m` runs the
# k-th of m interleaved shares. Per instance one header line, then per coordinate
#   COORD <T> <N> <label> | <c> d=<worst of either arm from exact> at=<turn> envX=<envX at that turn, nan: not run>
#         ratio=<worst d / (C_A(P) max(envX,1))> dsc=<worst d / max(envX,1), d where envX did not run>
#         cc=<worst CPU-CUDA> ccat=<its turn> envT=<envT at that turn, nan: not run> bounded=<exact / cpu-cuda bound or ->
# and one summary line
#   SUM <T> <N> <label> | maxratio=.. undeclaredB=<coordinates with ratio > 1 no declaration bounds> overbound=..
#       maxd=<worst d, coordinate> maxcc=<worst cc, coordinate> declared=<regimes>
# Readings do not depend on the tree's declarations (they change verdicts, not the tracking); the declared columns do.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
arms = Symbol(ARGS[3])
names = split(ARGS[4], ",")
share = length(ARGS) >= 5 ? parse.(Int, split(ARGS[5], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
beyond10 = asin(1.0e-2) * (1 + 1.0e-4)
edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)

function scan(name)
    out = Tuple{String,Any}[]
    if name == "translation"       # the translation's guard (above 0.1 mm), dense, long and strong magnets
        mags = (("quadrupole L 2.5 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                ("quadrupole L 2.5 k1 2.5 nst 8 o4, x", d -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=d)),
                ("quadrupole L 3 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=3.0, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                ("quadrupole L 2 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                ("quadrupole L 1 k1 2.5 nst 4 o2, x and y", d -> QuadrupoleSpec(L=1.0, k1=2.5, nst=4, x_offset=d, y_offset=d)),
                ("quadrupole L 3 k1 0.5 nst 8, x and y", d -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_offset=d, y_offset=d)),
                ("quadrupole L 0.4 k1 1.7 nst 2, y", d -> QuadrupoleSpec(L=0.4, k1=1.7, nst=2, y_offset=d)),
                ("sextupole L 2 k2 20 nst 4, x and y", d -> SextupoleSpec(L=2.0, k2=20.0, nst=4, x_offset=d, y_offset=d)),
                ("sextupole L 3 k2 20 nst 6, x", d -> SextupoleSpec(L=3.0, k2=20.0, nst=6, x_offset=d)),
                ("sextupole L 0.25 k2 6 nst 2, x and y", d -> SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=d, y_offset=d)),
                ("octupole L 0.5 k3 300 nst 4, x and y", d -> OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=d, y_offset=d)),
                ("octupole L 3 k3 300 nst 8, x and y", d -> OctupoleSpec(L=3.0, k3=300.0, nst=8, x_offset=d, y_offset=d)),
                ("multipole L 2 k1 0.5 k2 4 nst 4, y", d -> MultipoleSpec(L=2.0, k1=0.5, k2=4.0, nst=4, y_offset=d)),
                ("multipole L 3 k1 2 k2 20 nst 8 o4, x and y", d -> MultipoleSpec(L=3.0, k1=2.0, k2=20.0, nst=8, integrator_order=4, x_offset=d, y_offset=d)))
        for (lab, f) in mags, d in (1.0e-4 * (1 + 1.0e-6), 1.5e-4, 2.0e-4, 3.0e-4, 4.0e-4, 4.5e-4, 5.0e-4, 1.0e-3, 3.0e-3, 1.0e-2)
            push!(out, ("offset $(d): $(lab)", f(d)))
        end
    elseif name == "pitchcc"       # the pitched frame up to its 10 mrad edge: CPU against CUDA (with envT) and each arm from exact
        mags = (("sextupole L 0.25 k2 6 nst 2, x", p -> SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)),
                ("sextupole L 0.25 k2 6 nst 2, y", p -> SextupoleSpec(L=0.25, k2=6.0, nst=2, y_pitch=p)),
                ("sextupole L 1 k2 6 nst 2, x", p -> SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=p)),
                ("quadrupole L 0.4 k1 0.8 nst 2, y", p -> QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p)),
                ("quadrupole L 0.2 k1 0.05 nst 1, x and y", p -> QuadrupoleSpec(L=0.2, k1=0.05, nst=1, x_pitch=p, y_pitch=p)),
                ("quadrupole L 3 k1 0.5 nst 8, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
                ("quadrupole L 2.5 k1 2.5 nst 8 o4, x", p -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_pitch=p)),
                ("sextupole L 3 k2 20 nst 6, y", p -> SextupoleSpec(L=3.0, k2=20.0, nst=6, y_pitch=p)),
                ("octupole L 1 k3 300 nst 4, x", p -> OctupoleSpec(L=1.0, k3=300.0, nst=4, x_pitch=p)),
                ("multipole L 2 k1 0.5 k2 4 nst 4, y", p -> MultipoleSpec(L=2.0, k1=0.5, k2=4.0, nst=4, y_pitch=p)))
        for (lab, f) in mags, p in (1.0e-5, 1.0e-4, 1.0e-3, 3.0e-3, 5.0e-3, 7.0e-3, edge_in(1.0e-2))
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "pitchbeyond"   # beyond the 10 mrad edge, to 50 mrad and more
        mags = (("quadrupole L 0.4 k1 0.8 nst 2, y", p -> QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p)),
                ("sextupole L 1 k2 6 nst 2, x", p -> SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=p)),
                ("sextupole L 0.25 k2 6 nst 2, x", p -> SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)),
                ("quadrupole L 3 k1 0.5 nst 8, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
                ("octupole L 1 k3 300 nst 4, x", p -> OctupoleSpec(L=1.0, k3=300.0, nst=4, x_pitch=p)))
        for (lab, f) in mags, p in (edge_in(1.0e-2), beyond10, 0.012, 0.015, 0.02, 0.03, 0.04, 0.05, 0.07, 0.1)
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "quarter"       # the stepped body with a gradient across a quarter turn per body step (order 2: d = L / nst / 2)
        mk(L, nst, k1, a; order=2) = (d = order == 2 ? L / nst / 2 : max(abs(O._FR_D1), abs(O._FR_D2)) * L / nst; h = a / d;
                                       SBendSpec(L=L, h=h, b0=h, k1=k1, nst=nst, integrator_order=order))
        for a in (1.555, 1.56, 1.565, 1.568, 1.569, 1.5695, 1.5698, 1.5700, 1.5702, 1.5704, 1.5705, 1.5706, 1.5708, 1.5710,
                  1.5715, 1.5720, 1.5725, 1.5730, 1.575, 1.58, 1.59, 1.6)
            push!(out, ("quarter a $(a): L 1 nst 2 k1 0.1", mk(1.0, 2, 0.1, a)))
        end
    elseif name == "quarterk"      # the band's height across k1, L, nst and order at a few step angles
        for a in (1.5600, 1.5690, 1.5700, 1.5705, 1.5712, 1.5720, 1.5800), k1 in (0.0, 0.01, 0.1, 0.5, 1.0, 2.5)
            d = 1.0 / 2 / 2
            push!(out, ("quarterk a $(a): L 1 nst 2 k1 $(k1)", SBendSpec(L=1.0, h=a / d, b0=a / d, k1=k1, nst=2)))
        end
        for a in (1.5600, 1.5700, 1.5705, 1.5720), (L, nst) in ((2.0, 2), (3.0, 4), (1.0, 4), (1.0, 1))
            d = L / nst / 2
            push!(out, ("quarterk a $(a): L $(L) nst $(nst) k1 0.1", SBendSpec(L=L, h=a / d, b0=a / d, k1=0.1, nst=nst)))
        end
        for a in (1.5600, 1.5700, 1.5705, 1.5720)
            d = max(abs(O._FR_D1), abs(O._FR_D2)) * 1.0 / 2
            push!(out, ("quarterk a $(a): L 1 nst 2 o4 k1 0.1", SBendSpec(L=1.0, h=a / d, b0=a / d, k1=0.1, nst=2, integrator_order=4)))
            push!(out, ("quarterk a $(a): L 1 nst 2 kn2 0.1 (sextupole)", SBendSpec(L=1.0, h=4a, b0=4a, k2=0.1, nst=2)))
        end
    elseif name == "quarteredge"   # the band's lower edge across L, nst and k1 (order 2), and order 4
        cfgs = ((1.0, 2, 0.1, 2), (1.0, 4, 0.1, 2), (3.0, 4, 0.1, 2), (1.0, 1, 0.1, 2), (2.0, 2, 0.1, 2), (1.0, 2, 1.0e-4, 2),
                (1.0, 2, 2.5, 2), (1.0, 8, 0.1, 2), (1.0, 2, 0.1, 4), (3.0, 4, 0.1, 4))
        for (L, nst, k1, order) in cfgs, a in (1.5600, 1.5650, 1.5680, 1.5690, 1.5694, 1.5696, 1.5698, 1.5699, 1.56995, 1.5700)
            d = order == 2 ? L / nst / 2 : max(abs(O._FR_D1), abs(O._FR_D2)) * L / nst
            push!(out, ("quarteredge a $(a): L $(L) nst $(nst) k1 $(k1) o$(order)", SBendSpec(L=L, h=a / d, b0=a / d, k1=k1, nst=nst, integrator_order=order)))
        end
    elseif name == "quarterhigh"   # above the band: to the half turn and beyond, order 2 and 4
        cfgs = ((1.0, 2, 0.1, 2), (1.0, 1, 0.1, 2), (3.0, 4, 0.1, 2), (1.0, 2, 2.5, 2), (1.0, 2, 0.1, 4), (3.0, 4, 0.1, 4))
        for (L, nst, k1, order) in cfgs, a in (1.58, 1.59, 1.6, 1.62, 1.65, 1.7, 1.8, 2.0, 2.5, 3.0, 3.1, 3.14, 3.2)
            d = order == 2 ? L / nst / 2 : max(abs(O._FR_D1), abs(O._FR_D2)) * L / nst
            push!(out, ("quarterhigh a $(a): L $(L) nst $(nst) k1 $(k1) o$(order)", SBendSpec(L=L, h=a / d, b0=a / d, k1=k1, nst=nst, integrator_order=order)))
        end
    elseif name == "kickonset" || name == "kickonsetlow"   # the kicked body's B below the quarter turn (the reviewer's RV3-5: from 1.553), dense
        cfgs = ((1.0, 2, 0.1, 2, false), (1.0, 4, 0.1, 2, false), (1.0, 8, 0.1, 2, false), (1.0, 16, 0.1, 2, false),
                (3.0, 4, 0.1, 2, false), (1.0, 1, 0.1, 2, false), (1.0, 2, 2.5, 2, false), (1.0, 2, 0.1, 4, false),
                (1.0, 2, 0.1, 2, true))
        angles = name == "kickonset" ? (1.40, 1.45, 1.48, 1.50, 1.52, 1.53, 1.54, 1.545, 1.55, 1.553, 1.555, 1.558) :
                 (0.6, 0.8, 1.0, 1.1, 1.2, 1.25, 1.3, 1.35)
        for (L, nst, k, order, sext) in cfgs, a in angles
            d = order == 2 ? L / nst / 2 : max(abs(O._FR_D1), abs(O._FR_D2)) * L / nst
            spec = sext ? SBendSpec(L=L, h=a / d, b0=a / d, k2=k, nst=nst, integrator_order=order) :
                          SBendSpec(L=L, h=a / d, b0=a / d, k1=k, nst=nst, integrator_order=order)
            push!(out, ("kickonset a $(a): L $(L) nst $(nst) $(sext ? "k2" : "k1") $(k) o$(order)", spec))
        end
    elseif name == "kickedge"      # the kicked body's documented edge: step angles 0.4 to 0.6 at 2, 8 and 16 steps
        for nst in (2, 8, 16), a in (0.4, 0.5, 0.6)
            d = 1.0 / nst / 2
            push!(out, ("kickedge a $(a): L 1.0 nst $(nst) k1 0.1 o2", SBendSpec(L=1.0, h=a / d, b0=a / d, k1=0.1, nst=nst)))
        end
    elseif name == "kicktotal"     # the kicked body's B by its total angle per pass and its step count (the reviewer's RV3-5, 8b0be643)
        for th in (0.5, 1.0, 2.0, 3.0, 4.0, 6.0, 8.0, 12.424), nst in (2, 4, 8, 11, 16, 20, 24, 31)
            push!(out, ("kicktotal angle $(th) per pass: L 1.0 nst $(nst) k1 0.1 o2", SBendSpec(L=1.0, h=th, b0=th, k1=0.1, nst=nst)))
        end
    elseif name == "kickrow"       # the set's row inside the kicked bodies' documented edge
        push!(out, ("sbend stepped with a gradient, 3 rad per pass in 8 steps", SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=8)))
    elseif name == "manysteps"     # py across the many-steps declaration's regime (the reviewer's RV3-5 reading (2))
        dk(; kw...) = SBendSpec(; bend_model=:drift_kick, kw...)
        push!(out, ("manysteps reviewer: L 1 h 76.8 k1 0.1 nst 64 o2 (0.6 rad per step)", SBendSpec(L=1.0, h=76.8, b0=76.8, k1=0.1, nst=64)))
        for (lab, f) in (("exact L 1 angle 0.3 k1 0.5", n -> SBendSpec(L=1.0, angle=0.3, k1=0.5, nst=n)),
                         ("exact L 3 angle 0.3 k1 0.2 o4", n -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=n, integrator_order=4)),
                         ("exact L 1 angle 3.0 k1 0.1", n -> SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=n)),
                         ("dk L 2 angle 0.4 k1 0.5 o4", n -> dk(L=2.0, angle=0.4, k1=0.5, nst=n, integrator_order=4)),
                         ("dk L 1 angle 0.1 o4", n -> dk(L=1.0, angle=0.1, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.2 k2 10 o4", n -> dk(L=2.0, angle=0.2, k2=10.0, nst=n, integrator_order=4))),
            n in (20, 32, 48, 64)
            push!(out, ("manysteps nst $(n): $(lab)", f(n)))
        end
    elseif name == "rows"          # unit D's candidate rows of the set
        push!(out, ("quadrupole of 2.5 m, k1 2.5, order 4, at x and y offsets 0.45 mm (F7)",
                    QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=0.45e-3, y_offset=0.45e-3)))
        push!(out, ("exact sbend of 3 m, 0.3 rad, k1 1, 48 steps, order 4, surviving 2 turns (RV2-10)",
                    SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4)))
        push!(out, ("sextupole of 0.25 m pitched by 10 mrad in y", SextupoleSpec(L=0.25, k2=6.0, nst=2, y_pitch=edge_in(1.0e-2))))
        push!(out, ("sextupole of 0.25 m pitched by 10 mrad in x", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=edge_in(1.0e-2))))
        push!(out, ("stepped body with a gradient at 1.5705 rad per body step (F2)", SBendSpec(L=1.0, h=6.282, b0=6.282, k1=0.1, nst=2)))
    elseif name == "survival2"     # lattice magnets surviving fewer than 3 turns inside a declaration's guard (RV2-10)
        for nst in (40, 48, 56, 64, 80), k1 in (0.8, 1.0, 1.2)
            push!(out, ("survival2 exact sbend L 3 angle 0.3 k1 $(k1) nst $(nst) o4", SBendSpec(L=3.0, angle=0.3, k1=k1, nst=nst, integrator_order=4)))
            push!(out, ("survival2 dk sbend L 3 angle 0.3 k1 $(k1) nst $(nst) o4", SBendSpec(L=3.0, angle=0.3, k1=k1, nst=nst, integrator_order=4, bend_model=:drift_kick)))
        end
        for nst in (24, 32, 40), k1 in (1.5, 2.5)
            push!(out, ("survival2 exact sbend L 2.5 angle 0.2 k1 $(k1) nst $(nst) o4", SBendSpec(L=2.5, angle=0.2, k1=k1, nst=nst, integrator_order=4)))
        end
    elseif name == "translationq"  # the translation's strong quadrupoles (the suite's N)
        for (lab, f) in (("quadrupole L 2.5 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                         ("quadrupole L 3 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=3.0, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                         ("quadrupole L 2 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                         ("quadrupole L 2.5 k1 3 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.5, k1=3.0, nst=8, integrator_order=4, x_offset=d, y_offset=d))),
            d in (2.0e-4, 4.5e-4, 1.0e-3, 2.0e-3, 3.0e-3)
            push!(out, ("offset $(d): $(lab)", f(d)))
        end
    elseif name == "curvedoffset"  # the misaligned curved element without a pitch: offsets alone (x, y, z) on curved bodies
        mags = (("sbend L 1 angle 0.1 nst 2", kw -> SBendSpec(; L=1.0, angle=0.1, nst=2, kw...)),
                ("sbend L 1 angle 0.3 k1 0.5 nst 4", kw -> SBendSpec(; L=1.0, angle=0.3, k1=0.5, nst=4, kw...)),
                ("sbend L 3 angle 0.3 k1 0.2 nst 8 o4", kw -> SBendSpec(; L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, kw...)),
                ("sbend L 1.1 angle 0.198 faces 0.1", kw -> SBendSpec(; L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4, kw...)),
                ("dk sbend L 1 angle 0.1 nst 4", kw -> SBendSpec(; L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, kw...)),
                ("sbend L 0.5 angle 1e-3", kw -> SBendSpec(; L=0.5, angle=1.0e-3, kw...)))
        for (lab, f) in mags, (ol, kw) in (("x_offset 1e-7", (x_offset=1.0e-7,)), ("x_offset 1e-5", (x_offset=1.0e-5,)),
                                          ("x_offset 1e-4", (x_offset=1.0e-4,)), ("y_offset 1e-4", (y_offset=1.0e-4,)),
                                          ("x_offset 1e-3", (x_offset=1.0e-3,)), ("x and y offsets 1e-2", (x_offset=1.0e-2, y_offset=1.0e-2)),
                                          ("z_offset 1e-3", (z_offset=1.0e-3,)))
            push!(out, ("curved offset $(ol): $(lab)", f(kw)))
        end
    elseif name == "declset"       # the set's declared single-op instances (their declaration read; the bound against X's)
        for r in with_logger(() -> O._rounding_instances(T), NullLogger())
            ops = O._rounding_compiled_ops(r.element)
            dec = O._rounding_declared_of(ops, T, O._rounding_spec_count(r.element))
            dec.declared === nothing && continue
            push!(out, ("set: " * r.label, r.element))
        end
    else
        error("no scan $(name)")
    end
    return out
end

todo = reduce(vcat, scan.(names))
todo = todo[share[1]:share[2]:end]
tree, dirty = try
    (readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`),
     isempty(readchomp(`git -C $(pkgdir(Octopus)) status --porcelain src`)) ? "" : " (src/ modified in the working tree)")
catch
    ("an archive copy at $(pkgdir(Octopus))", "")
end
println("# tree $(tree)$(dirty); $(T): $(length(todo)) instances, N $(N), arms $(arms), scans $(join(names, ",")), share $(share[1])/$(share[2]), CUDA ",
        cuda === nothing ? "inactive" : "active", ", threads $(Threads.nthreads())"); flush(stdout)
t_all = time()
for (label, spec) in todo
    el = spec isa O.AbstractTrackOp || spec isa Tuple ? spec : P(spec)
    turns = O._rounding_survival_turns(el)
    t0 = time()
    res = try
        turns >= 1 || error("survives no pass")
        with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=turns, arms=cuda === nothing ? :cpu : :both, cuda=cuda, n=N, witness=true)
        end
    catch err
        println("THREW ", label, ": ", first(sprint(showerror, err), 300)); flush(stdout)
        continue
    end
    d = res.declared
    # the suite's verdict (`_rounding_verdict`: the losses no aperture stopped included, the fourth session's reviewer)
    vd = O._rounding_verdict(res; row_turns=turns)
    alive = join(("t$(t) $(res.alive[t])" for t in sort!(collect(keys(res.alive)))), " ")
    @printf("%s %-80s %d turns %6.1f s alive %s declared: %s\n", vd.green ? "ok  " : "RED ", label, turns,
            time() - t0, alive, d === nothing ? (isempty(res.members) ? "none" : "members $(length(res.members))") : d.regime)
    foreach(v -> println("      RED ", first(v, 300)), vd.reasons)
    maxr = 0.0; undeclared = Symbol[]; over = String[]; md = (0.0, :none); mc = (0.0, :none)
    for c in O._COORDINATE_NAMES
        wd = 0.0; at = 0; wr = 0.0; wc = 0.0; ccat = 0; we = NaN; wt = NaN; dsc = 0.0
        for row in res.rows
            row.c == c || continue
            v = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda)
            e = isnan(row.envX) ? 1.0 : max(row.envX, 1.0)
            v > wd && (wd = v; at = row.t; we = row.envX)
            wr = max(wr, v / (row.C_A * e))
            dsc = max(dsc, v / e)
            q = isnan(row.cc) ? 0.0 : row.cc
            q > wc && (wc = q; ccat = row.t; wt = row.envT)
        end
        b = d !== nothing && c in d.coordinates ? O._declared_exact(d, T, c) : nothing
        bc = d !== nothing && c in d.coordinates ? O._declared_cpu_cuda(d, T, c) : nothing
        maxr = max(maxr, wr)
        wd > md[1] && (md = (wd, c)); wc > mc[1] && (mc = (wc, c))
        wr > 1 && b === nothing && push!(undeclared, c)
        b !== nothing && wd > b && push!(over, "$(c) $(round(wd; sigdigits=4)) > $(b)")
        bc !== nothing && wc > bc && push!(over, "$(c) cc $(round(wc; sigdigits=4)) > $(bc)")
        @printf("COORD %s %d %s | %s d=%.4g at=%d envX=%.4g ratio=%.4g dsc=%.4g cc=%.4g ccat=%d envT=%.4g bounded=%s/%s\n", T, N, label, c,
                wd, at, we, wr, dsc, wc, ccat, wt, something(b, "-"), something(bc, "-"))
    end
    @printf("SUM %s %d %s | maxratio=%.3f undeclaredB=%s overbound=%s maxd=%.4g %s maxcc=%.4g %s declared=%s\n", T, N, label, maxr,
            isempty(undeclared) ? "none" : join(undeclared, ","), isempty(over) ? "none" : join(over, "; "), md[1], md[2], mc[1], mc[2],
            d === nothing ? "none" : join((c.regime for c in O._declared_causes(d)), " || "))
    flush(stdout)
end
@printf("# %.2f min\n", (time() - t_all) / 60)
