# numactl --cpunodebind=0 --membind=0 jl-F2 --project=. --threads=4 f2_read.jl <Float64|Float32> <N> <mode> [label substring...]
# (unit F2, the rounding simplification batch's third session, 2026-12-12; after reviewer RV's rv_reread.jl): the rounding
# reader `_rounding_read` (witness=true: envX run on every coordinate a declaration bounds) at N particles, CUDA when
# functional, every turn up to the row's turns. Modes:
#   declared     the instances of `_rounding_instances(T)` that are declared in T (a single op, or a line holding a
#                declared member), as the suite reads them
#   rows         the instance-set rows whose label contains one of the given substrings
#   beyond       the rows beyond a declared range that read B by design (`_rounding_declaration_beyond_rows`)
#   scan:<name>[,<name>...]  guard scans below (instances built here, in T, across a guard's own quantity)
# Per instance one header line (verdict, turns, the declaration's regime, per cause where the tree keeps causes) and one
# machine-readable line per coordinate:
#   COORD <T> <N> <label> <c> d=<worst of either arm from exact over turns> at=<turn> ratio=<worst d / (C_A(P) max(envX,1))>
#         cc=<worst CPU-CUDA> bounded=<the declaration bounds c in T: exact bound / cpu-cuda bound / ->
# `ratio > 1` is a B (beyond X) on that coordinate, `ratio <= 1` A.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
mode = ARGS[3]
want = ARGS[4:end]
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)
near_round(eta; ns=1, kw...) = GaussianStrongBeamSpec(; ns=ns, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6), kw...))

