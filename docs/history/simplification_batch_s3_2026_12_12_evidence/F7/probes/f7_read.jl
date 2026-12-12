# numactl --cpunodebind=1 --membind=1 jl-F7 --project=. --threads=4 f7_read.jl <Float64|Float32> <N> <cpu|both> <scan>[,<scan>...] [k/m]
# (unit F7, the rounding simplification batch's third session, 2026-12-12; after unit F2's f2_read.jl and reviewer RV2's
# rv2_guard_edges*.jl): the rounding reader `_rounding_read` (witness=true: envX run on every coordinate a declaration
# bounds) at N particles, every turn up to the instance's survival turns (`_rounding_survival_turns`), on the scans below
# (instances built here, in T, across each guard's own quantity, on long and strong magnets). `k/m` runs the k-th of m
# interleaved shares of the list (parallel processes). Per instance one header line and one line per coordinate:
#   COORD <T> <N> <label> | <c> d=<worst of either arm from exact over turns> at=<turn> ratio=<worst d / (C_A(P) max(envX,1))>
#         cc=<worst CPU-CUDA> bounded=<exact bound / cpu-cuda bound in T of the declaration on c, or ->
# and one summary line:
#   SUM <T> <N> <label> | maxratio=<largest ratio> undeclaredB=<coordinates with ratio > 1 no declaration bounds>
#       overbound=<declared coordinates whose d exceeds its exact bound> declared=<regimes>
# `ratio > 1` is a B (beyond X) on that coordinate, `ratio <= 1` A; the readings do not depend on the tree's declarations
# (they change verdicts, not the tracking), the declared and bounded columns do.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
arms = Symbol(ARGS[3])
names = split(ARGS[4], ",")
share = length(ARGS) >= 5 ? parse.(Int, split(ARGS[5], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
near_round(eta; ns=1, sigz=nothing, kw...) = GaussianStrongBeamSpec(; ns=ns, (sigz === nothing ? (;) : (; sigz=sigz, slice_method=:equal_area))...,
    thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6), kw...))
function coupled_near_round(eta)
    c = transverse_covariance(; beta=(1.0, 1.0), sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6))
    c[1, 4] = c[4, 1] = 0.3 * sqrt(c[1, 1] * c[4, 4])
    return GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, covariance=c))
end
dk(; kw...) = SBendSpec(; bend_model=:drift_kick, kw...)

