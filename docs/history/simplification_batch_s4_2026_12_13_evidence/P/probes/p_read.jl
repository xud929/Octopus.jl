# numactl --cpunodebind=0 --membind=0 jl-P --project=<tree> --threads=4 p_read.jl <Float64|Float32> <N> <cpu|both> <scan>[,<scan>...] [k/m]
# (unit P, the rounding simplification batch's fourth session, 2026-12-13; after unit D's d_read.jl): the pitched
# frame's B by the pitch, densely, so that its exact bound is declared from where its B begins (review lead RV3-20).
# The rounding reader `_rounding_read` (witness=true: envX run on every coordinate a declaration bounds; on the others
# X runs it anyway) at N particles, every turn up to the instance's survival turns, on the scans below (instances built
# here in T). `k/m` runs the k-th of m interleaved shares. Per instance one header line (the frame's pitch sine in T and
# its quantum ratio q = ulp(sin pitch) / ulp(sin 10 mrad), the threshold being q >= 2^-7, a sine of 2^-14), then per
# coordinate
#   COORD <T> <N> <label> | <c> d=<worst of either arm from exact> at=<turn> envX=<envX there> ratio=<worst d / (C_A(P)
#         max(envX,1)), X's own judgement> cc=<worst CPU-CUDA> ccat=<turn> envT=<envT there> ccr=<worst cc / (G max(envT,1))>
#         bounded=<exact / cpu-cuda bound on the tree read, or ->
# and one summary line
#   SUM <T> <N> <label> | sine=.. q=.. maxratio=.. Bcoords=<coordinates with ratio > 1> maxd=.. maxcc=.. declared=<causes>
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
edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)

# the longest and strongest pitched magnets of the set and of units F7's and D's scans, straight and curved
const MAGS = (
    ("quadrupole L 3 k1 0.5 nst 8, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
    ("quadrupole L 2.5 k1 2.5 nst 8 o4, x", p -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_pitch=p)),
    ("quadrupole L 0.4 k1 0.8 nst 2, y", p -> QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p)),
    ("quadrupole L 0.2 k1 0.05 nst 1, x and y", p -> QuadrupoleSpec(L=0.2, k1=0.05, nst=1, x_pitch=p, y_pitch=p)),
    ("sextupole L 0.25 k2 6 nst 2, y", p -> SextupoleSpec(L=0.25, k2=6.0, nst=2, y_pitch=p)),
    ("sextupole L 0.25 k2 6 nst 2, x", p -> SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)),
    ("sextupole L 2 k2 6 nst 4, x", p -> SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=p)),
    ("sextupole L 3 k2 20 nst 6, y", p -> SextupoleSpec(L=3.0, k2=20.0, nst=6, y_pitch=p)),
    ("octupole L 1 k3 300 nst 4, x", p -> OctupoleSpec(L=1.0, k3=300.0, nst=4, x_pitch=p)),
    ("octupole L 3 k3 300 nst 8, x and y", p -> OctupoleSpec(L=3.0, k3=300.0, nst=8, x_pitch=p, y_pitch=p)),
    ("multipole L 2 k1 0.5 k2 4 nst 4, y", p -> MultipoleSpec(L=2.0, k1=0.5, k2=4.0, nst=4, y_pitch=p)),
    ("multipole L 3 k1 2 k2 20 nst 8 o4, x and y", p -> MultipoleSpec(L=3.0, k1=2.0, k2=20.0, nst=8, integrator_order=4, x_pitch=p, y_pitch=p)),
    ("sbend L 1 angle 0.1 nst 4, x", p -> SBendSpec(L=1.0, angle=0.1, nst=4, x_pitch=p)),
    ("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y", p -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, y_pitch=p)),
)
const BELOW = (1.0e-8, 1.0e-7, 3.0e-7, 1.0e-6, 3.0e-6, 1.0e-5, 2.0e-5, 3.0e-5, 4.0e-5, 5.0e-5, 6.0e-5, 6.1e-5)
const ABOVE = (6.2e-5, 7.0e-5, 8.0e-5, 9.0e-5, 1.0e-4, 1.2e-4, 1.5e-4, 2.0e-4, 2.5e-4, 3.0e-4, 4.0e-4, 5.0e-4, 6.0e-4,
               8.0e-4, 1.0e-3, 2.0e-3, 5.0e-3)

