# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_warn.jl (reviewer RV, 2026-12-12): the neighbour
# audit of the large-step warning (`_warn_dk_large_step`, units U6 and U7). (1) Every compile route reaches it: a
# magnet the warning fires on (U7's: an SBend of 1.5 rad in one step, drift-kick, order 2) compiled through
# compile_runtime, a TrackingTask of a tuple, a `:line` spec, the Float32 build, the 256-bit reference build, a knob
# recompile (the angle a knob, set then compiled), each under a fresh TestLogger (maxlog is per logger): the warning's
# count and its remedy. (2) The verdict memo under concurrency: 48 distinct warned magnets compiled on 8 tasks at once,
# the memos emptied first, against the same magnets compiled serially: verdicts (warned or not, remedy) equal, the
# memo's entries. (3) The remedy search's cost: fresh compiles (memos emptied each time) over a grid of order-2 and
# order-4 drift-kick bends and mismatched multipoles, the slowest compiles and whether any names no remedy up to 64;
# then a line of 200 distinct warned magnets compiled cold.
using Octopus, Logging, Printf, Test
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
reset!() = (O._design_memo_reset!(O._DK_SURVIVAL_MEMO); O._design_memo_reset!(O._DK_SURVIVAL_DESIGNS); O._design_memo_reset!(O._DESIGN_MEMO))
warned(logger) = [r for r in logger.logs if occursin("large-step survival criterion", string(r.message))]
remedy(r) = (m = match(r"Set nst >= (\d+)", string(r.message)); m === nothing ? (occursin("No nst up to", string(r.message)) ? "none" : "?") : m[1])
function route(label, f)
    lg = TestLogger(min_level=Logging.Warn)
    out = try
        with_logger(f, lg)
        "ran"
    catch err
        "threw " * first(sprint(showerror, err), 160)
    end
    w = warned(lg)
    @printf("(1) %-62s %s; large-step warnings %d%s\n", label, out, length(w), isempty(w) ? "" : " (remedy nst $(remedy(w[1])))")
end
mag(a) = SBendSpec(L=1.0, angle=a, nst=1, integrator_order=2, bend_model=:drift_kick)
route("compile_runtime, Float64", () -> compile_runtime(mag(1.5)))
route("compile_runtime again (memo hit)", () -> compile_runtime(mag(1.5)))
route("compile_runtime of the magnet 1.5001 (the next route's)", () -> compile_runtime(mag(1.5001)))
route("a TrackingTask of (drift, magnet 1.5001, drift), executed one turn", () -> begin
    t = TrackingTask((DriftSpec(L=0.1), mag(1.5001), DriftSpec(L=0.1)))
    execute!(t, O._contract_default_initial_rep(4, Float64); turns=1)
end)
route("compile_runtime of the magnet 1.5002 (the next route's)", () -> compile_runtime(mag(1.5002)))
route("a :line spec holding magnet 1.5002, executed one turn", () -> begin
    t = TrackingTask((BeamLine("RVLINE", DriftSpec(L=0.1), mag(1.5002)),))
    execute!(t, O._contract_default_initial_rep(4, Float64); turns=1)
end)
route("the Float32 build", () -> compile_runtime(O._cross_backend_in_precision(mag(1.5003), Float32)))
route("the 256-bit reference build", () -> O._with_exact_reference(Float64) do
    setprecision(BigFloat, 256) do
        compile_runtime(O._cross_backend_exact_reference(mag(1.5004), Float64))
    end
end)
@knob rvwarn.ang = 1.0
route("a knob recompile (angle a knob, set to 1.5005)", () -> begin
    s = SBendSpec(L=1.0, angle=@knob_expr(rvwarn.ang), nst=1, integrator_order=2, bend_model=:drift_kick)
    set_knob!("rvwarn.ang", 1.5005)
    compile_runtime(s)
end)
route("a MAD-X translation (SBEND l=1 angle=1.5006, nst 1)", () -> mktempdir() do dir
    p = joinpath(dir, "in.madx")
    write(p, "BEAM, particle=proton, energy=275;\nb: sbend, l=1, angle=1.5006;\nd: drift, l=0.1;\nring: line=(d,b,d);\nUSE, SEQUENCE=ring;\n")
    t = translate_madx(p; nst=1)
    compile_runtime(t.elements["b"])
end)

