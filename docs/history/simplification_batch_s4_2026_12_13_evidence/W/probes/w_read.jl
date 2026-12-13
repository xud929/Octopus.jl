# numactl --cpunodebind=0 --membind=0 jl-W --project=. --threads=4 w_read.jl <Float64|Float32> <N> <cpu|both> <scan>[,<scan>...] [k/m]
# (unit W, the rounding simplification batch's fourth session, 2026-12-13; after unit F7's f7_read.jl): the rounding
# reader `_rounding_read` (witness=true) at N particles, every turn up to the instance's survival turns, on the scans
# below. Per instance one header line, one line per coordinate:
#   COORD <T> <N> <label> | <c> d=<worst of either arm from exact over turns> at=<turn> ratio=<worst d / (C_A(P) max(envX,1))>
#         cc=<worst CPU-CUDA> bounded=<exact bound / cpu-cuda bound of the declaration on c, or ->
# and one summary line SUM ... maxratio, undeclaredB (coordinates with ratio > 1 that no declaration bounds), overbound
# (declared coordinates whose d exceeds the exact bound), declared (the regimes), and for a strong beam its smallest
# roundness (`_strong_beam_min_eta`) and the reader's largest radius in the beam's sigma at the IP (Rmax, from the
# default beam's x and y over the strong beam's sqrt(v)).
# Scans: set (the instance set's strong-beam rows in T, by label), census (the set's rows the near-round declaration
# declares), f7dense (unit F7's five beams at eta 0.08 to 0.2 every 0.005), tails (RV2-1's narrow beams, sigma 100/6 um,
# eta 0.001 to 0.2), wide (sigma 0.1 to 2 mm x eta 0.01 to 0.8 x kbb 1e-4, 1e-8), kbb (sigma 1 mm, eta 0.1 and 0.8,
# kbb 1e-3 to 1e-8), guard (the quantity the wide B depends on, dense: kbb 1e-4, sigma from 0.1 to 1 mm at eta 0.8 and 0.2).
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
arms = Symbol(ARGS[3])
names = split(ARGS[4], ",")
share = length(ARGS) >= 5 ? parse.(Int, split(ARGS[5], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
gsb(; ns=1, sigz=nothing, kw...) = GaussianStrongBeamSpec(; ns=ns, (sigz === nothing ? (;) : (; sigz=sigz, slice_method=:equal_area))...,
    thin=O._thin_strong_beam_spec(; kw...))
near_round(eta; sigma=100.0e-6, kbb=1.0e-8, kw...) = gsb(; kbb=kbb, beta=(1.0, 1.0), sigma=(sigma * sqrt((1 + eta) / (1 - eta)), sigma), kw...)
function coupled_near_round(eta)
    c = transverse_covariance(; beta=(1.0, 1.0), sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6))
    c[1, 4] = c[4, 1] = 0.3 * sqrt(c[1, 1] * c[4, 4])
    return GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, covariance=c))