function scan(name)
    out = Tuple{String,Any}[]
    if name == "below"            # every magnet at every pitch below the threshold (a pitch sine under 2^-14)
        for (lab, f) in MAGS, p in BELOW
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "above"        # and above it, to the 10 mrad edge
        for (lab, f) in MAGS, p in (ABOVE..., edge_in(1.0e-2))
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "long"         # straight magnets longer than the set's and the scans' 3 m: z's face offset grows with L
        for (lab, f) in (("quadrupole L 6 k1 0.2 nst 12, x and y", p -> QuadrupoleSpec(L=6.0, k1=0.2, nst=12, x_pitch=p, y_pitch=p)),
                         ("quadrupole L 10 k1 0.05 nst 16, x", p -> QuadrupoleSpec(L=10.0, k1=0.05, nst=16, x_pitch=p)),
                         ("sextupole L 6 k2 2 nst 8, y", p -> SextupoleSpec(L=6.0, k2=2.0, nst=8, y_pitch=p))),
            p in (1.0e-7, 1.0e-6, 1.0e-5, 3.0e-5, 5.0e-5, 6.0e-5, 6.1e-5, 1.0e-4, 1.0e-3, edge_in(1.0e-2))
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "kickfill"     # review lead RV3-19: the kicked body's total-angle scan points unit D's Float32 share
                                  # 2/2 did not reach (`D/out/kicktotal_Float32_n2000_b.out` stops after 23 of 32), D's form
        for (th, nst) in ((6.0, 31), (8.0, 4), (8.0, 11), (8.0, 20), (8.0, 31), (12.424, 4), (12.424, 11), (12.424, 20), (12.424, 31))
            push!(out, ("kicktotal angle $(th) per pass: L 1.0 nst $(nst) k1 0.1 o2", SBendSpec(L=1.0, h=th, b0=th, k1=0.1, nst=nst)))
        end
    elseif name == "offsetonly"   # unit D's finding: an offset-only frame whose pitch sine is not 0 in Float32
        for (lab, f) in (("sbend L 1 angle 0.1 nst 4", kw -> SBendSpec(; L=1.0, angle=0.1, nst=4, kw...)),
                         ("sbend L 3 angle 0.3 nst 8", kw -> SBendSpec(; L=3.0, angle=0.3, nst=8, kw...)),
                         ("sbend L 1 angle 0.1 nst 2", kw -> SBendSpec(; L=1.0, angle=0.1, nst=2, kw...)),
                         ("quadrupole L 0.4 k1 0.8 nst 2", kw -> QuadrupoleSpec(; L=0.4, k1=0.8, nst=2, kw...))),
            (ol, kw) in (("x_offset 1e-7", (x_offset=1.0e-7,)), ("x_offset 1e-5", (x_offset=1.0e-5,)),
                         ("x_offset 1e-4", (x_offset=1.0e-4,)), ("y_offset 1e-4", (y_offset=1.0e-4,)),
                         ("z_offset 1e-3", (z_offset=1.0e-3,)), ("tilt 0.01", (tilt=0.01,)))
            push!(out, ("offset only $(ol): $(lab)", f(kw)))
        end
    elseif name == "setpitched"   # the set's pitched single-op rows, read here (their label, as the set builds them)
        for r in with_logger(() -> O._rounding_instances(T), NullLogger())
            ops = O._rounding_compiled_ops(r.element)
            length(ops) == 1 && only(ops) isa O.MisalignedElement || continue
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
