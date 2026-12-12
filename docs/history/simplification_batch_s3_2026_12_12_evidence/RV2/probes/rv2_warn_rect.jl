# rv2_warn_rect.jl (reviewer RV2, 2026-12-12): the large-step warning's remedy for rectangular drift-kick bends at
# integrator order 2 under unit F5's 0.1 m loss rule, on a finer grid than rv2_warn.jl's part (4): L 1, 2, 3 m, angles
# 0.6 to 2.0 rad in 0.1 steps, nst 1, faces e1 = e2 = angle / 2; per magnet the verdict (warns / silent), the remedy
# (or none up to 64), the magnet's and its twin's lost passes. Usage: julia --project=. rv2_warn_rect.jl
using Octopus, Logging, Printf
const O = Octopus
reset!() = (O._design_memo_reset!(O._DK_SURVIVAL_MEMO); O._design_memo_reset!(O._DK_SURVIVAL_DESIGNS); O._design_memo_reset!(O._DESIGN_MEMO))
println("# loss rule: ", isdefined(O, :_DK_SURVIVAL_LOSS) ? "$(O._DK_SURVIVAL_LOSS) m" : "1 m (no _DK_SURVIVAL_LOSS)")
none = 0; worst = 0
with_logger(NullLogger()) do
    for L in (1.0, 2.0, 3.0)
        line = String[]
        for a in 0.6:0.1:2.0
            reset!()
            s = SBendSpec(L=L, angle=a, e1=a / 2, e2=a / 2, nst=1, integrator_order=2, bend_model=:drift_kick)
            op = try compile_runtime(s) catch err; err end
            if op isa Exception
                push!(line, @sprintf("%.1f: threw", a)); continue
            end
            v = first(O._dk_survival_judged(op))
            r = !v.warns ? "silent" : v.nst_needed === nothing ? "NONE" : string(v.nst_needed)
            v.warns && v.nst_needed === nothing && (global none += 1)
            v.warns && v.nst_needed !== nothing && (global worst = max(worst, v.nst_needed))
            push!(line, @sprintf("%.1f: %s (lost %d, twin %d)", a, r, v.lost_pass, v.twin_pass))
        end
        println("L ", L, " m: ", join(line, "; "))
    end
end
println("# warned with no remedy up to 64: ", none, "; the largest remedy named: ", worst)
