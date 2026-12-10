# R1 cost probe: per-turn time of a whole lattice, one tree per process.
# args: lattice (dba|esr) model (exact|dk) backend (cpu|cuda) npart turns reps
using Octopus
const O = Octopus
lat, model, backend = ARGS[1], Symbol(ARGS[2]), ARGS[3]
npart, turns, reps = parse(Int, ARGS[4]), parse(Int, ARGS[5]), parse(Int, ARGS[6])
bm = model === :dk ? :drift_kick : :exact
function remodel(spec)
    spec isa ElementSpec || return spec
    p = copy(getfield(spec, :params))
    if spec isa ElementSpec{:line}
        p[:entries] = O.LineEntry[O.LineEntry(remodel(getfield(e, :spec)), copy(getfield(e, :path)), copy(getfield(e, :tags)),
                                              copy(getfield(e, :overrides))) for e in p[:entries]]
        return ElementSpec{:line}(p)
    end
    O.kind(spec) === :sbend || return spec
    p[:bend_model] = bm
    return typeof(spec)(p)
end
function build()
    if lat == "dba"
        NST, ORDER = 4, 4
        ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)
        QD = QuadrupoleSpec(L = 0.25, kn = (0.0, -1.1), nst = NST, integrator_order = ORDER)
        QF = QuadrupoleSpec(L = 0.35, k1 = 1.5, nst = NST, integrator_order = ORDER)
        D = DriftSpec(L = 0.6)
        B = SBendSpec(L = 1.0, h = 0.2, b0 = 0.2, nst = NST, integrator_order = ORDER, bend_model = bm)
        RF = ThinRFCavitySpec(400.0e6; strength = 0.02, reference = ref)
        cell = BeamLine("DBA", QD, D, B, D, QF, D, B, D, QD, RF)
        return cell, ref
    elseif lat == "cell"
        work = mktempdir()
        tab = O.TOML.parsefile("/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ae96c90ae6b9200e1/validation/reference/madx_translation_ptc_5.09.03.toml")
        src = joinpath(work, "cell.madx"); write(src, tab["cases"][1]["source"])
        tr = translate_madx(src; output = joinpath(work, "cell.jl"), nst = 8, integrator_order = 4, sequence = "cell")
        line = tr.lattice.line
        return (model === :dk ? line : remodel(line)), nothing
    elseif lat == "esr"
        work = mktempdir()
        tr = translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output = joinpath(work, "esr.jl"),
                            nst = 8, integrator_order = 4, sequence = "ring")
        line = tr.lattice.line
        return (model === :dk ? line : remodel(line)), nothing
    end
end
line, ref = build()
const FT = length(ARGS) >= 7 && ARGS[7] == "f32" ? Float32 : Float64
FT === Float32 && (line = O._cross_backend_in_precision(line, Float32))
op = compile_runtime(line)
nb = Ref(0); nd = Ref(0)
function count_bends(x)
    if x isa O.LatticeMagnet
        B = typeof(x).parameters[end]
        B === :drift_kick && (nd[] += 1)
        B === true && (nb[] += 1)
    elseif x isa Tuple || x isa AbstractVector
        foreach(count_bends, x)
    else
        for f in fieldnames(typeof(x)); isdefined(x, f) && count_bends(getfield(x, f)); end
    end
end
try count_bends(op) catch end
println("LATTICE ", lat, " model ", bm, " compiled ", typeof(op).name.name, " exact-bend bodies ", nb[], " drift-kick bodies ", nd[])
function beam(n)
    s(i, a, ph) = a * sin(0.017 * i + ph)
    Phase6DRep([FT(s(i, 1e-5, 0.0)) for i in 1:n], [FT(s(i, 1e-6, 0.1)) for i in 1:n], [FT(s(i, 1e-5, 0.2)) for i in 1:n],
               [FT(s(i, 1e-6, 0.3)) for i in 1:n], [FT(s(i, 1e-3, 0.4)) for i in 1:n], [FT(s(i, 1e-4, 0.5)) for i in 1:n])
end
if backend == "cpu"
    pol = CPUThreadsExecutionPolicy(threads = Threads.nthreads())
    rep = beam(npart)
    track!(rep, op, 1; policy = pol)
    times = Float64[]
    for r in 1:reps
        global rep = beam(npart)
        GC.gc()
        t = @elapsed track!(rep, op, turns; policy = pol)
        push!(times, t / turns)
    end
    x = coordinate_arrays(rep)
    println("CHECK alive ", count(isfinite, x[1]), " of ", npart, " sum|x| ", sum(abs, filter(isfinite, x[1])))
else
    CUDA = O.CUDA
    pol = CUDAExecutionPolicy()
    dev = O._contract_rep_for_backend(beam(npart), CUDABackend)
    track!(dev, op, 1; policy = pol); CUDA.synchronize()
    times = Float64[]
    for r in 1:reps
        global dev = O._contract_rep_for_backend(beam(npart), CUDABackend)
        CUDA.synchronize()
        t = @elapsed (track!(dev, op, turns; policy = pol); CUDA.synchronize())
        push!(times, t / turns)
    end
    x = Array(coordinate_arrays(dev)[1])
    println("CHECK alive ", count(isfinite, x), " of ", npart, " sum|x| ", sum(abs, filter(isfinite, x)))
end
sort!(times)
println("RESULT ", lat, " ", bm, " ", backend, " ", FT, " npart ", npart, " turns ", turns, " per-turn min ", times[1], " median ", times[(end + 1) ÷ 2], " all ", join(round.(times; sigdigits = 4), ","))
