# Kernel-parameter bytes of the bends and the `:auto` segment plan of each lattice, one tree per process
# (plan step 9d unit SD). The lattices are cost.jl's (plan step 9b's probes/R1/cost.jl): the DBA ring of
# examples/twiss_dispersion_dba_ring.jl (nst 4, order 4), the MAD-X-translated cell
# (validation/reference/madx_translation_ptc_5.09.03.toml, nst 8, order 4) and the ESR (translated from a
# source outside the repository, nst 8, order 4), each as translated / drift-kick and with its bends :exact.
using Octopus
const O = Octopus
CUDA = O.CUDA
function remodel(spec, bm)
    spec isa ElementSpec || return spec
    p = copy(getfield(spec, :params))
    if spec isa ElementSpec{:line}
        p[:entries] = O.LineEntry[O.LineEntry(remodel(getfield(e, :spec), bm), copy(getfield(e, :path)), copy(getfield(e, :tags)),
                                              copy(getfield(e, :overrides))) for e in p[:entries]]
        return ElementSpec{:line}(p)
    end
    O.kind(spec) === :sbend || return spec
    p[:bend_model] = bm
    return typeof(spec)(p)
end
function build(lat, model)
    bm = model === :dk ? :drift_kick : :exact
    if lat == "dba"
        ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)
        QD = QuadrupoleSpec(L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
        QF = QuadrupoleSpec(L = 0.35, k1 = 1.5, nst = 4, integrator_order = 4)
        D = DriftSpec(L = 0.6)
        B = SBendSpec(L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4, bend_model = bm)
        RF = ThinRFCavitySpec(400.0e6; strength = 0.02, reference = ref)
        return BeamLine("DBA", QD, D, B, D, QF, D, B, D, QD, RF)
    end
    work = mktempdir()
    if lat == "cell"
        tab = O.TOML.parsefile("/tmp/claude-octopus-s9d/SD/base/validation/reference/madx_translation_ptc_5.09.03.toml")
        src = joinpath(work, "cell.madx"); write(src, tab["cases"][1]["source"])
        line = translate_madx(src; output = joinpath(work, "cell.jl"), nst = 8, integrator_order = 4, sequence = "cell").lattice.line
    else
        line = translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output = joinpath(work, "esr.jl"),
                              nst = 8, integrator_order = 4, sequence = "ring").lattice.line
    end
    return model === :dk ? line : remodel(line, bm)
end
function magnets(op)
    mags = Dict{Any,Int}()
    walk(x) = if x isa O.LatticeMagnet
        mags[typeof(x)] = get(mags, typeof(x), 0) + 1
    elseif x isa Tuple || x isa AbstractVector
        foreach(walk, x)
    elseif isstructtype(typeof(x)) && !(x isa Number) && !(x isa Symbol) && !(x isa AbstractString)
        for f in fieldnames(typeof(x)); isdefined(x, f) && walk(getfield(x, f)); end
    end
    walk(op)
    return mags
end
println("tree ", pathof(Octopus))
for lat in (isempty(ARGS) ? ("dba", "cell", "esr") : Tuple(ARGS)), model in (:exact, :dk), FT in (Float64, Float32)
    line = build(lat, model)
    FT === Float32 && (line = O._cross_backend_in_precision(line, Float32))
    op = compile_runtime(line)
    mags = magnets(op)
    for (T, n) in sort!(collect(mags); by = p -> -sizeof(p[1]))
        P = T.parameters
        P[9] === false && continue
        println("BENDRT ", lat, " ", model, " ", FT, " BEND=", P[9], " N=", P[3], " ORDER=", P[4], " NC=", P[7], " count ", n,
                " sizeof ", sizeof(T), " design ", length(P) >= 10 ? sizeof(P[10]) : 0)
    end
    nb = sum((n for (T, n) in mags if T.parameters[9] !== false); init = 0)
    bb = sum((sizeof(T) * n for (T, n) in mags if T.parameters[9] !== false); init = 0)
    println("BENDBYTES ", lat, " ", model, " ", FT, " bends ", nb, " bytes over bends ", bb, " magnets ", sum(values(mags)),
            " bytes over magnets ", sum(sizeof(T) * n for (T, n) in mags))
    s(i, a, ph) = a * sin(0.017 * i + ph)
    rep = Phase6DRep([FT(s(i, 1e-5, 0.0)) for i in 1:1024], [FT(s(i, 1e-6, 0.1)) for i in 1:1024], [FT(s(i, 1e-5, 0.2)) for i in 1:1024],
                     [FT(s(i, 1e-6, 0.3)) for i in 1:1024], [FT(s(i, 1e-3, 0.4)) for i in 1:1024], [FT(s(i, 1e-4, 0.5)) for i in 1:1024])
    dev = O._contract_rep_for_backend(rep, CUDABackend)
    resolved = O._resolve_execution_policy(CUDAExecutionPolicy(), dev)
    elems = op isa Tuple ? op : (op,)
    whole = Base.aligned_sizeof(typeof(CUDA.cudaconvert(elems)))
    plan = try
        O._cuda_segment_plan(resolved, dev, op, O.TrackingContext())
    catch e
        println("SEGMENTS ", lat, " ", model, " ", FT, " whole ", whole, " B, no plan: ", first(sprint(showerror, e), 160))
        continue
    end
    println("SEGMENTS ", lat, " ", model, " ", FT, " whole ", whole, " B, segments ", length(plan.starts), " bytes ", plan.bytes,
            " fixed ", plan.fixed, " limit ", plan.limit)
end
println("BYTES DONE")
