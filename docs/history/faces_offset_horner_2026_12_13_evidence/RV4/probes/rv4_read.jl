# numactl --cpunodebind=1 --membind=1 jl-RV4 --project=<tree> --threads=4 rv4_read.jl <Float64|Float32> <N> <cpu|both> <scan>[,<scan>...] [k/m]
# (reviewer RV4, the faces' offset and Horner loop session, 2026-12-13): unit P's p_read.jl (the fourth session's
# `P/probes/p_read.jl`, its reading and printing unchanged) on the review's own scans of unit F's change: the geometry
# F's red-first test and P's scans did not use (straight magnets to 30 m, z offsets alone, pitch with roll, offsets with
# pitch, `:madx` with `ref_tilt`, misaligned beam lines, long bends), each read by the rounding reader `_rounding_read`
# (witness=true) at N particles, every turn up to the instance's survival turns, and judged as the suite judges it
# (`_rounding_verdict`). Per instance a header line (ok / RED, the declaration), per coordinate a COORD line (d, the worst
# either arm from exact; ratio, d over C_A(P) max(envX, 1); cc and its G ratio; the bound declared on the tree read) and a
# SUM line. Readings do not depend on the tree's declarations; the verdicts and the declared columns do.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
arms = Symbol(ARGS[3])
names = split(ARGS[4], ",")
share = length(ARGS) >= 5 ? parse.(Int, split(ARGS[5], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)

# the dense pitch grid, through the 2^-15 and 2^-14 binades (unit F's thresholds and P's), to 20 mrad
const PDENSE = (1.0e-9, 1.0e-8, 1.0e-7, 3.0e-7, 1.0e-6, 3.0e-6, 1.0e-5, 2.0e-5, 2.5e-5, 2.9e-5, 3.0e-5, 3.04e-5,
                3.06e-5, 3.2e-5, 3.5e-5, 4.0e-5, 4.5e-5, 5.0e-5, 5.5e-5, 6.0e-5, 6.1e-5, 6.2e-5, 7.0e-5, 1.0e-4, 1.5e-4,
                2.0e-4, 3.0e-4, 5.0e-4, 1.0e-3, 2.0e-3, 5.0e-3)
const PSPARSE = (1.0e-8, 1.0e-6, 2.9e-5, 3.04e-5, 4.0e-5, 6.2e-5, 1.0e-4, 1.0e-3)
function scan(name)
    out = Tuple{String,Any}[]
    if name == "long"             # straight magnets of 10 to 30 m (P measured to 10 m), in x, in y and in both
        for (lab, f) in (("quadrupole L 10 k1 0.05 nst 16, x and y", p -> QuadrupoleSpec(L=10.0, k1=0.05, nst=16, x_pitch=p, y_pitch=p)),
                         ("quadrupole L 20 k1 0.02 nst 24, x", p -> QuadrupoleSpec(L=20.0, k1=0.02, nst=24, x_pitch=p)),
                         ("quadrupole L 30 k1 0.01 nst 32, y", p -> QuadrupoleSpec(L=30.0, k1=0.01, nst=32, y_pitch=p)),
                         ("sextupole L 20 k2 0.5 nst 16, x and y", p -> SextupoleSpec(L=20.0, k2=0.5, nst=16, x_pitch=p, y_pitch=p)),
                         ("drift L 30, x and y", p -> DriftSpec(L=30.0, x_pitch=p, y_pitch=-p))),
            p in (PDENSE..., edge_in(1.0e-2))
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "dense"        # P's strongest straight magnets (to 3 m) on the dense grid
        for (lab, f) in (("quadrupole L 3 k1 0.5 nst 8, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
                         ("quadrupole L 2.5 k1 2.5 nst 8 o4, x", p -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_pitch=p)),
                         ("sextupole L 3 k2 20 nst 6, y", p -> SextupoleSpec(L=3.0, k2=20.0, nst=6, y_pitch=p)),
                         ("octupole L 3 k3 300 nst 8, x and y", p -> OctupoleSpec(L=3.0, k3=300.0, nst=8, x_pitch=p, y_pitch=p)),
                         ("multipole L 3 k1 2 k2 20 nst 8 o4, x and y", p -> MultipoleSpec(L=3.0, k1=2.0, k2=20.0, nst=8, integrator_order=4, x_pitch=p, y_pitch=p))),
            p in (PDENSE..., edge_in(1.0e-2))
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "zoff"         # a z offset alone, and with a small pitch (the faces' z formed from L/2 + dz)
        for (lab, f) in (("quadrupole L 0.4 k1 0.8 nst 2", kw -> QuadrupoleSpec(; L=0.4, k1=0.8, nst=2, kw...)),
                         ("quadrupole L 3 k1 0.5 nst 8", kw -> QuadrupoleSpec(; L=3.0, k1=0.5, nst=8, kw...)),
                         ("quadrupole L 10 k1 0.05 nst 16", kw -> QuadrupoleSpec(; L=10.0, k1=0.05, nst=16, kw...)),
                         ("quadrupole L 30 k1 0.01 nst 32", kw -> QuadrupoleSpec(; L=30.0, k1=0.01, nst=32, kw...)),
                         ("octupole L 3 k3 300 nst 8", kw -> OctupoleSpec(; L=3.0, k3=300.0, nst=8, kw...))),
            (ol, kw) in (("z_offset 1e-6", (z_offset=1.0e-6,)), ("z_offset 1e-3", (z_offset=1.0e-3,)),
                         ("z_offset 1e-2", (z_offset=1.0e-2,)), ("z_offset 1e-3 madx", (z_offset=1.0e-3, misalign_convention=:madx)),
                         ("z_offset 1e-3 pitch xy 1e-6", (z_offset=1.0e-3, x_pitch=1.0e-6, y_pitch=1.0e-6)),
                         ("z_offset 1e-3 pitch xy 1e-3", (z_offset=1.0e-3, x_pitch=1.0e-3, y_pitch=1.0e-3)))
            push!(out, ("offset $(ol): $(lab)", f(kw)))
        end
    elseif name == "mixed"        # pitch with roll, with offsets below the translation's 0.1 mm, madx with ref_tilt
        for (lab, f) in (("quadrupole L 3 k1 0.5 nst 8", kw -> QuadrupoleSpec(; L=3.0, k1=0.5, nst=8, kw...)),
                         ("octupole L 3 k3 300 nst 8", kw -> OctupoleSpec(; L=3.0, k3=300.0, nst=8, kw...)),
                         ("quadrupole L 10 k1 0.05 nst 16", kw -> QuadrupoleSpec(; L=10.0, k1=0.05, nst=16, kw...))),
            p in PSPARSE,
            (ml, kw) in (("roll 0.3", (x_pitch=p, y_pitch=0.6p, tilt=0.3)),
                         ("roll 1e-3 madx", (x_pitch=-p, y_pitch=p, tilt=1.0e-3, misalign_convention=:madx)),
                         ("offsets 5e-5 dz 1e-4", (x_pitch=p, y_pitch=p, x_offset=5.0e-5, y_offset=-5.0e-5, z_offset=1.0e-4)),
                         ("madx ref_tilt 0.3", (x_pitch=p, y_pitch=0.5p, x_offset=5.0e-5, ref_tilt=0.3, misalign_convention=:madx)),
                         ("bmad ref_tilt 0.3", (x_pitch=p, y_pitch=0.5p, ref_tilt=0.3)))
            push!(out, ("pitch $(p) $(ml): $(lab)", f(kw)))
        end
    elseif name == "girder"       # misaligned beam lines (`_misalign_frames_from`): straight, long straight, curved
        for (lab, f) in (("girder straight 3.5 m (quads, drifts)", kw -> BeamLine("G", QuadrupoleSpec(L=1.0, k1=0.3, nst=4), DriftSpec(L=0.5),
                                                                                  QuadrupoleSpec(L=1.0, k1=-0.3, nst=4), DriftSpec(L=1.0); kw...)),
                         ("girder straight 20 m (quads, drifts)", kw -> BeamLine("G", DriftSpec(L=8.0), QuadrupoleSpec(L=2.0, k1=0.3, nst=4),
                                                                                 DriftSpec(L=8.0), QuadrupoleSpec(L=2.0, k1=-0.3, nst=4); kw...)),
                         ("girder curved 3 m (bends 0.05, 0.1)", kw -> BeamLine("G", SBendSpec(L=1.0, angle=0.05, nst=4), DriftSpec(L=0.5),
                                                                                SBendSpec(L=1.5, angle=0.1, nst=4); kw...))),
            p in PSPARSE, (ml, kw) in (("xy", (x_pitch=p, y_pitch=p)), ("xy madx", (x_pitch=p, y_pitch=p, misalign_convention=:madx)))
            push!(out, ("pitch $(p) $(ml): $(lab)", f(kw)))
        end
    elseif name == "girderoff"    # a misaligned beam line holding bends, no pitch: an offset, a roll (the curved element's
                                  # cause guards a misaligned lattice magnet with h != 0, not a line whose members bend)
        for (lab, f) in (("girder curved 3 m (bends 0.05, 0.1)", kw -> BeamLine("G", SBendSpec(L=1.0, angle=0.05, nst=4), DriftSpec(L=0.5),
                                                                                SBendSpec(L=1.5, angle=0.1, nst=4); kw...)),
                         ("girder of one bend 1 m 0.1", kw -> BeamLine("G", SBendSpec(L=1.0, angle=0.1, nst=4); kw...)),
                         ("bend 1 m 0.1 itself", kw -> SBendSpec(; L=1.0, angle=0.1, nst=4, kw...))),
            (ml, kw) in (("x_offset 1e-7", (x_offset=1.0e-7,)), ("x_offset 1e-4", (x_offset=1.0e-4,)), ("y_offset 1e-4", (y_offset=1.0e-4,)),
                         ("z_offset 1e-3", (z_offset=1.0e-3,)), ("tilt 0.01", (tilt=0.01,)), ("x_offset 1e-4 madx", (x_offset=1.0e-4, misalign_convention=:madx)))
            push!(out, ("$(ml): $(lab)", f(kw)))
        end
    elseif name == "beyond"       # beyond the pitched frame's 10 mrad edge: unit F's new beyond row (a 1 cm quadrupole), the
                                  # old rows (0.4 m quadrupole, 1 m sextupole), a 0.25 m sextupole at 50 mrad
        for (lab, sp) in (("quadrupole of 1 cm y_pitch 0.0101", QuadrupoleSpec(L=0.01, k1=0.8, nst=1, y_pitch=0.0101)),
                          ("quadrupole L 0.4 k1 0.8 nst 2 y_pitch 0.0101", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=0.0101)),
                          ("sextupole L 1 k2 6 nst 2 x_pitch 0.0101", SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=0.0101)),
                          ("sextupole L 0.25 k2 6 nst 2 y_pitch 0.05", SextupoleSpec(L=0.25, k2=6.0, nst=2, y_pitch=0.05)),
                          ("quadrupole of 1 cm y_pitch 0.0099 (inside)", QuadrupoleSpec(L=0.01, k1=0.8, nst=1, y_pitch=0.0099)))
            push!(out, ("beyond: " * lab, sp))
        end
    elseif name == "girderpatch"  # a misaligned beam line whose design axes turn through a patch, no bend (the curved
                                  # cause's `_holds_bend` reads bends only): an offset, a pitch, a roll
        for (lab, f) in (("girder of quad, patch angle_y 0.05, quad", kw -> BeamLine("G", QuadrupoleSpec(L=1.0, k1=0.3, nst=4), DriftSpec(L=0.4),
                                                                                    PatchSpec(angle_y=0.05, dz=0.01), QuadrupoleSpec(L=1.0, k1=-0.3, nst=4); kw...)),),
            (ml, kw) in (("x_offset 1e-7", (x_offset=1.0e-7,)), ("x_offset 1e-4", (x_offset=1.0e-4,)), ("tilt 0.01", (tilt=0.01,)),
                         ("pitch xy 1e-6", (x_pitch=1.0e-6, y_pitch=1.0e-6)), ("x_offset 1e-4 madx", (x_offset=1.0e-4, misalign_convention=:madx)))
            push!(out, ("$(ml): $(lab)", f(kw)))
        end
    elseif name == "alignedbends" # unit D's curved bodies aligned (their own readings, beside `curvedoffset`'s misaligned)
        for (lab, sp) in (("sbend L 0.5 angle 1e-3", SBendSpec(L=0.5, angle=1.0e-3)),
                          ("dk sbend L 1 angle 0.1 nst 4", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
                          ("sbend L 1 angle 0.1 nst 2", SBendSpec(L=1.0, angle=0.1, nst=2)),
                          ("sbend L 1.1 angle 0.198 faces 0.1", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4)),
                          ("sbend L 0.5 angle 1e-3, x_offset 1e-7", SBendSpec(L=0.5, angle=1.0e-3, x_offset=1.0e-7)))
            push!(out, ("aligned: " * lab, sp))
        end
    elseif name == "curved"       # bends: P's two, a long weak one
        for (lab, f) in (("sbend L 1 angle 0.1 nst 4, x", p -> SBendSpec(L=1.0, angle=0.1, nst=4, x_pitch=p)),
                         ("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y", p -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, y_pitch=p)),
                         ("sbend L 10 angle 0.01 nst 16, x and y", p -> SBendSpec(L=10.0, angle=0.01, nst=16, x_pitch=p, y_pitch=p))),
            p in PSPARSE
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "curvedabove"  # curved frames pitched from 2^-15 to the 10 mrad edge on the dense grid (unit F's own
                                  # finding in the curved cause's `why`: 11850 / 10460 ulps at 400 particles under 32768)
        for (lab, f) in (("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y", p -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, y_pitch=p)),
                         ("sbend L 1 angle 0.1 nst 4, x", p -> SBendSpec(L=1.0, angle=0.1, nst=4, x_pitch=p)),
                         ("girder curved 3 m (bends 0.05, 0.1), xy", p -> BeamLine("G", SBendSpec(L=1.0, angle=0.05, nst=4), DriftSpec(L=0.5),
                                                                                  SBendSpec(L=1.5, angle=0.1, nst=4); x_pitch=p, y_pitch=p))),
            p in (filter(>(3.05e-5), collect(PDENSE))..., 1.2e-4, 7.0e-3, edge_in(1.0e-2))
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "setpitched"   # the set's misaligned single-op rows, read here (their label, as the set builds them)
        for r in with_logger(() -> O._rounding_instances(T), NullLogger())
            ops = O._rounding_compiled_ops(r.element)
            length(ops) == 1 && only(ops) isa Union{O.MisalignedElement,O.RefTilted} || continue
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
    ops = O._rounding_compiled_ops(el)
    op = length(ops) == 1 ? only(ops) : nothing
    sine = op isa O.MisalignedElement ? Float64(O._frame_pitch_sine(op)) : NaN
    R = op isa O.MisalignedElement ? typeof(float(real(first(op.qin)))) : T
    q = isnan(sine) || sine == 0 ? 0.0 : Float64(eps(R(sine)) / eps(R(O._DECLARED_PITCH_MAX)))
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
    vd = O._rounding_verdict(res; row_turns=turns)
    @printf("%s %-70s %d turns %6.1f s sine %.4g q %.4g declared: %s\n", vd.green ? "ok  " : "RED ", label, turns,
            time() - t0, sine, q, d === nothing ? (isempty(res.members) ? "none" : "members $(length(res.members))") : d.regime)
    foreach(v -> println("      RED ", first(v, 300)), vd.reasons)
    maxr = 0.0; bco = Symbol[]; md = (0.0, :none); mc = (0.0, :none)
    for c in O._COORDINATE_NAMES
        wd = 0.0; at = 0; wr = 0.0; wc = 0.0; ccat = 0; we = NaN; wt = NaN; wccr = 0.0
        for row in res.rows
            row.c == c || continue
            v = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda)
            e = isnan(row.envX) ? 1.0 : max(row.envX, 1.0)
            v > wd && (wd = v; at = row.t; we = row.envX)
            wr = max(wr, v / (row.C_A * e))
            cv = isnan(row.cc) ? 0.0 : row.cc
            cv > wc && (wc = cv; ccat = row.t; wt = row.envT)
            wccr = max(wccr, cv / (O._ROUNDING_G * max(isnan(row.envT) ? 1.0 : row.envT, 1.0)))
        end
        b = d !== nothing && c in d.coordinates ? O._declared_exact(d, T, c) : nothing
        bc = d !== nothing && c in d.coordinates ? O._declared_cpu_cuda(d, T, c) : nothing
        maxr = max(maxr, wr)
        wd > md[1] && (md = (wd, c)); wc > mc[1] && (mc = (wc, c))
        wr > 1 && push!(bco, c)
        @printf("COORD %s %d %s | %s d=%.4g at=%d envX=%.4g ratio=%.4g cc=%.4g ccat=%d envT=%.4g ccr=%.4g bounded=%s/%s\n", T, N, label, c,
                wd, at, we, wr, wc, ccat, wt, wccr, something(b, "-"), something(bc, "-"))
    end
    @printf("SUM %s %d %s | sine=%.4g q=%.4g maxratio=%.3f Bcoords=%s maxd=%.4g %s maxcc=%.4g %s declared=%s\n", T, N, label, sine, q, maxr,
            isempty(bco) ? "none" : join(bco, ","), md[1], md[2], mc[1], mc[2],
            d === nothing ? "none" : join((c.regime for c in O._declared_causes(d)), " || "))
    flush(stdout)
end
@printf("# %.2f min\n", (time() - t_all) / 60)
