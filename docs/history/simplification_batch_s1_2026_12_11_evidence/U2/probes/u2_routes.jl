# U2 probe: the 256-bit routes of section 3, red on the base (3962dce) and green on U2's tree, through src/ alone
# (no probe seam installed). Usage: jl-U2 --project=<tree> --threads=4 u2_routes.jl <tree>
# Per family: the build of the reference, a 16-particle run, and the triage's three verifications
# (`verify_reference!`: every float leaf a BigFloat, the 2^-180 nudge, the 512-bit run), on both precisions.
const TREE = ARGS[1]
ENV["OCTOPUS_TRIAGE_ONLY"] = "__u2_no_instance__"
ENV["OCTOPUS_TRIAGE_N"] = "16"
using Octopus
const O = Octopus
redirect_stdout(devnull) do
    include(joinpath(TREE, "validation", "rounding_triage.jl"))
end
setprecision(BigFloat, 256)
const NEW = isdefined(O, :_with_exact_reference)
println("tree ", TREE, " new routes: ", NEW, " threads ", Threads.nthreads())
step(name, f) = try
    r = f(); println("  ", name, ": ok", r === nothing ? "" : " -- " * string(r)); true
catch err
    println("  ", name, ": ", first(replace(sprint(showerror, err), r"\s+" => " "), 300)); false
end
scoped(f, T) = NEW ? O._with_exact_reference(f, T) : f()
bigbuild(el, T, label) = NEW ? O._cross_backend_exact_reference(el, T; label=label) : widen_big(el)

println("== (1) the strong beam, elliptic 110 x 12 um, Float64: the 256-bit build and a run")
el = GaussianStrongBeamSpec(; kbb=1.0e-8, beta=(1.0, 1.0), sigma=(110.0e-6, 12.0e-6), ns=1)
step("build + 2-particle run", () -> begin
    b = O._cross_backend_in_precision(el, BigFloat)
    rep = widen_rep(O._contract_default_initial_rep(2, Float64), BigFloat)
    O._cross_backend_track!(rep, b, CPU, 1); rep.x[1] end)
println("== (2) the turn-table refusal's advice (M/repro_turntable_bigfloat.jl)")
t64 = TurnTable([0.01, -0.02, 0.03]; name="repro")
spec = ThinRFCavitySpec(197.0e6; strength=1.0e-4, gamma0=10.0, phase_noise=t64)
step("(a) compile_runtime of the spec widened to BigFloat (refused, the advice)", () -> compile_runtime(O._with_numeric_type(spec, BigFloat)))
step("(b) TurnTable(BigFloat[...]; name), the advice followed", () -> TurnTable(BigFloat.(t64.offsets); name="repro").digest == t64.digest)
step("(c) the advice followed: compile and track", () -> begin
    tB = TurnTable(BigFloat.(t64.offsets); name="repro")
    p = Dict{Symbol,Any}(k => v for (k, v) in getfield(spec, :params)); p[:phase_noise] = tB; p[:numeric_type] = BigFloat
    op = compile_runtime(ElementSpec{:thin_rf_cavity}(p))
    task = TrackingTask((op,); loss_report=false)
    rep = widen_rep(O._contract_default_initial_rep(2, Float64), BigFloat)
    execute!(task, rep; turns=2); typeof(op) end)
println("== (3) the drawing kinds: a BigFloat line holding a drawing element, outside the reference's scope")
rad = LumpedRadSpec(; damping_turns=(4000.0, 4000.0, 2000.0), beta=(0.8, 0.072, 90.0), alpha=(0.0, 0.0, 0.0),
                    emit=(1.0e-8, 1.0e-9, 1.0e-5))
step("refused outside the scope (expected on both trees)", () -> begin
    rep = widen_rep(O._contract_default_initial_rep(2, Float64), BigFloat)
    track!(rep, (compile_runtime(O._with_numeric_type(rad, BigFloat)),), 1) end)
println("== (4) ParticleLinear6D in BigFloat")
step("ParticleLinear6D(Linear6DSpec{BigFloat}-widened)", () -> begin
    r = regime_row(Float64, "linear6d particle tunes").element
    typeof(compile_runtime(O._cross_backend_in_precision(r, BigFloat))) end)
println("== (5) the runtime RF rows' BigFloat build")
step("_cross_backend_regime_instances(BigFloat) / the row's builder", () -> NEW ?
    typeof(O._cross_backend_runtime_reference("rf surveyed, zero voltage, thick", Float32)) :
    O._cross_backend_regime_instances(BigFloat))
println("== (6) the reference of each family, verified (the triage's three checks), both precisions, 16 particles")
labels = ["gaussian_strong_beam", "new example: gaussian_strong_beam", "rf modulated", "crab modulated",
          "linear6d particle tunes", "the backend-consistency script's composed line", "radiation exciting",
          "radiation exciting in maps", "rf bare, zero voltage, thin", "rf surveyed, zero voltage, thick",
          "strong beam 110 x 12 um, elliptic"]
insts = Dict(i.label => i for i in all_instances())
for label in labels
    haskey(insts, label) || (println("  [no instance ", label, "]"); continue)
    inst = insts[label]
    for T in PRECISIONS
        base = O._contract_default_initial_rep(16, T)
        rec = Dict{Symbol,Any}(:notes => String[])
        ok = try
            scoped(T) do
                el = inst.build(T)
                big_el = NEW ? bigbuild(el, T, label) : inst.bigbuild(el, T)
                ct = O._tracked_rounding_class(el).turns
                t0 = time()
                tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
                rec[:t] = time() - t0
                verify_reference!(rec, big_el, base, ct)
            end
            true
        catch err
            rec[:ref_check] = "NO ROUTE: " * first(replace(sprint(showerror, err), r"\s+" => " "), 260)
            false
        end
        println("  ", rpad(label, 52), " ", rpad(string(T), 8), " ", get(rec, :ref_check, "?"),
                haskey(rec, :t) ? " (run " * string(round(rec[:t]; digits=2)) * " s)" : "")
        flush(stdout)
    end
end
println("DONE")