# the guard scans: each a list of (label, spec), across the guard's own quantity, both sides of today's edge
function scan(name)
    out = Tuple{String,Any}[]
    if name == "quarter"          # |h| d, the turn per body step (today's edge 1.56)
        for a in (1.0, 1.4, 1.5, 1.55, 1.56, 1.565, 1.568, 1.569, 1.5695, 1.570, 1.5705, 1.5707, 1.5708, 1.571, 1.575, 1.6, 1.8, 2.0, 2.5, 3.0, 3.14)
            push!(out, ("sbend turn per step $(a)", SBendSpec(L=1.0, h=a, b0=a)))
            push!(out, ("sbend faces 0.05, turn per step $(a)", SBendSpec(L=1.0, h=a, b0=a, e1=0.05)))
        end
        for a in (1.2, 1.56, 1.5705, 2.0)   # stepped: d = L / nst with a quadrupole component (half step at order 2)
            push!(out, ("sbend k1 0.1 nst 2 o2, turn per step $(a)", SBendSpec(L=1.0, h=4a, b0=4a, k1=0.1, nst=2)))
        end
    elseif name == "skew"          # the drift-kick body's content beyond the dipole and a normal gradient (today: > 0)
        dk(; kw...) = SBendSpec(; L=1.0, nst=3, integrator_order=4, bend_model=:drift_kick, kw...)
        for k in (1.0e-3, 1.0e-2, 0.03, 0.1, 0.3, 1.0, 3.0)
            push!(out, ("dk o4 angle 0.3 k1s $(k)", dk(angle=0.3, k1s=k)))
            push!(out, ("dk o4 angle 0.1 k1s $(k)", dk(angle=0.1, k1s=k)))
        end
        for k in (0.1, 1.0, 5.0, 20.0, 50.0)
            push!(out, ("dk o4 angle 0.1 k2 $(k)", dk(angle=0.1, k2=k)))
            push!(out, ("dk o4 angle 0.3 k2 $(k)", dk(angle=0.3, k2=k)))
        end
        for k in (1.0e-4, 1.0e-3, 1.0e-2)
            push!(out, ("dk o4 angle 0.1 skew dipole $(k)", dk(angle=0.1, ks=(k,))))
        end
        for k in (0.1, 1.0)
            push!(out, ("dk o2 nst 4 angle 0.3 k1s $(k)", SBendSpec(L=1.0, angle=0.3, k1s=k, nst=4, bend_model=:drift_kick)))
        end
    elseif name == "steps"         # nst of a curved body with kicks (today's edge 32)
        for order in (2, 4), nst in (8, 16, 24, 32, 40, 48, 64)
            push!(out, ("dk body h 0.1 K0 h nst $(nst) o$(order)", SBendSpec(L=1.0, angle=0.1, nst=nst, integrator_order=order, bend_model=:drift_kick)))
        end
        for nst in (16, 32, 64)
            push!(out, ("exact body h 0.1 k1 0.3 nst $(nst) o4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=nst, integrator_order=4)))
            push!(out, ("dk body h 0.3 k1 0.5 nst $(nst) o4", SBendSpec(L=1.0, angle=0.3, k1=0.5, nst=nst, integrator_order=4, bend_model=:drift_kick)))
        end
    elseif name == "pitch"         # the frame's pitch sine (today: above 0, up to 10 mrad)
        for p in (1.0e-5, 1.0e-4, 2.0e-4, 3.0e-4, 4.0e-4, 5.0e-4, 7.0e-4, 1.0e-3, 3.0e-3, 1.0e-2, 1.0e-2 * (1 + 1.0e-6), 1.2e-2, 1.5e-2, 3.0e-2)
            push!(out, ("sextupole L 0.25 x_pitch $(p)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)))
            push!(out, ("quadrupole L 0.4 y_pitch $(p)", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p)))
            push!(out, ("sextupole L 1 x_pitch $(p)", SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=p)))
        end
    elseif name == "translation"   # the frame's transverse offset (today: above 0.1 mm)
        for dx in (1.0e-5, 1.0e-4 * (1 + 1.0e-6), 2.0e-4, 3.0e-4, 5.0e-4, 1.0e-3, 2.0e-3, 3.0e-3, 5.0e-3, 1.0e-2)
            push!(out, ("sextupole x_offset $(dx)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=dx)))
            push!(out, ("octupole x and y offsets $(dx)", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=dx, y_offset=dx)))
            push!(out, ("quadrupole fringes x and y offsets $(dx)", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4, x_offset=dx, y_offset=dx)))
            push!(out, ("multipole y_offset $(dx)", MultipoleSpec(L=0.3, k1=0.5, k2=4.0, nst=2, y_offset=dx)))
        end
    elseif name == "curved"        # a misaligned curved frame (today: any offset or roll)
        for t in (1.0e-6, 1.0e-4, 1.0e-3, 1.0e-2, 0.03, 0.1, 0.3)
            push!(out, ("sbend angle 0.1 nst 2 tilt $(t)", SBendSpec(L=1.0, angle=0.1, nst=2, tilt=t)))
            push!(out, ("sbend angle 0.1 faces 0.1 tilt $(t)", SBendSpec(L=1.0, angle=0.1, e1=0.1, e2=0.1, tilt=t)))
        end
        for dx in (1.0e-7, 1.0e-6, 1.0e-5, 1.0e-4, 1.0e-3)
            push!(out, ("sbend angle 0.1 nst 2 x_offset $(dx)", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=dx)))
            push!(out, ("sbend angle 0.1 nst 2 y_offset $(dx)", SBendSpec(L=1.0, angle=0.1, nst=2, y_offset=dx)))
        end
        for a in (0.01, 0.3)
            push!(out, ("sbend angle $(a) nst 2 tilt 0.01", SBendSpec(L=1.0, angle=a, nst=2, tilt=0.01)))
            push!(out, ("sbend angle $(a) nst 2 x_offset 1e-4", SBendSpec(L=1.0, angle=a, nst=2, x_offset=1.0e-4)))
        end
    elseif name == "roundness"     # the strong beam's smallest roundness eta over the collision points (today's edge 0.2)
        for eta in (0.003, 0.01, 0.02, 0.03, 0.05, 0.07, 0.1, 0.12, 0.15, 0.2, 0.25, 0.3, 0.5)
            push!(out, ("near round eta $(eta)", near_round(eta)))
        end
    elseif name == "solenoid"      # the solenoid's rotation per body step ks d / 2 (today's edge 3.0)
        for a in (1.1, 1.5, 2.0, 2.5, 2.8, 2.9, 3.0, 3.05, 3.1, 3.12, 3.14, 3.15, 3.3, 4.0, 6.0)
            push!(out, ("solenoid step angle $(a)", SolenoidSpec(L=2.0, ks=a)))
        end
        for a in (2.0, 3.0, 3.14)
            push!(out, ("solenoid kn nst 2 step angle $(a)", SolenoidSpec(L=0.8, ks=a * 4 / 0.8 * 2, kn=(0.0, 0.2), nst=2)))
        end
    elseif name == "patch"         # a patch's offsets and angles (today: an offset above 0.1 mm and any angle)
        for dz in (1.0e-5, 1.0e-4, 1.0e-3, 1.0e-2, 0.05, 0.2), a in (1.0e-3, 0.01, 0.05)
            push!(out, ("patch dz $(dz) angles $(a)", PatchSpec(dz=dz, angle_x=a, angle_y=-0.6a, angle_s=a)))
        end
        for dx in (1.0e-5, 1.0e-4, 1.0e-3, 1.0e-2)
            push!(out, ("patch dx $(dx) angles 0.05", PatchSpec(dx=dx, dy=-0.5dx, angle_x=0.05, angle_y=-0.03, angle_s=0.05)))
        end
        push!(out, ("patch backlog dz 0.2 dx 1e-4 angles 0.05", PatchSpec(dx=1.0e-4, dy=-5.0e-5, dz=0.2, angle_x=0.05, angle_y=-0.03, angle_s=0.05)))
    elseif name == "markers"       # RV-8's replacements: a misaligned zero-zeta crab dispersion, pitched magnets beyond 10 mrad
        for (lab, kw) in (("x_offset 1e-4", (x_offset=1.0e-4,)), ("z_offset 1e-3", (z_offset=1.0e-3,)), ("x_pitch 1e-3", (x_pitch=1.0e-3,)),
                          ("y_pitch 1e-2", (y_pitch=1.0e-2,)), ("tilt 1.5", (tilt=1.5,)), ("x_offset 1e-2", (x_offset=1.0e-2,)))
            push!(out, ("crab dispersion zero $(lab)", CrabDispersionSpec(; zeta1=0.0, kw...)))
        end
    else
        error("no scan $(name)")
    end
    return out
end

if mode == "declared" || mode == "rows"
    inst = with_logger(() -> O._rounding_instances(T), NullLogger())
    todo = [(r.label, r.element, r.turns, r.arms, r.runtime_label, r.aperture) for r in inst]
elseif mode == "beyond"           # the rows beyond a declared range (`_rounding_declaration_beyond_rows`, unit F2's)
    todo = [(r.label, r.element, r.turns, r.arms, r.runtime_label, r.aperture) for r in O._rounding_declaration_beyond_rows(T)]
elseif startswith(mode, "scan:")
    todo = Any[]
    for (label, spec) in reduce(vcat, scan.(split(mode[6:end], ",")))
        el = P(spec)
        push!(todo, (label, el, O._rounding_survival_turns(el), :both, nothing, false))
    end
else
    error("mode $(mode)")
end
tree = isfile(joinpath(pkgdir(Octopus), "TREE")) ? readchomp(joinpath(pkgdir(Octopus), "TREE")) * " (an archive copy at $(pkgdir(Octopus)))" :
       readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)
