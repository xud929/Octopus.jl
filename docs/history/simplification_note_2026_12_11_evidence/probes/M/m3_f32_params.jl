# What a Float32 row's 256-bit reference holds (tree 634d7d3). The triage widens a Float32 instance by
# `_cross_backend_in_precision(el32, BigFloat)`, which keeps the spec's stored Float64 literals (m3_runtime_rows.jl,
# part 1: the compiled L of DriftSpec(L=0.35) is 0.35f0 in Float32 and the Float64 literal in the reference, 1.7e-8
# apart), so the reference runs the literal problem, and a Float32 arm's distance from it holds the rounding of its
# parameters to Float32 besides its arithmetic. Here, per instance: the Float32 CPU and CUDA arms against (a) that
# reference and (b) a reference built from the Float32-rounded parameters (every stored floating-point parameter
# replaced by Float64(Float32(v)), then widened), at the class's turns, N = M_N (2000); for case L also at 20 turns.
include(joinpath(@__DIR__, "m_common.jl"))
const MN = parse(Int, get(ENV, "M_N", "2000"))

r32(v::AbstractFloat) = Float64(Float32(v))
r32(v::Tuple) = map(r32, v)
r32(v::AbstractVector{<:AbstractFloat}) = map(r32, v)
r32(v) = v
function rounded_spec(el)
    el isa Tuple && return map(rounded_spec, el)
    K = typeof(el).parameters[1]
    p = Dict{Symbol,Any}(k => (k === :numeric_type ? v : r32(v)) for (k, v) in getfield(el, :params))
    return O._cross_backend_in_precision(ElementSpec{K}(p), BigFloat)
end
lit = Dict("drift L=0.35" => DriftSpec(L=0.35), "drift L=100" => DriftSpec(L=100.0),
           "quadrupole example" => O._example_measurement_point(:quadrupole),
           "sbend pole faces 0.1" => SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4),
           "rf thick" => ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5),
           "solenoid kn" => SolenoidSpec(L=0.8, ks=0.3, kn=(0.0, 0.2), nst=2))
T = Float32
base = O._contract_default_initial_rep(MN, T)
cases = Any[(n, O._cross_backend_in_precision(s, T), nothing) for (n, s) in sort!(collect(lit); by=first)]
push!(cases, ("lattice cell DBA (line of specs)", map(s -> O._cross_backend_in_precision(s, T), Tuple(O._lattice_cell_specs(:dba))), nothing))
caseL = only(l for (n, l) in O._cuda_split_point_lines(T) if n == "BBSCL case L, 8 cells")
push!(cases, ("case L 8 cells, 3 turns", caseL, 3))
push!(cases, ("case L 8 cells, 20 turns", caseL, 20))
for (name, el, turns) in cases
    ct = turns === nothing ? O._tracked_rounding_class(el).turns : turns
    c1 = tracked(el, CPU, base, ct)
    g1 = GPU === nothing ? nothing : with_gpu_lock(() -> tracked(el, GPU, base, ct))
    refA = tracked(widen_big(el), CPU, widen_rep(base, BigFloat), ct)
    refB = tracked(rounded_spec(el), CPU, widen_rep(base, BigFloat), ct)
    dA = nt_ulps(distance(c1, refA, base, T)); dB = nt_ulps(distance(c1, refB, base, T))
    gA = g1 === nothing ? nothing : nt_ulps(distance(g1, refA, base, T))
    gB = g1 === nothing ? nothing : nt_ulps(distance(g1, refB, base, T))
    gap = nt_ulps(distance(refB, refA, base, T))
    println(@sprintf("ROW | %-34s | turns %2d | CPU from the literal reference %s, from the Float32-parameter reference %s | CUDA %s / %s | the two references apart %s",
        name, ct, nt_text(dA), nt_text(dB), gA === nothing ? "-" : nt_text(gA), gB === nothing ? "-" : nt_text(gB), nt_text(gap)))
    flush(stdout)
end
println("M3 f32 params DONE")
