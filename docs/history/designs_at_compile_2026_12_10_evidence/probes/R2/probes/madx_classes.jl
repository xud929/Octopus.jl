# R2 addendum-2 probe: the MAD-X-translated ESR's drift-kick bends under fix unit FX1's edges: does every one keep a
# measured class (the kick dipole at the curvature after the fold, the on-axis departure small), or do some go
# UNMEASURED? Both integrator orders; classes per regime, the mismatch and departure ranges, the class lookup's time.
using Octopus
const O = Octopus
work = mktempdir()
for order in (2, 4)
    tr = translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output=joinpath(work, "esr$(order).jl"),
                        nst=8, integrator_order=order, sequence="ring")
    line = tr.lattice.line
    flat = Any[]
    walk(e) = e isa O.AbstractElementSpec && kind(e) === :line ? foreach(walk, O._line_members(e)) : push!(flat, e)
    try
        walk(line)
    catch
        flat = collect(line)
    end
    ops = [Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do; compile_runtime(e); end for e in flat]
    bare(op) = (while op isa O.MisalignedElement || op isa O.RefTilted; op = op.inner; end; op)
    dks = [bare(op) for op in ops if bare(op) isa O.LatticeMagnet && typeof(bare(op)).parameters[9] === :drift_kick]
    regimes = Dict{String,Int}()
    mism = Float64[]; dep = Float64[]
    t = @elapsed for op in dks
        c = O._cross_backend_rounding(op)
        key = (c.measured ? "measured " : "UNMEASURED ") * first(c.regime, 70)
        regimes[key] = get(regimes, key, 0) + 1
    end
    for op in dks
        push!(mism, Float64(O._dk_dipole_mismatch(op)))
        isdefined(O, :_dk_design_departure) && push!(dep, O._dk_design_departure(op, 3))
    end
    println("ESR order ", order, ": elements ", length(flat), ", drift-kick bodies ", length(dks), ", class lookups ", round(t; digits=3), " s")
    for (k, v) in sort(collect(regimes); by=last, rev=true)
        println("   ", v, "  ", k)
    end
    println("   mismatch |h - K0|/|h| max ", isempty(mism) ? NaN : maximum(mism), "; departure max ", isempty(dep) ? "n/a" : maximum(dep))
end
