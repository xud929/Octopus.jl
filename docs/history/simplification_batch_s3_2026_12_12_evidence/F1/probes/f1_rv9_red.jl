# numactl --cpunodebind=0 --membind=0 jl-F1 --project=<tree> --threads=4 f1_rv9_red.jl (unit F1, 2026-12-12; leads RV-9, RV-12):
# the reader and the suite's rule (each tree's own: on df4f7f0 an aperture row's every loss exempt, `inst.aperture`; on
# F1's tree the losses an aperture stopped alone, the task's loss record) on: (a) an aperture keeping every particle
# before a lens that turns some past the plane (lost in the drift after it, not to the aperture); (b) a drift and a 1 nm
# aperture (the beam killed whole); (c) a line holding a quarter-turn bend whose CUDA arm (synthetic) loses one particle;
# (d) the phase-space reset's class point at 3 turns on the CPU arm (`arms = :cpu`). Float64, 400 particles. Printed per
# case: the rule's verdict and reasons, the reader's violations and named sentences.
using Octopus, Logging
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
T = Float64
quiet(f) = with_logger(f, NullLogger())
function rule(r, el, row_turns)
    reasons = String[]
    row_turns >= 1 || push!(reasons, "the row's turns are $(row_turns)")
    r.verified || push!(reasons, "the reference did not verify")
    dying = if hasproperty(r, :losses)
        sort!([t for (t, l) in r.losses if l.dead > l.stopped])
    else
        aperture = any(op -> op isa O.Aperture, O._rounding_compiled_ops(el))
        aperture ? Int[] : sort!([t for (t, a) in r.alive if a != r.n])
    end
    isempty(dying) || push!(reasons, "the CPU arm's beam loses particles at turns $(dying) (no aperture stopped them)")
    append!(reasons, r.violations)
    return reasons
end
function show(label, r, el, row_turns)
    reasons = rule(r, el, row_turns)
    println(label, ": the suite's rule ", isempty(reasons) ? "GREEN" : "RED", "; violations $(length(r.violations)), named $(length(r.named))")
    foreach(v -> println("      RED ", first(v, 260)), reasons)
    foreach(v -> println("      NAMED ", first(v, 260)), r.named)
end
lensloss = (ApertureSpec(shape=:rectangle, x_limit=1.0, y_limit=1.0), ThinQuadrupoleSpec(k1l=2.0e4), DriftSpec(L=1.0))
show("(a) an aperture keeping every particle, then a lens turning some past the plane",
     quiet(() -> O._rounding_read("(a)", lensloss, T; turns=1, arms=:cpu)), lensloss, 1)
killed = (DriftSpec(L=0.1), ApertureSpec(shape=:ellipse, x_limit=1.0e-9, y_limit=1.0e-9))
show("(b) a drift and a 1 nm aperture", quiet(() -> O._rounding_read("(b)", killed, T; turns=2, arms=:cpu)), killed, 2)
qline = (DriftSpec(L=0.5), SBendSpec(L=1.0, h=2.5, b0=2.5))
lose3(series) = Dict(t => (a = [copy(v) for v in coordinate_arrays(rep)]; foreach(v -> v[3] = NaN, a); O.Phase6DRep(a...))
                     for (t, rep) in series)
show("(c) a line holding a quarter-turn bend, a synthetic CUDA arm losing one particle",
     quiet(() -> O._rounding_read("(c)", qline, T; turns=1, cuda_series=lose3)), qline, 1)
psr = O._rounding_owned(:phase_space_reset, O._example_measurement_point(:phase_space_reset))
show("(d) the phase-space reset's class point, 3 turns, the CPU arm alone",
     quiet(() -> O._rounding_read("(d)", psr, T; turns=3, arms=:cpu)), psr, 3)
