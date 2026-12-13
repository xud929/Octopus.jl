# numactl --cpunodebind=1 --membind=1 jl-S --project=. --threads=4 s_solenoid_scan.jl <Float64|Float32> <N> <cpu|both> <scan> [k/m]
# (unit S, the rounding simplification batch's fourth session, 2026-12-13; F2's finding 2, F7's finding 3, RV2's
# reading of a Float32 solenoid at 2 rad per step): the rounding reader `_rounding_read` (witness=true: envX run on
# every coordinate) at N particles, every turn up to the instance's survival turns, on solenoids with and without
# multipole content across the body map's rotation angle per step (`_solenoid_step_angle`, ks d / 2 with d = L / (2
# nst) in the Strang loop with multipoles, d = L without), the multipole's strength and order, L and nst. Its output
# lines are f7_read.jl's (unit F7): per instance a header, one COORD line per coordinate and a SUM line:
#   COORD <T> <N> <label> | <c> d=<worst of either arm from exact over turns> at=<turn> ratio=<worst d / (C_A(P) max(envX,1))>
#         cc=<worst CPU-CUDA> bounded=<exact bound / cpu-cuda bound in T of the declaration on c, or ->
#   SUM <T> <N> <label> | maxratio=<largest ratio> undeclaredB=<coordinates with ratio > 1 no declaration bounds>
#       overbound=<declared coordinates whose d exceeds its exact bound> declared=<regimes>
# plus `ANGLE <a>` in the label. `ratio > 1` is a B on that coordinate. `k/m` runs the k-th of m interleaved shares.
# Scans: `dense` (the angle grid below x the magnets below), `ends` (L 6 and 0.8, nst 1 to 8 at the band's angles),
# `plain` (no multipole, L 0.8 to 6); after the third review pass (RV3-13, RV3-14): `nst1band` (multipole content at
# nst 1 from 2.95 to 3.40 rad per step by 0.01, L 0.3 to 6, quadrupoles of 0.02 to 1 and a sextupole), `plainedge` (the
# plain solenoid over the same angles, L 0.3 to 6), `nearpi` (both, within 3e-3 of pi, L 0.1 to 0.8), `lengths`
# (lead RV3-17: L 0.03 to 6 plain and 0.1 to 4 at nst 1 with a quadrupole, nine angles across the band).
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
arms = Symbol(ARGS[3])
names = split(ARGS[4], ",")
share = length(ARGS) >= 5 ? parse.(Int, split(ARGS[5], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)

# a solenoid whose body map turns `a` rad per step: ks = 2 a / d
function sol(a; L, nst=1, kn=nothing)
    d = kn === nothing ? L : L / (2 * nst)
    ks = 2a / d
    s = kn === nothing ? SolenoidSpec(L=L, ks=ks) : SolenoidSpec(L=L, ks=ks, kn=kn, nst=nst)
    lab = kn === nothing ? "solenoid L $(L) plain" : "solenoid L $(L) nst $(nst) kn $(kn)"
    return ("$(lab) ANGLE $(a)", s)
end

const ANGLES = (0.25, 0.5, 1.0, 1.5, 2.0, 2.5, 2.8, 2.9, 3.0, 3.05, 3.1, 3.14, 3.2, 3.3, 3.5, 4.0, 4.5, 5.0, 6.0)
function scan(name)
    out = Tuple{String,Any}[]
    if name == "dense"
        for a in ANGLES
            push!(out, sol(a; L=4.0, nst=2, kn=(0.0, 0.2)))       # F7's
            push!(out, sol(a; L=4.0, nst=2, kn=(0.0, 0.02)))      # a weaker quadrupole
            push!(out, sol(a; L=4.0, nst=2, kn=(0.0, 1.0)))       # a stronger one
            push!(out, sol(a; L=4.0, nst=2, kn=(0.0, 0.0, 2.0)))  # a sextupole
            push!(out, sol(a; L=0.8, nst=2, kn=(0.0, 0.2)))       # F2's
            push!(out, sol(a; L=4.0))                             # no multipole
        end
    elseif name == "ends"
        for a in (1.0, 2.0, 2.9, 3.14, 3.5), (L, nst) in ((6.0, 1), (6.0, 4), (6.0, 8), (0.8, 1), (0.8, 8), (2.0, 4))
            push!(out, sol(a; L=L, nst=nst, kn=(0.0, 0.2)))
        end
    elseif name == "nst1band"     # the third review pass's lead RV3-13: multipole content at nst 1 across the band, 0.01 rad
        for a in round.(2.95:0.01:3.40; digits=2)
            for L in (0.3, 0.8, 2.0, 4.0, 6.0)
                push!(out, sol(a; L=L, nst=1, kn=(0.0, 0.2)))
            end
            push!(out, sol(a; L=0.8, nst=1, kn=(0.0, 0.02)))
            push!(out, sol(a; L=0.8, nst=1, kn=(0.0, 1.0)))
            push!(out, sol(a; L=0.8, nst=1, kn=(0.0, 0.0, 2.0)))
        end
    elseif name == "plainedge"    # lead RV3-14: the plain solenoid across the band's two edges, 0.01 rad
        for a in round.(2.95:0.01:3.40; digits=2), L in (0.3, 0.8, 2.0, 4.0, 6.0)
            push!(out, sol(a; L=L))
        end
    elseif name == "nearpi"       # the band's bound: the rotation per step within 3e-3 of pi, short magnets (larger ks)
        for dl in (-3.0e-3, -1.0e-3, -3.0e-4, -1.0e-4, -1.0e-5, 0.0, 1.0e-5, 1.0e-4, 3.0e-4, 1.0e-3, 3.0e-3)
            a = pi + dl
            for L in (0.1, 0.3, 0.8)
                push!(out, sol(a; L=L))
                push!(out, sol(a; L=L, nst=1, kn=(0.0, 0.2)))
            end
        end
        for a in round.(2.90:0.02:3.40; digits=2)   # and the 0.1 m magnets over the band and its edges
            push!(out, sol(a; L=0.1))
            push!(out, sol(a; L=0.1, nst=1, kn=(0.0, 0.2)))
        end
    elseif name == "lengths"      # lead RV3-17: the band's readings against L and ks (plain, and a quadrupole at nst 1)
        for a in (3.03, 3.08, 3.12, 3.14, Float64(pi), 3.16, 3.20, 3.26, 3.30)
            for L in (0.03, 0.05, 0.07, 0.1, 0.15, 0.2, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0)
                push!(out, sol(a; L=L))
            end
            for L in (0.1, 0.2, 0.3, 0.4, 0.6, 0.8, 1.2, 2.0, 4.0)
                push!(out, sol(a; L=L, nst=1, kn=(0.0, 0.2)))
            end
        end
    elseif name == "plain"
        for a in ANGLES, L in (0.8, 6.0)
            push!(out, sol(a; L=L))
        end
    else
        error("no scan $(name)")
    end
    return out
end

todo = reduce(vcat, scan.(names))
todo = todo[share[1]:share[2]:end]
println("# $(T): $(length(todo)) instances, N $(N), arms $(arms), scans $(join(names, ",")), share $(share[1])/$(share[2]), CUDA ",
        cuda === nothing ? "inactive" : "active", ", threads $(Threads.nthreads())"); flush(stdout)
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
    op = only(O._rounding_compiled_ops(el))
    @printf("%s %-70s %d turns %6.1f s step %.4f declared: %s\n", isempty(res.violations) && res.verified ? "ok  " : "RED ", label, turns,
            time() - t0, Float64(O._solenoid_step_angle(op)), d === nothing ? (isempty(res.members) ? "none" : "members $(length(res.members))") : d.regime)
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