function scan(name)
    out = Tuple{String,Any}[]
    if name == "rv2"               # reviewer RV2's six cases (lead RV2-9), just outside unit F2's edges
        push!(out, ("rv2 quadrupole L 3 k1 0.5 nst 8, x and y pitch 0.7e-4", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.7e-4, y_pitch=0.7e-4)))
        push!(out, ("rv2 sextupole L 2 k2 6 nst 4, x_pitch 5e-5", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=0.5e-4)))
        T === Float64 && push!(out, ("rv2 near round eta 0.085", near_round(0.085)))
        push!(out, ("rv2 octupole L 0.5 k3 300 nst 4, x and y offsets 0.45 mm", OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=0.45e-3, y_offset=0.45e-3)))
        push!(out, ("rv2 dk body L 1 angle 0.3 k1s 0.025 nst 3 o4", dk(L=1.0, angle=0.3, k1s=0.025, nst=3, integrator_order=4)))
        if T === Float64
            for n in 50:2:62
                push!(out, ("rv2 dk body L 1 angle 0.1 nst $(n) o4", dk(L=1.0, angle=0.1, nst=n, integrator_order=4)))
            end
        end
    elseif name == "pitch"         # the pitch sine below unit F2's 1e-4 edge, on long and strong magnets
        mags = (("quadrupole L 3 k1 0.5 nst 8, x and y", p -> QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=p, y_pitch=p)),
                ("quadrupole L 2.5 k1 2.5 nst 8 o4, x", p -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_pitch=p)),
                ("sextupole L 2 k2 6 nst 4, x", p -> SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=p)),
                ("sextupole L 3 k2 20 nst 6, y", p -> SextupoleSpec(L=3.0, k2=20.0, nst=6, y_pitch=p)),
                ("octupole L 1 k3 300 nst 4, x", p -> OctupoleSpec(L=1.0, k3=300.0, nst=4, x_pitch=p)),
                ("multipole L 2 k1 0.5 k2 4 nst 4, y", p -> MultipoleSpec(L=2.0, k1=0.5, k2=4.0, nst=4, y_pitch=p)))
        for (lab, f) in mags, p in (1.0e-7, 1.0e-6, 5.0e-6, 1.0e-5, 2.0e-5, 3.0e-5, 5.0e-5, 7.0e-5, 9.9e-5)
            push!(out, ("pitch $(p): $(lab)", f(p)))
        end
    elseif name == "translation"   # the transverse offset below unit F2's 0.5 mm edge and below the base's 0.1 mm
        mags = (("octupole L 0.5 k3 300 nst 4, x and y", d -> OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=d, y_offset=d)),
                ("octupole L 1 k3 300 nst 4, x and y", d -> OctupoleSpec(L=1.0, k3=300.0, nst=4, x_offset=d, y_offset=d)),
                ("sextupole L 2 k2 20 nst 4, x and y", d -> SextupoleSpec(L=2.0, k2=20.0, nst=4, x_offset=d, y_offset=d)),
                ("sextupole L 3 k2 20 nst 6, x", d -> SextupoleSpec(L=3.0, k2=20.0, nst=6, x_offset=d)),
                ("quadrupole L 2.5 k1 2.5 nst 8 o4, x and y", d -> QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)),
                ("multipole L 2 k1 0.5 k2 4 nst 4, y", d -> MultipoleSpec(L=2.0, k1=0.5, k2=4.0, nst=4, y_offset=d)))
        for (lab, f) in mags, d in (2.0e-5, 5.0e-5, 8.0e-5, 1.0e-4, 1.5e-4, 2.0e-4, 3.0e-4, 4.5e-4)
            push!(out, ("offset $(d): $(lab)", f(d)))
        end
    elseif name == "skew"          # what unit F2's skew guard left out: skew content up to 0.03 at order 4, order 2, normal sextupoles, a skew dipole
        for (L, a, n) in ((1.0, 0.3, 3), (2.0, 0.5, 4), (3.0, 0.3, 6)), k in (0.003, 0.01, 0.025)
            push!(out, ("skew o4 L $(L) angle $(a) nst $(n) k1s $(k)", dk(L=L, angle=a, k1s=k, nst=n, integrator_order=4)))
        end
        for (L, a, n) in ((1.0, 0.3, 4), (3.0, 0.5, 6)), k in (0.01, 0.1, 1.0)
            push!(out, ("skew o2 L $(L) angle $(a) nst $(n) k1s $(k)", dk(L=L, angle=a, k1s=k, nst=n)))
        end
        for (L, a, n) in ((2.0, 0.4, 4), (3.0, 0.3, 6)), k in (5.0, 20.0, 50.0)
            push!(out, ("sextupole o4 L $(L) angle $(a) nst $(n) k2 $(k)", dk(L=L, angle=a, k2=k, nst=n, integrator_order=4)))
            push!(out, ("sextupole o2 L $(L) angle $(a) nst $(n) k2 $(k)", dk(L=L, angle=a, k2=k, nst=n)))
        end
        push!(out, ("skew dipole o4 L 2 angle 0.4 nst 4 ks1 1e-3", dk(L=2.0, angle=0.4, ks=(1.0e-3,), nst=4, integrator_order=4)))
        push!(out, ("skew sextupole o4 L 2 angle 0.4 nst 4 k2s 5", dk(L=2.0, angle=0.4, k2s=5.0, nst=4, integrator_order=4)))
        push!(out, ("octupole o4 L 1 angle 0.2 nst 3 k3 100", dk(L=1.0, angle=0.2, kn=(0.0, 0.0, 0.0, 100.0), nst=3, integrator_order=4)))
    elseif name == "steps64"       # Float64 step counts below unit F2's 64 and below the base's 32, long and strong bodies
        for (lab, f) in (("dk L 3 angle 0.3 k1 0.2 o4", n -> dk(L=3.0, angle=0.3, k1=0.2, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.2 k2 10 o4", n -> dk(L=2.0, angle=0.2, k2=10.0, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.4 k1 0.5 o4", n -> dk(L=2.0, angle=0.4, k1=0.5, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.2 k1 0.5 o2", n -> dk(L=2.0, angle=0.2, k1=0.5, nst=n)),
                         ("exact L 3 angle 0.3 k1 0.2 o4", n -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=n, integrator_order=4))),
            n in (20, 24, 28, 31, 32, 36)
            push!(out, ("steps $(n): $(lab)", f(n)))
        end
    elseif name == "steps32"       # Float32 step counts below unit F2's 24
        for (lab, f) in (("dk L 3 angle 0.3 k1 0.2 o4", n -> dk(L=3.0, angle=0.3, k1=0.2, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.2 k2 10 o4", n -> dk(L=2.0, angle=0.2, k2=10.0, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.4 k1 0.5 o4", n -> dk(L=2.0, angle=0.4, k1=0.5, nst=n, integrator_order=4)),
                         ("dk L 1 angle 0.1 o4", n -> dk(L=1.0, angle=0.1, nst=n, integrator_order=4)),
                         ("dk L 2 angle 0.2 k1 0.5 o2", n -> dk(L=2.0, angle=0.2, k1=0.5, nst=n)),
                         ("exact L 3 angle 0.3 k1 0.2 o4", n -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=n, integrator_order=4))),
            n in (12, 16, 18, 20, 22, 23)
            push!(out, ("steps $(n): $(lab)", f(n)))
        end
    elseif name == "roundness" || name == "roundness2"   # the strong beam's smallest roundness from unit F2's 0.08 to the base's 0.2 (and beyond it), several beams
        for eta in (name == "roundness" ? (0.08, 0.09, 0.1, 0.11, 0.12, 0.13, 0.14, 0.15, 0.16, 0.18, 0.2) : (0.21, 0.22, 0.25, 0.3, 0.4))
            push!(out, ("eta $(eta): near round", near_round(eta)))
            push!(out, ("eta $(eta): near round, alpha (0.5, 0)", near_round(eta; alpha=(0.5, 0.0))))
            push!(out, ("eta $(eta): near round, x-py 0.3", coupled_near_round(eta)))
            push!(out, ("eta $(eta): near round, 3 slices, alpha (0.5, 0)", near_round(eta; ns=3, sigz=7.0e-3, alpha=(0.5, 0.0))))
            push!(out, ("eta $(eta): near round, chromatic drift", near_round(eta; virtual_drift=ChromaticDrift())))
            push!(out, ("eta $(eta): near round, kbb 1e-4 sigma 1 mm", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-4,
                beta=(1.0, 1.0), sigma=(1.0e-3 * sqrt((1 + eta) / (1 - eta)), 1.0e-3)))))
        end
    elseif name == "bigbeam"       # the roundness scan's outlier: a wide strong beam (1 mm) with a strong kick, across eta
        for eta in (0.01, 0.05, 0.1, 0.2, 0.3, 0.5, 0.8), (kl, kbb) in (("kbb 1e-4", 1.0e-4), ("kbb 1e-6", 1.0e-6), ("kbb 1e-8", 1.0e-8))
            push!(out, ("eta $(eta): near round, $(kl) sigma 1 mm", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=kbb,
                beta=(1.0, 1.0), sigma=(1.0e-3 * sqrt((1 + eta) / (1 - eta)), 1.0e-3)))))
        end
    elseif name == "solenoid"      # unit F2's solenoid band on long magnets (spot check)
        for a in (2.0, 2.9, 3.0, 3.03, 3.25, 3.3, 3.5)
            push!(out, ("solenoid L 6 nst 1 step angle $(a)", SolenoidSpec(L=6.0, ks=a / 3.0)))
            push!(out, ("solenoid L 4 kn (0, 0.2) nst 2 step angle $(a)", SolenoidSpec(L=4.0, ks=2a, kn=(0.0, 0.2), nst=2)))
        end
    elseif name == "patch"         # unit F2's patch edge on long offsets (spot check)
        for (lab, s) in (("patch dz 0.5 angle_x 0.0019 (0.95 mm)", PatchSpec(dz=0.5, angle_x=0.0019)),
                         ("patch dz 2 angle_y 4.9e-4 (0.98 mm)", PatchSpec(dz=2.0, angle_y=4.9e-4)),
                         ("patch dx 0.2 angle_s 0.0049 (0.98 mm)", PatchSpec(dx=0.2, angle_s=0.0049)),
                         ("patch dz 1 dx 0.01 angles 9e-4 (0.9 mm)", PatchSpec(dz=1.0, dx=0.01, angle_x=9.0e-4, angle_y=-9.0e-4, angle_s=9.0e-4)),
                         ("patch dz 0.1 angle_x 0.0099 (0.99 mm)", PatchSpec(dz=0.1, angle_x=0.0099)))
            push!(out, (lab, s))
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
causes_of(d) = O._declared_causes(d)
t_all = time()
for (label, spec) in todo
    el = P(spec)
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
    ops = O._rounding_compiled_ops(el)
    extra = length(ops) == 1 && only(ops) isa O.GaussianStrongBeam ?
            (op = only(ops); @sprintf(" min eta %.4g", O._strong_beam_min_eta(op.thin.moments, op.thin.zo, op.slice_center))) : ""
    @printf("%s %-80s %d turns %6.1f s%s declared: %s\n", isempty(res.violations) && res.verified ? "ok  " : "RED ", label, turns,
            time() - t0, extra, d === nothing ? (isempty(res.members) ? "none" : "members $(length(res.members))") : d.regime)
    foreach(v -> println("      RED ", first(v, 300)), res.violations)
    maxr = 0.0; undeclared = Symbol[]; over = String[]
    for c in O._COORDINATE_NAMES
        wd = 0.0; at = 0; wr = 0.0; wc = 0.0
        for row in res.rows
            row.c == c || continue
            v = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda)
            e = isnan(row.envX) ? 1.0 : max(row.envX, 1.0)
            v > wd && (wd = v; at = row.t)
            wr = max(wr, v / (row.C_A * e))
            wc = max(wc, isnan(row.cc) ? 0.0 : row.cc)
        end
        b = d !== nothing && c in d.coordinates ? O._declared_exact(d, T, c) : nothing
        bc = d !== nothing && c in d.coordinates ? O._declared_cpu_cuda(d, T, c) : nothing
        maxr = max(maxr, wr)
        wr > 1 && b === nothing && push!(undeclared, c)
        b !== nothing && wd > b && push!(over, "$(c) $(round(wd; sigdigits=4)) > $(b)")
        bc !== nothing && wc > bc && push!(over, "$(c) cc $(round(wc; sigdigits=4)) > $(bc)")
        @printf("COORD %s %d %s | %s d=%.4g at=%d ratio=%.4g cc=%.4g bounded=%s/%s\n", T, N, label, c, wd, at, wr, wc,
                something(b, "-"), something(bc, "-"))
    end
    @printf("SUM %s %d %s | maxratio=%.3f undeclaredB=%s overbound=%s declared=%s\n", T, N, label, maxr,
            isempty(undeclared) ? "none" : join(undeclared, ","), isempty(over) ? "none" : join(over, "; "),
            d === nothing ? "none" : join((c.regime for c in causes_of(d)), " || "))
    flush(stdout)
end
@printf("# %.2f min\n", (time() - t_all) / 60)
