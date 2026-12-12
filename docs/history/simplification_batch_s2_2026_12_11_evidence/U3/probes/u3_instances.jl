# Unit U3 (rounding simplification batch, second session, 2026-12-11), PROBE ONLY: every strong-beam instance judged
# by the note's section 1 rules X and G with NO class (docs/design/rounding_simplification.md), on whatever src/ the
# worktree holds (the base for the red run, the new w(z) after).
#
# Instances: the triage's (validation/rounding_triage.jl `all_instances`, included with an empty selection) whose label
# or kind names a strong beam, the regime table's strong-beam rows and lines (`_cross_backend_regime_instances`: the
# cuda.jl lines, the backend script's composed line), the census's added rows across eta (U0's u0_run.jl `added_list`:
# near round 0.005, 0.02, 0.05, 0.1, 0.2, the 60 x 20 um and the flat 200 x 3 um beams) and reviewer R's eta scan
# (R/r_strong_eta_scan.jl: 0.03, 0.07, 0.3, 0.5; its 0.05 and 0.1 are the census's rows).
# Per instance, precision T and turn count t in (1, 3), on the first N particles of `_contract_default_initial_rep(N, T)`
# at the triage's point RNG, each arm (CPU, CUDA) tracked for t turns by the class protocol (`tracked`), the 256-bit
# reference (`_cross_backend_exact_reference` inside `_with_exact_reference(T)`, verified by the triage's three checks)
# at turns 1, 2, 3:
#   S_c(t)  the element-boundary scale: max |c| over the input and the reference at every turn end up to t (a single
#           element's element boundaries; for a line the turn ends only, a lower bound of its element-boundary scale,
#           so a line's ulps here are an upper bound of the metric's);
#   d       each arm's largest |arm - ref| in ulps of S in T; X: d <= C_A(P) max(envX, 1), C_A(P) = max(64, 16 sqrt(P)),
#           P = the line's runtime ops times t; envX (8 members, each input moved one float in T, tracked in 256 bits,
#           against the reference) run lazily, only where some d > C_A(P);
#   cc      CPU against CUDA in ulps of S; G: cc <= 32 max(envT, 1), envT (the same 8 members on the CPU in T against
#           the unperturbed CPU run) run lazily, only where some cc > 32.
# Env: U3_ONLY (a regex on the label), U3_N [2000], U3_PREC [Float64,Float32], U3_F32 [src | native | wide] (wide:
# the Float32 w(z) evaluated in Float64 and rounded, native: in Float32, both @eval'd over src/'s
# `faddeeva_w_upper_reim(::Float32, ::Float32)`; src: as src/ has it), U3_TAG.
ENV["OCTOPUS_TRIAGE_ONLY"] = "__unit_U3_no_instance__"
redirect_stdout(devnull) do
    include(joinpath(@__DIR__, "..", "..", "..", "..", "..", "validation", "rounding_triage.jl"))
end
using Printf

const U3_N = parse(Int, get(ENV, "U3_N", "2000"))
const U3_ONLY = get(ENV, "U3_ONLY", "")
const U3_PREC = [p == "Float64" ? Float64 : Float32 for p in split(get(ENV, "U3_PREC", "Float64,Float32"), ",")]
const U3_F32 = get(ENV, "U3_F32", "src")

if U3_F32 == "wide"
    @eval Octopus @inline faddeeva_w_upper_reim(zr::Float32, zi::Float32) =
        map(Float32, faddeeva_w_upper_reim(Float64(zr), Float64(zi)))
elseif U3_F32 == "native"
    # the generic method's body for Float32: src/'s `faddeeva_w_upper_reim(::T, ::T) where T` is generic; if src/ has a
    # Float32 method that widens, it is removed here so Float32 takes the generic body
    for m in methods(Octopus.faddeeva_w_upper_reim)
        m.sig == Tuple{typeof(Octopus.faddeeva_w_upper_reim),Float32,Float32} && Base.delete_method(m)
    end
end

