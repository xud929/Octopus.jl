# Accuracy of every bend route against its 256-bit result, one tree per process (plan step 9d unit SD).
# For each instance and precision: the T element (`_cross_backend_in_precision`) tracked on the CPU and on
# CUDA (`track!`, the contract's default beam), and the 256-bit element of the SAME instance (the T spec
# widened) tracked on the CPU in BigFloat; each coordinate's worst |T - 256| over the beam in ulps of its
# scale (max |256| over the beam, eps in T). Instances: every regime-table row whose element compiles to
# a bend body (BEND true or :drift_kick; the triage's regime instances), plan step 9b's DK and FXR testset
# instances, the WB testset's, the DBA ring's bend, at both integrator orders (order 4 runs backward
# substeps). args: outfile npart turns
using Octopus
const O = Octopus
outfile, npart, turns = ARGS[1], parse(Int, ARGS[2]), parse(Int, ARGS[3])
const GPU = O._HAS_CUDA && O.CUDA.functional()
dk(; kw...) = SBendSpec(; bend_model=:drift_kick, kw...)
named = Pair{String,Any}[
    "DK triage instance" => dk(L=1.0, angle=0.1, nst=4, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02),
    "DK nst 1" => dk(L=1.0, angle=0.1, nst=1, bend_fringe=false),
    "DK nst 3" => dk(L=1.0, angle=0.1, nst=3, bend_fringe=false),
    "DK order 4 nst 4" => dk(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_fringe=false),
    "DK order 4 nst 3" => dk(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_fringe=false),
    "DK angle 0.5" => dk(L=1.0, angle=0.5, nst=4, bend_fringe=false),
    "DK angle 1.0 one step" => dk(L=1.0, angle=1.0, nst=1, bend_fringe=false),
    "DK h 0.1 b0 0.12" => dk(L=1.0, h=0.1, b0=0.12, nst=4, bend_fringe=false),
    "DK k1 0.3" => dk(L=1.0, angle=0.1, k1=0.3, nst=4),
    "DK order 4 k1 k2 skew" => dk(L=1.0, angle=0.1, k1=0.3, k2=2.0, ks=(0.0, 0.05), nst=3, integrator_order=4, bend_fringe=false),
    "DK PTC sbend_m4_n2" => dk(L=1.1, h=0.18, b0=0.18, nst=2, integrator_order=4, bend_fringe=true),
    "DK curved multipole K0" => MultipoleSpec(L=0.5, h=0.05, kn=(0.04, 0.3), nst=4),
    "DK curved multipole K0 h/2" => MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4),
    "FXR k1 0.3 nst 3" => dk(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4),
    "FXR k1 1.0 nst 3" => dk(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4),
    "FXR k1 1.0 nst 2" => dk(L=1.0, angle=0.1, k1=1.0, nst=2, integrator_order=4),
    "FXR dipole 0.6 rad per step" => dk(L=1.0, angle=1.2, nst=2, integrator_order=4),
    "WB 1e-3 L 0.5" => SBendSpec(L=0.5, angle=1.0e-3),
    "WB 1e-5 L 0.5" => SBendSpec(L=0.5, angle=1.0e-5),
    "WB 1e-7 L 0.5" => SBendSpec(L=0.5, angle=1.0e-7),
    "WB 1e-9 L 0.5" => SBendSpec(L=0.5, angle=1.0e-9),
    "WB 0.1 L 0.5" => SBendSpec(L=0.5, angle=0.1),
    "WB 0.1 L 2" => SBendSpec(L=2.0, angle=0.1),
    "WB 1e-7 L 2 nst 4" => SBendSpec(L=2.0, angle=1.0e-7, nst=4),
    "WB 1e-7 faces 0.1" => SBendSpec(L=0.5, angle=1.0e-7, e1=0.1, e2=0.1),
    "WB straight frame b0 2e-9" => SBendSpec(L=0.5, h=0.0, b0=2.0e-9),
    "WB straight frame b0 0.1 L 2" => SBendSpec(L=2.0, h=0.0, b0=0.1),
    "WB h 2e-5 b0 1.1e-5" => SBendSpec(L=0.5, h=2.0e-5, b0=1.1e-5),
    "WB h 2e-5 b0 0.9e-5" => SBendSpec(L=0.5, h=2.0e-5, b0=0.9e-5),
    "WB h 2e-5 b0 4e-5 (2h)" => SBendSpec(L=0.5, h=2.0e-5, b0=4.0e-5),
    "WB h 0.3 b0 0.16" => SBendSpec(L=2.0, h=0.3, b0=0.16),
    "WB h 0.3 b0 0.14" => SBendSpec(L=2.0, h=0.3, b0=0.14),
    "WB h 0.3 b0 0.6 (2h)" => SBendSpec(L=1.3, h=0.3, b0=0.6),
    "WB combined 1e-7 order 4" => SBendSpec(L=1.0, angle=1.0e-7, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4),
    "WB combined 0.1 order 4" => SBendSpec(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4),
    "WB quadrupole b0 2e-9 order 4" => QuadrupoleSpec(L=0.4, k1=1.7, b0=2.0e-9, nst=2, integrator_order=4),
    "WB quadrupole b0 0.01 order 4" => QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4),
    "WB sextupole b0 -0.02 order 4" => SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3, integrator_order=4),
    "order 2 h 0.3 b0 -0.14 nst 3 k1" => SBendSpec(L=1.2, h=0.3, b0=-0.14, k1=0.2, nst=3),
    "order 4 h 0.3 b0 -0.14 nst 3 k1" => SBendSpec(L=1.2, h=0.3, b0=-0.14, k1=0.2, nst=3, integrator_order=4),
    "DBA bend exact" => SBendSpec(L=1.0, h=0.2, b0=0.2, nst=4, integrator_order=4),
    "DBA bend dk" => SBendSpec(L=1.0, h=0.2, b0=0.2, nst=4, integrator_order=4, bend_model=:drift_kick),
]
bodies(op) = begin
    found = Any[]
    walk(x) = x isa O.LatticeMagnet ? push!(found, typeof(x).parameters[9]) :
              (x isa Tuple || x isa AbstractVector) ? foreach(walk, x) :
              (isstructtype(typeof(x)) && !(x isa Number) && !(x isa Symbol) && !(x isa AbstractString)) ?
              foreach(f -> isdefined(x, f) && walk(getfield(x, f)), fieldnames(typeof(x))) : nothing
    walk(op)
    found