println("# tree $(tree); $(T): $(length(todo)) instances, N $(N), mode $(mode), CUDA ",
        cuda === nothing ? "inactive" : "active", ", threads $(Threads.nthreads())"); flush(stdout)
causes_of(d) = hasfield(typeof(d), :causes) && !isempty(getfield(d, :causes)) ? getfield(d, :causes) : (d,)
t_all = time(); nred = 0
for (label, el, turns, arms, runtime_label, aperture) in todo
    if mode == "rows" || startswith(mode, "scan:")
        isempty(want) || any(w -> occursin(w, label), want) || continue
    end
    members = O._rounding_declared_members(O._rounding_compiled_ops(el), T)
    mode == "declared" && isempty(members) && continue
    mode == "declared" && !isempty(want) && !any(w -> occursin(w, label), want) && continue
    t0 = time()
    res = try
        with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=max(turns, 1), arms=arms, cuda=cuda, runtime_label=runtime_label, n=N, witness=true)
        end
    catch err
        println("THREW ", label, ": ", first(sprint(showerror, err), 400)); global nred += 1; flush(stdout)
        continue
    end
    dying = aperture ? Int[] : sort!([t for (t, a) in res.alive if a != res.n])
    red = !isempty(res.violations) || !isempty(dying) || !res.verified || turns < 1
    global nred += red
    d = res.declared
    @printf("%s %-86s %d turns %6.1f s declared: %s\n", red ? "RED " : "ok  ", label, turns, time() - t0,
            d === nothing ? (isempty(res.members) ? "none" : "members $(length(res.members))") : d.regime)
    if d !== nothing
        for c in causes_of(d)
            println("      CAUSE [", c.regime, "] coords ", c.coordinates, " exact ", c.exact_bound, " cpu-cuda ", c.cpu_cuda_bound)
        end
    end
    foreach(v -> println("      NAMED ", v), res.named)
    foreach(v -> println("      RED ", v), res.violations)
    isempty(dying) || println("      RED dying at turns $(dying)")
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
        bounded = "-"
        if d !== nothing && c in d.coordinates
            bounded = if hasmethod(O._declared_exact, Tuple{O.DeclaredClass,Type{T},Symbol})
                "$(O._declared_exact(d, T, c))/$(O._declared_cpu_cuda(d, T, c))"
            else
                "$(O._declared_exact(d, T))/$(O._declared_cpu_cuda(d, T))"
            end
        end
        @printf("COORD %s %d %s | %s d=%.4g at=%d ratio=%.4g cc=%.4g bounded=%s\n", T, N, label, c, wd, at, wr, wc, bounded)
    end
    flush(stdout)
end
@printf("# %d red, %.2f min\n", nred, (time() - t_all) / 60)