end
isstrong(el) = (ops = O._rounding_compiled_ops(el); any(op -> op isa O.GaussianStrongBeam, ops))
function scan(name)
    out = Tuple{String,Any}[]
    if name == "set" || name == "census"
        for r in O._rounding_instances(T)
            isstrong(r.element) || continue
            if name == "census"
                ops = O._rounding_compiled_ops(r.element)
                any(op -> op isa O.GaussianStrongBeam && O._declared_class(op) !== nothing, ops) || continue
            end
            push!(out, (r.label, r.element))
        end
    elseif name == "f7dense"
        for eta in vcat(0.08:0.005:0.2, 0.085)
            push!(out, ("eta $(eta): near round", near_round(eta)))
            push!(out, ("eta $(eta): near round, alpha (0.5, 0)", near_round(eta; alpha=(0.5, 0.0))))
            push!(out, ("eta $(eta): near round, x-py 0.3", coupled_near_round(eta)))
            push!(out, ("eta $(eta): near round, 3 slices, alpha (0.5, 0)", near_round(eta; ns=3, sigz=7.0e-3, alpha=(0.5, 0.0))))
            push!(out, ("eta $(eta): near round, chromatic drift", near_round(eta; virtual_drift=ChromaticDrift())))
        end
    elseif name == "tails"
        for eta in (0.001, 0.002, 0.005, 0.01, 0.02, 0.05, 0.1, 0.2)
            push!(out, ("tails eta $(eta): near round, sigma 100/6 um", near_round(eta; sigma=100.0e-6 / 6)))
        end
    elseif name == "wide"
        for sigma in (1.0e-4, 2.0e-4, 5.0e-4, 1.0e-3, 2.0e-3), eta in (0.01, 0.1, 0.3, 0.8), kbb in (1.0e-4, 1.0e-8)
            push!(out, ("wide sigma $(sigma) eta $(eta) kbb $(kbb)", near_round(eta; sigma=sigma, kbb=kbb)))
        end
    elseif name == "kbb"
        for eta in (0.1, 0.8), kbb in (1.0e-3, 1.0e-4, 1.0e-5, 1.0e-6, 1.0e-7, 1.0e-8)
            push!(out, ("kbb sigma 0.001 eta $(eta) kbb $(kbb)", near_round(eta; sigma=1.0e-3, kbb=kbb)))
        end
    elseif name == "core"           # review lead RV3-15: where x, y and pz read B, in the reader's radius and eta, kbb 1e-4
        for sigma in (1.0e-4, 1.4e-4, 2.0e-4, 2.5e-4, 3.0e-4, 4.0e-4), eta in (0.001, 0.002, 0.005, 0.01, 0.02)
            push!(out, ("core sigma $(sigma) eta $(eta) kbb 1e-4", near_round(eta; sigma=sigma, kbb=1.0e-4)))
        end
    elseif name == "setwide"        # the set's two wide rows (unit W, 2026-12-13), by their labels
        for r in O._rounding_instances(T; labels=["strong beam wide (1 mm, kbb 1e-4) near round at eta 0.01, the reader's beam in its core",
                                                  "strong beam wide (1 mm, kbb 1e-4) at eta 0.5, beyond the near-round range"])
            push!(out, (r.label, r.element))
        end
    elseif name == "rv3"            # review lead RV3-1's rows: a 1 mm beam, kbb 1e-4, across eta, and eta 0.3 at kbb 1e-6
        for eta in (0.01, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.5, 0.8)
            push!(out, ("rv3 sigma 0.001 eta $(eta) kbb 1e-4", near_round(eta; sigma=1.0e-3, kbb=1.0e-4)))
        end
        push!(out, ("rv3 sigma 0.001 eta 0.3 kbb 1e-6", near_round(0.3; sigma=1.0e-3, kbb=1.0e-6)))
    elseif name == "guard"
        for eta in (0.2, 0.8), sigma in (1.0e-4, 1.25e-4, 1.5e-4, 2.0e-4, 2.5e-4, 3.0e-4, 4.0e-4, 5.0e-4, 7.0e-4, 1.0e-3)
            push!(out, ("guard sigma $(sigma) eta $(eta) kbb 1e-4", near_round(eta; sigma=sigma, kbb=1.0e-4)))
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
base = O._contract_default_initial_rep(N, Float64)
t_all = time()
for (label, spec) in todo
    el = spec isa ElementSpec ? P(spec) : spec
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
    sb = [op for op in ops if op isa O.GaussianStrongBeam]
    extra = isempty(sb) ? "" : (op = first(sb); m = op.thin.moments;
        v = (Float64(m.a0) + Float64(m.d0)) / 2;
        @sprintf(" min eta %.4g Rmax %.4g", O._strong_beam_min_eta(m, op.thin.zo, op.slice_center),
                 maximum(hypot.(base.x, base.y)) / sqrt(v)))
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
            d === nothing ? "none" : join((c.regime for c in O._declared_causes(d)), " || "))
    flush(stdout)
end
@printf("# %.2f min\n", (time() - t_all) / 60)
