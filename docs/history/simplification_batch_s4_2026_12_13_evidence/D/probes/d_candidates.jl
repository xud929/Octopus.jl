# numactl --cpunodebind=1 --membind=1 jl-D --project=<tree> --threads=4 d_candidates.jl <Float64|Float32> <cpu|both> <group> [k/m]
# (unit D, 2026-12-13): candidate rows of the instance set read as the suite reads them (`_rounding_read` at the suite's
# 400 particles, the row's survival turns, witness off) on the tree given, each instance's survival per turn
# (`_lattice_survives` of its magnets), its declaration at its turns and its violations: run on the base's src/ it shows
# which candidates are red there (red first), on unit D's tree which are green.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
arms = Symbol(ARGS[2])
group = ARGS[3]
N = parse(Int, get(ENV, "D_N", "400"))    # the particles (the suite's 400 unless D_N is set)
share = length(ARGS) >= 4 ? parse.(Int, split(ARGS[4], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
cands = Tuple{String,Any}[]
if group == "survival"
    for nst in (40, 48, 56, 64), k1 in (1.0, 1.2)
        push!(cands, ("exact sbend L 3 angle 0.3 k1 $(k1) nst $(nst) o4", SBendSpec(L=3.0, angle=0.3, k1=k1, nst=nst, integrator_order=4)))
    end
    for nst in (24, 32, 40, 48), k1 in (2.5, 3.0)
        push!(cands, ("exact sbend L 2.5 angle 0.2 k1 $(k1) nst $(nst) o4", SBendSpec(L=2.5, angle=0.2, k1=k1, nst=nst, integrator_order=4)))
        push!(cands, ("dk sbend L 2.5 angle 0.2 k1 $(k1) nst $(nst) o4", SBendSpec(L=2.5, angle=0.2, k1=k1, nst=nst, integrator_order=4, bend_model=:drift_kick)))
    end
elseif group == "witnesses"     # unit D's two findings at the 2000 particles they were read at (F7, RV2-10)
    push!(cands, ("quadrupole L 2.5 k1 2.5 nst 8 o4 at x and y offsets 0.00045 (F7)",
                  QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=0.45e-3, y_offset=0.45e-3)))
    push!(cands, ("exact sbend L 3 angle 0.3 k1 1 nst 48 o4 (RV2-10)", SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4)))
elseif group == "mce"           # the misaligned curved element's worst readings of the curvedoffset scan, at the suite's N
    push!(cands, ("sbend L 1.1 angle 0.198 faces 0.1 nst 4, x_offset 1e-7", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4, x_offset=1.0e-7)))
    push!(cands, ("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, x_offset 1e-5", SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, x_offset=1.0e-5)))
elseif group == "newrows"       # unit D's new rows of the set and its beyond row, as the set builds them
    for r in with_logger(() -> O._rounding_instances(T; labels=["quadrupole of 2.5 m, k1 2.5, order 4, at x and y offsets 0.45 mm (F7)",
            "exact sbend of 3 m, 0.3 rad, k1 1, 48 steps, order 4, surviving 2 turns (RV2-10)",
            "sextupole of 0.25 m pitched by 10 mrad in y (RV2-12)", "added: sbend L 1.1 angle 0.198 faces 0.1 nst 4, x_offset 1e-7 only",
            "added: sbend L 3 angle 0.3 k1 0.2 nst 8 o4, x_offset 1e-5 only"]), NullLogger())
        push!(cands, (r.label, r.element))
    end
    for r in O._rounding_declaration_beyond_rows(T)
        push!(cands, ("beyond: " * r.label, r.element))
    end
elseif group == "bareq"         # the translation scan's px B: the strong quadrupole alone, without its offset
    push!(cands, ("quadrupole L 2 k1 2.5 nst 8 o4, no offset", QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4)))
    push!(cands, ("quadrupole L 2 k1 2.5 nst 8 o4, x and y offsets 1e-3", QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4, x_offset=1.0e-3, y_offset=1.0e-3)))
    push!(cands, ("quadrupole L 2.5 k1 2.5 nst 8 o4, no offset", QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4)))
elseif group == "pxrow"         # the translation's px B on a strong quadrupole, a candidate row of the set
    for d in (0.3e-3, 0.45e-3, 1.0e-3)
        push!(cands, ("quadrupole L 2 k1 2.5 nst 8 o4, x and y offsets $(d)", QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4, x_offset=d, y_offset=d)))
    end
elseif group == "translation"
    for (L, k1) in ((2.5, 2.5), (3.0, 2.5), (2.5, 3.0)), d in (4.5e-4, 1.0e-3, 2.0e-3, 3.0e-3)
        push!(cands, ("quadrupole L $(L) k1 $(k1) nst 8 o4 at x and y offsets $(d)",
                      QuadrupoleSpec(L=L, k1=k1, nst=8, integrator_order=4, x_offset=d, y_offset=d)))
    end
else
    error("no group $(group)")
end
cands = cands[share[1]:share[2]:end]
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
dirty = try isempty(readchomp(`git -C $(pkgdir(Octopus)) status --porcelain src`)) ? "" : " (src/ modified)" catch; "" end
println("# tree $(tree)$(dirty) at $(pkgdir(Octopus)); $(T), $(length(cands)) candidates, N $(N), CUDA ", cuda === nothing ? "inactive" : "active")
flush(stdout)
for (label, spec) in cands
    el = P(spec)
    mags = O._rounding_magnets(O._rounding_compiled_ops(el))
    surv = [maximum((O._lattice_survives(m, t) for m in mags); init=0.0) for t in 1:3]
    turns = O._rounding_survival_turns(el)
    t0 = time()
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, T; turns=max(turns, 1), arms=cuda === nothing ? :cpu : :both, cuda=cuda, n=N)
    end
    worst = Dict{Symbol,Float64}()
    for row in r.rows
        v = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda) / (row.C_A * (isnan(row.envX) ? 1.0 : max(row.envX, 1.0)))
        worst[row.c] = max(get(worst, row.c, 0.0), v)
    end
    # the suite's verdict (`_rounding_verdict`: the losses no aperture stopped included, the fourth session's reviewer)
    vd = O._rounding_verdict(r; row_turns=max(turns, 1))
    alive = join(("t$(t) $(r.alive[t])" for t in sort!(collect(keys(r.alive)))), " ")
    @printf("%s %-70s turns %d survival %s %5.1f s alive %s declared: %s | X ratio %s\n", vd.green ? "ok " : "RED", label, turns,
            join((@sprintf("%.3g", s) for s in surv), "/"), time() - t0, alive, r.declared === nothing ? "none" : first(r.declared.regime, 60),
            join(("$(c) $(round(v; sigdigits=3))" for (c, v) in sort!(collect(worst); by=x -> -x[2])[1:2]), ", "))
    foreach(v -> println("      RED ", first(v, 260)), vd.reasons)
    flush(stdout)
end
