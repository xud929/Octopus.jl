# Every route: handle hand-overs, results against a repeat, and (candidate) results with every reusable buffer poisoned by NaN.
# ARGS: kind, precision, budget seconds, comma separated route names or "all", luminosity on/off/both
include("common.jl"); include("detector.jl"); include("routes_list.jl")
const KIND = Symbol(ARGS[1]); const TT = ARGS[2] == "Float32" ? Float32 : Float64; const BUDGET = parse(Float64, ARGS[3])
const PICK = ARGS[4] == "all" ? String[] : String.(split(ARGS[4], ","))
const LUMS = get(ARGS, 5, "on") == "both" ? (true, false) : get(ARGS, 5, "on") == "on" ? (true,) : (false,)
const N = 20_000
if CAND
    Core.eval(P, quote
        const U5_POISON = Ref(false); const U5_NP = Ref(0)
        u5nan!(a) = (fill!(a, eltype(a)(NaN)); U5_NP[] += 1; a)
        function _cuda_pic_forward_fft!(spectral, plans, planes)
            spectral .= planes
            _cuda_pic_plan!(plan_fft!, plans, spectral) * spectral
            U5_POISON[] && u5nan!(planes)          # does anything read the planes after their transform?
            return spectral
        end
        function _cuda_pic_inverse_fft!(charge, plans, spectral)
            _cuda_pic_plan!(plan_bfft!, plans, spectral) * spectral
            scale = one(eltype(charge)) / (size(charge, 1) * size(charge, 2))
            charge .= real.(spectral) .* scale
            U5_POISON[] || return charge
            phi = copy(charge); u5nan!(charge); u5nan!(spectral)   # does anything read either, expecting more than the potential?
            return phi
        end
        function _cuda_pic_release_plans!(workspace::_CUDAPICWorkspace)
            plans = workspace.mesh_green_cache.plans
            try
                CUDA.synchronize()
            finally
                while !isempty(plans); finalize(pop!(plans).second); end
            end
            if U5_POISON[]                          # what one collision leaves must not matter to the next
                for e in values(workspace.wavefront_cache)
                    for a in (e isa NamedTuple ? values(e.arrays) : (e,)); a isa CUDA.CuArray && u5nan!(a); end
                end
                foreach(u5nan!, (workspace.batch_charges, workspace.batch_Ex, workspace.batch_Ey, workspace.charges...,
                                 workspace.luminosity_q1, workspace.luminosity_q2))
            end
            return nothing
        end
    end)
end
function once(s, poison)
    CAND && (P.U5_POISON[] = poison; P.U5_NP[] = 0)
    bs = pair(N); art = RunArtifact(; storage=:memory); t = newtask(s; artifact=art)
    execute!(t, bs...; turns=3)
    l = try copy(read(TaskOutput(art), :luminosity; name="ip").value) catch; Float64[] end
    return (; x=snap(bs), l, np=CAND ? P.U5_NP[] : 0, left=nplans(t))
end
reld(a, b) = length(a) == length(b) ? (isempty(a) ? 0.0 : maximum(abs, a ./ b .- 1)) : Inf
for (name, kw) in selected(KIND === :pic ? PICROUTES : GPICROUTES, PICK), lum in LUMS
    time() - T0 > BUDGET && (println("NOT RUN ", name, " lum ", lum); continue)
    try
        s = mksolver(TT, KIND, 4, 32; kw..., (lum ? (;) : (; luminosity_schedule=AtTurns(Int[])))...)
        once(s, false); u5reset()
        a = once(s, false); c = u5counts(); b = once(s, false)
        @printf("%-5s %-24s %s lum %-5s | repeat %.1e lum %.1e | left %d | %s", KIND, name, TT, lum, worst(b.x, a.x), reld(b.l, a.l), a.left, c)
        if CAND
            p = once(s, true)
            @printf(" | poisoned %d buffers: %.1e lum %.1e finite %s", p.np, worst(p.x, a.x), reld(p.l, a.l), all(x -> all(v -> all(isfinite, v), x), p.x))
        end
        println()
    catch e
        println("FAILED ", KIND, " ", name, " lum ", lum, ": ", first(sprint(showerror, e), 300))
    end
    flush(stdout)
end
println("# elapsed ", round(time() - T0; digits=1))