end
rows = Pair{String,Any}[]
# the fingerprint's cases with a bend body (validation/lattice_magnet_fingerprint.jl of the running tree's
# checkout), its knob rows at their bend values, and its fused 20-element line
let src = read(joinpath(dirname(dirname(pathof(Octopus))), "validation", "lattice_magnet_fingerprint.jl"), String)
    include_string(Main, src[1:first(findfirst("mode = isempty(ARGS)", src)) - 1])
end
@eval @knob lmfp.k1 = 0.3
fpspecs = Dict{String,Any}()
for (name, thunk) in cases(Float64)
    spec = try thunk() catch; continue end
    fpspecs[name] = spec
    any(b -> b !== false, bodies(compile_runtime(spec))) && push!(rows, "fp: " * name => spec)
end
push!(rows, "fp: knob_b0_2 (b0 1e-3)" => SBendSpec(L=1.0, h=0.05, b0=1.0e-3, nst=2))
push!(rows, "fp: knob_b0_4 (b0 -2e-2)" => SBendSpec(L=1.0, h=0.05, b0=-2.0e-2, nst=2))
push!(rows, "fp: knob_b0_quad_2 (b0 1e-3)" => QuadrupoleSpec(L=0.4, k1=1.7, b0=1.0e-3, nst=2))
push!(rows, "fp: whole_line" => BeamLine("FPLINE", (fpspecs[n] for n in LINE)...))
for r in O._cross_backend_regime_instances(Float64)
    r.element isa O.AbstractElementSpec || continue          # a compiled row (a cavity) carries no bend
    any(b -> b !== false, bodies(compile_runtime(r.element))) && push!(rows, "regime: " * r.label => r.element)
end
append!(rows, named)
println("instances: ", length(rows), " (fingerprint and regime rows with a bend body ", length(rows) - length(named), ")")
open(outfile, "w") do io
    println(io, join(["instance", "T", "arm", "bodies", "x", "px", "y", "py", "z", "pz"], '\t'))
    for (label, spec) in rows, T in (Float64, Float32)
        specT = try O._cross_backend_in_precision(spec, T) catch e
            println("skip ", label, " ", T, ": ", sprint(showerror, e)[1:min(end, 120)]); continue
        end
        op = compile_runtime(specT)
        base = O._contract_default_initial_rep(npart, T)
        refrep, arrays = setprecision(BigFloat, 256) do
            opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
            rb = Phase6DRep((BigFloat.(a) for a in coordinate_arrays(base))...)
            track!(rb, (opB,), turns; policy=CPUThreadsExecutionPolicy(threads=1))
            rb, coordinate_arrays(rb)
        end
        arms = Pair{String,Any}[]
        cpu = deepcopy(base)
        track!(cpu, (op,), turns; policy=CPUThreadsExecutionPolicy())
        push!(arms, "CPU" => coordinate_arrays(cpu))
        if GPU
            dev = O._contract_rep_for_backend(base, CUDABackend)
            track!(dev, (op,), turns; policy=CUDAExecutionPolicy())
            push!(arms, "CUDA" => [Array(a) for a in coordinate_arrays(dev)])
        end
        for (arm, a) in arms
            u = map(1:6) do k
                fin = [i for i in 1:npart if isfinite(arrays[k][i])]
                isempty(fin) && return NaN
                scale = maximum(i -> abs(arrays[k][i]), fin)
                e = maximum(i -> abs(BigFloat(a[k][i]) - arrays[k][i]), fin)
                scale == 0 ? Float64(e) : Float64(e / BigFloat(eps(T(scale))))
            end
            println(io, join(Any[label, T, arm, join(string.(bodies(op)), ","), (round(v; sigdigits=4) for v in u)...], '\t'))
        end
        flush(io)
    end
end
println("ACCURACY DONE ", outfile)