# (2) the memo under concurrency
grid = [SBendSpec(L=1.0, angle=a, nst=n, integrator_order=o, bend_model=:drift_kick, k1=k)
        for a in (0.9, 1.2, 1.5), n in (1, 2), o in (2, 4), k in (-1.0, 0.0, -0.5, -2.0)]
function verdict(s)
    op = compile_runtime(s)
    v = first(O._dk_survival_judged(op))
    return (v.warns, v.nst_needed)
end
reset!()
serial = with_logger(NullLogger()) do
    [verdict(s) for s in grid]
end
reset!()
par = Vector{Any}(undef, length(grid))
with_logger(NullLogger()) do
    @sync for w in 1:8
        Threads.@spawn for i in w:8:length(grid)
            par[i] = verdict(grid[i])
        end
    end
end
@printf("(2) %d magnets (%d warned serially): concurrent verdicts equal to serial on %d; the verdict memo holds %d entries\n",
        length(grid), count(first, serial), count(i -> par[i] == serial[i], eachindex(grid)), length(O._DK_SURVIVAL_MEMO.table))

# (3) the remedy search's cost
cases = Any[]
for o in (2, 4), n in (1, 2, 4, 8), a in (0.4, 0.8, 1.2, 1.4), k in (-3.0, -1.0, 0.0, 1.0), f in (1.0, 1.001, 0.999)
    h = a / 1.0
    push!(cases, f == 1.0 ? SBendSpec(L=1.0, angle=a, nst=n, integrator_order=o, bend_model=:drift_kick, k1=k) :
                            MultipoleSpec(L=1.0, h=h, kn=(f * h, k), nst=n, integrator_order=o))
end
times = Float64[]; info = Any[]
with_logger(NullLogger()) do
    compile_runtime(cases[1])   # warm the code
    for s in cases
        reset!()
        t0 = time_ns()
        op = try compile_runtime(s) catch; nothing end
        dt = (time_ns() - t0) / 1e3
        op === nothing && continue
        v = first(O._dk_survival_judged(op))
        push!(times, dt); push!(info, (s, v))
    end
end
order = sortperm(times; rev=true)
nwarn = count(x -> x[2].warns, info); nnone = count(x -> x[2].warns && x[2].nst_needed === nothing, info)
@printf("(3) %d fresh compiles: %d warned, %d with no remedy up to 64; median %.0f us, slowest:\n", length(times), nwarn, nnone,
        sort(times)[cld(length(times), 2)])
for i in order[1:8]
    s, v = info[i]
    p = O.params(s)
    @printf("      %8.0f us  %s angle/h %s nst %d order %d kn %s: warns %s lost %d twin %d remedy %s\n", times[i], O.kind(s),
            string(get(p, :angle, get(p, :h, "?"))), get(p, :nst, 1), get(p, :integrator_order, 2), string(get(p, :kn, get(p, :k1, "-"))),
            v.warns, v.lost_pass, v.twin_pass, string(v.nst_needed))
end
# a line of 200 distinct warned magnets (each angle 1.4 rad in one step, order 4, k1 varied), cold
specs = [SBendSpec(L=1.0, angle=1.4, nst=1, integrator_order=4, bend_model=:drift_kick, k1=-1.0 - 1.0e-3 * i) for i in 1:200]
reset!()
t0 = time()
nw = with_logger(NullLogger()) do
    count(s -> O._dk_survival_judged(compile_runtime(s))[1].warns, specs)
end
@printf("(3) a line of 200 distinct magnets of 1.4 rad in one step, order 4, cold: %d warned, %.2f s\n", nw, time() - t0)