near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
function u3_instances()
    L = Instance[]
    strong_kinds = ("gaussian_strong_beam", "thin_strong_beam")
    for i in all_instances()
        (occursin(r"strong|composed line", i.label) || i.kind in strong_kinds) && push!(L, i)
    end
    for eta in (0.005, 0.02, 0.05, 0.1, 0.2)
        push!(L, Instance("added: strong beam near round, eta $(eta)", "added", "gaussian_strong_beam", P(near_round(eta))))
    end
    push!(L, Instance("added: strong beam elliptic 60 x 20 um (eta 0.8)", "added", "gaussian_strong_beam",
                      P(GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
                        beta=(0.5, 0.2), alpha=(0.0, 0.0), sigma=(60.0e-6, 20.0e-6))))))
    push!(L, Instance("added: strong beam flat 200 x 3 um", "added", "gaussian_strong_beam",
                      P(GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
                        beta=(1.0, 0.05), alpha=(0.0, 0.0), sigma=(200.0e-6, 3.0e-6))))))
    for eta in (0.03, 0.07, 0.3, 0.5)
        push!(L, Instance("R: strong beam near round, eta $(eta)", "R", "gaussian_strong_beam", P(near_round(eta))))
    end
    isempty(U3_ONLY) || (L = [i for i in L if occursin(Regex(U3_ONLY), i.label)])
    return L
end

function flat_ops!(out, op)
    op isa Tuple && (foreach(o -> flat_ops!(out, o), op); return out)
    op isa O.CompositeLine && (foreach(o -> flat_ops!(out, o), op.ops); return out)
    hasproperty(op, :inner) && !(op isa O.GaussianStrongBeam) && return flat_ops!(out, op.inner)
    return push!(out, op)
end
nops(el) = length(flat_ops!(Any[], compiled_line(el)))
"""The kernel's roundness eta of a strong-beam instance (the smallest over its strong beams' slices), or NaN."""
function min_eta(el)
    etas = Float64[]
    function walk(op)
        if hasproperty(op, :thin) && hasproperty(op, :slice_center)
            push!(etas, Float64(O._strong_beam_min_eta(op.thin.moments, op.thin.zo, op.slice_center)))
        elseif hasproperty(op, :moments) && hasproperty(op, :zo)
            push!(etas, Float64(O._strong_beam_min_eta(op.moments, op.zo, ())))
        end
    end
    foreach(walk, flat_ops!(Any[], compiled_line(el)))
    return isempty(etas) ? NaN : minimum(etas)
end

"""Per coordinate: the largest |a - b| over the particles finite on both (BigFloat difference where either is)."""
function absdiff(a, b)
    out = Float64[]
    lost = 0
    for k in 1:6
        x = coordinate_arrays(a)[k]; y = coordinate_arrays(b)[k]
        m = 0.0
        for i in eachindex(x)
            if !(isfinite(x[i]) && isfinite(y[i]))
                isfinite(x[i]) != isfinite(y[i]) && (lost += 1)
                continue
            end
            d = x[i] isa BigFloat || y[i] isa BigFloat ? Float64(abs(big(x[i]) - big(y[i]))) : abs(Float64(x[i]) - Float64(y[i]))
            m = max(m, d)
        end
        push!(out, m)
    end
    return out, lost
end
maxabs(rep) = [maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, a; init=0.0) for a in coordinate_arrays(rep)]
ulps(d, S, ::Type{T}) where {T} = [S[k] == 0 ? (d[k] == 0 ? 0.0 : Inf) : d[k] / Float64(eps(T(S[k]))) for k in 1:6]
worst(v) = (k = argmax(v); (COORDS[k], v[k]))

