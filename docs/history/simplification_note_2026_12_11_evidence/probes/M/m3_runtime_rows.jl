# M3: a 256-bit route for the regime table's runtime rows (the bare and surveyed zero-voltage RF cavities), and a
# check of what a Float32 row's 256-bit reference carries (tree 634d7d3).
# (1) The parameters: a spec row's Float32 instance is `_with_numeric_type(spec, Float32)` (the Float64 literals kept,
#     converted at compile), and its 256-bit build `_cross_backend_in_precision(el32, BigFloat)` keeps the same
#     literals: the reference runs the LITERAL problem, the Float32 arm the literal rounded to Float32. Printed: the
#     compiled parameter of a drift (L = 0.35) and of an RF cavity in Float32 and in the BigFloat build of the Float32
#     instance.
# (2) The runtime rows: the regime table builds them inline from literals (`compile_runtime(P(spec))`, and
#     `_attach_survey(op, 100.0)` for the surveyed ones) and refuses to build in BigFloat by name
#     (`_cross_backend_regime_instances`: BigFloat is no precision of the measurement point), so the triage has no
#     reference for them. The route here: the same builder with P = _cross_backend_in_precision(., BigFloat) (the
#     literal problem, the convention every spec row's reference follows), measured as the triage measures a row.
include(joinpath(@__DIR__, "m_common.jl"))
const MN = parse(Int, get(ENV, "M_N", "2000"))

println("== (1) what a Float32 row's 256-bit reference carries ==")
d32 = O._cross_backend_in_precision(DriftSpec(L=0.35), Float32)
dB = O._cross_backend_in_precision(d32, BigFloat)
op32 = compile_runtime(d32); opB = compile_runtime(dB)
println("drift L = 0.35: stored params of the Float32 instance ", getfield(d32, :params), "; compiled Float32 L = ", op32.L,
        " (", big(op32.L), "); compiled BigFloat-of-Float32 L = ", opB.L, "; their relative difference ",
        Float64((big(op32.L) - opB.L) / opB.L))
r32 = O._cross_backend_in_precision(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5), Float32)
rB = O._cross_backend_in_precision(r32, BigFloat)
c32 = compile_runtime(r32); cB = compile_runtime(rB)
for f in fieldnames(typeof(c32))
    v32 = getfield(c32, f); vB = getfield(cB, f)
    (v32 isa AbstractFloat && vB isa AbstractFloat) || continue
    println("  rf thick field ", f, ": Float32 ", v32, ", BigFloat build of the Float32 instance ", Float64(vB),
            ", relative ", vB == 0 ? 0.0 : Float64((big(v32) - vB) / vB))
end

println("\n== (2) the runtime rows with a 256-bit builder ==")
P(T) = s -> O._cross_backend_in_precision(s, T)
rf_spec(L, e0) = ThinRFCavitySpec(400.8e6; voltage=0.0, e0=e0, mc2=PMASS_EV, L=L)
const BUILDERS = Dict(
    "rf bare, zero voltage, thin" => T -> compile_runtime(P(T)(rf_spec(0.0, 275.0e9))),
    "rf bare, zero voltage, thick" => T -> compile_runtime(P(T)(rf_spec(0.5, 275.0e9))),
    "rf surveyed, zero voltage, thin" => T -> O._attach_survey(compile_runtime(P(T)(rf_spec(0.0, 2.5e9))), 100.0),
    "rf surveyed, zero voltage, thick" => T -> O._attach_survey(compile_runtime(P(T)(rf_spec(0.5, 2.5e9))), 100.0))
bases = Dict(T => O._contract_default_initial_rep(MN, T) for T in PRECISIONS)
for (label, builder) in sort!(collect(BUILDERS); by=first), T in PRECISIONS
    el = regime_row(T, label).element
    mine = builder(T)
    same = bitwise_all(O._cross_backend_agreement(tracked(el, CPU, bases[T], 3), tracked(mine, CPU, bases[T], 3)))
    big_el = builder(BigFloat)
    cls = O._tracked_rounding_class(el); ct = cls.turns
    base = bases[T]
    c1 = tracked(el, CPU, base, ct)
    g1 = GPU === nothing ? nothing : with_gpu_lock(() -> tracked(el, GPU, base, ct))
    ref = tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
    rec = Dict{Symbol,Any}(:notes => String[])
    verify_reference!(rec, big_el, base, ct)
    dc = nt_ulps(distance(c1, ref, base, T))
    dg = g1 === nothing ? nothing : nt_ulps(distance(g1, ref, base, T))
    members = [perturbed(base, m) for m in 1:MEMBERS]
    envT = maxenv([distance(tracked(el, CPU, pb, ct), c1, base, T; scale_from=ref) for pb in members])
    envX = maxenv([distance(tracked(big_el, CPU, widen_rep(pb, BigFloat), ct), ref, base, T) for pb in members])
    cc = g1 === nothing ? nothing : cc_ulps(O._cross_backend_agreement(c1, g1))
    leaves = [string(t) for (t, _) in float_leaves!(Dict{DataType,String}(), big_el, "op") if t !== BigFloat]
    println(@sprintf("ROW | %s | %s | t=%d | bound=%s | the builder reproduces the row: %s | cpu %s | gpu %s | cc %s | envT %s | envX %s | C_A max(envX,1) %s | ref: %s | non-BigFloat leaves of the 256-bit op: %s",
        label, T, ct, something(O._cross_backend_bound(cls, T), "-"), same ? "bitwise" : "DIFFERS", nt_text(dc), dg === nothing ? "-" : nt_text(dg),
        cc === nothing ? "-" : nt_text(cc), nt_text(envT), nt_text(envX), fmt(C_A * max(nt_worst(envX).ulps, 1.0)), rec[:ref_check],
        isempty(leaves) ? "none" : join(leaves, ", ")))
    flush(stdout)
end
println("M3 runtime rows DONE")