function u3_measure(inst, ::Type{T}, base) where {T}
    out = String[]
    el = inst.build(T)
    P1 = nops(el)
    eta = min_eta(el)
    cpu = Dict(t => tracked(el, CPU, base, t) for t in (1, 3))
    gpu = GPU === nothing ? nothing : Dict(t => tracked(el, GPU, base, t) for t in (1, 3))
    big_el = nothing
    ref = Dict{Int,Any}()
    rec = Dict{Symbol,Any}()
    bbase = widen_rep(base, BigFloat)
    exact(T) do
        big_el = inst.bigbuild(el, T)
        for t in 1:3
            ref[t] = tracked(big_el, CPU, bbase, t)
        end
        verify_reference!(rec, big_el, base, 3, () -> inst.bigbuild(el, T))
    end
    rec[:ref_ok] || error("the 256-bit reference failed its verification: " * rec[:ref_check])
    Sin = maxabs(base)
    members = [perturbed(base, m) for m in 1:MEMBERS]
    for t in (1, 3)
        S = copy(Sin)
        for tau in 1:t
            S = max.(S, maxabs(ref[tau]))
        end
        CA = max(64.0, 16 * sqrt(P1 * t))
        dc, lc = absdiff(cpu[t], ref[t]); dcu = ulps(dc, S, T)
        dg, lg = gpu === nothing ? (fill(NaN, 6), 0) : absdiff(gpu[t], ref[t]); dgu = ulps(dg, S, T)
        envX = ones(6); xrun = false
        if any(>(CA), dcu) || any(>(CA), dgu)
            xrun = true
            envX = exact(T) do
                e = zeros(6)
                for pb in members
                    e = max.(e, ulps(first(absdiff(tracked(big_el, CPU, widen_rep(pb, BigFloat), t), ref[t])), S, T))
                end
                e
            end
        end
        thr = CA .* max.(envX, 1.0)
        xc = dcu ./ thr; xg = dgu ./ thr
        cc, lcc = gpu === nothing ? (fill(NaN, 6), 0) : absdiff(cpu[t], gpu[t]); ccu = ulps(cc, S, T)
        envT = ones(6); trun = false
        if any(>(32.0), ccu)
            trun = true
            e = zeros(6)
            for pb in members
                e = max.(e, ulps(first(absdiff(tracked(el, CPU, pb, t), cpu[t])), S, T))
            end
            envT = e
        end
        g = ccu ./ (32 .* max.(envT, 1.0))
        (wcx, vcx) = worst(xc); (wgx, vgx) = worst(xg); (wgg, vgg) = worst(g)
        verdict = (vcx <= 1 && (gpu === nothing || (vgx <= 1 && vgg <= 1)) && lc + lg + lcc == 0) ? "PASS" : "FAIL"
        push!(out, @sprintf("ROW | %s | %s | eta %.4g | P %d | t %d | C_A %.1f | X cpu %.3g (%s %.3g ulps) | X cuda %.3g (%s %.3g ulps) | envX %s %s | G %.3g (%s cc %.3g ulps) | envT %s %s | lost %d/%d/%d | %s",
                            inst.label, T, eta, P1 * t, t, CA, vcx, wcx, dcu[findfirst(==(wcx), COORDS)], vgx, wgx,
                            dgu[findfirst(==(wgx), COORDS)], xrun ? "run" : "lazy", xrun ? join(fmt.(envX), ",") : "-",
                            vgg, wgg, ccu[findfirst(==(wgg), COORDS)], trun ? "run" : "lazy", trun ? join(fmt.(envT), ",") : "-",
                            lc, lg, lcc, verdict))
    end
    return out
end

function main_u3()
    insts = u3_instances()
    println("U3 instances: ", length(insts), ", N = ", U3_N, ", threads ", Threads.nthreads(), ", gpu ", GPU_OK, ", U3_F32 ", U3_F32,
            ", src ", pathof(Octopus))
    bases = Dict(T => O._contract_default_initial_rep(U3_N, T) for T in U3_PREC)
    nfail = 0
    for inst in insts, T in U3_PREC
        t0 = time()
        rows = try
            u3_measure(inst, T, bases[T])
        catch err
            ["ROW | $(inst.label) | $(T) | ERROR $(short(err))"]
        end
        for r in rows
            occursin("FAIL", r) || occursin("ERROR", r) ? (nfail += 1) : nothing
            println(r, @sprintf(" | %.1f s", time() - t0))
        end
        flush(stdout)
    end
    println("U3 DONE: ", nfail, " rows failing or in error")
end
main_u3()
