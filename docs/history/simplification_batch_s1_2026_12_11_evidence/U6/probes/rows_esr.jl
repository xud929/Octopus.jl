# U6 probe: C3o's inputs on the instance table's rows in the warning's family (`_cross_backend_regime_instances`, every
# Float64 row whose element compiles to a curved LatticeMagnet whose kick carries a dipole, both integrator orders) and
# on the translated ESR's curved bodies whose kick carries a dipole (translate_madx at nst 8, integrator orders 4 and 2;
# the drift-kick bodies of plan step 9d's evidence, `R2/probes/madx_classes.jl`). The twin from the compiled magnet's own
# values (`rebuild` in lib.jl). Rows: probe and beams; ESR: the probe at the four amplitudes over 100 passes per distinct
# body, no beam. CPU, Float64, base tree 65d772b.
# run: jl-U6 --project=. rows_esr.jl > out/rows_esr.tsv
include(joinpath(@__DIR__, "lib.jl"))
inscope(op) = op isa O.LatticeMagnet && typeof(op).parameters[8] && (typeof(op).parameters[3] > 0 || typeof(op).parameters[7] > 0) &&
              !iszero(O._dk_dipole(op.kn, op.psi))
println("# regime rows (Float64)")
for r in O._cross_backend_regime_instances(Float64)
    r.element isa O.AbstractElementSpec || continue
    op = try bare(build(r.element)) catch; continue end
    inscope(op) || continue
    tw = twin_of(op)
    m = measure(op, tw)
    println("ROW\t", order_of(op), "\t", r.label, "\t", r.edge, "\tnst=", op.nst, "\t", fmt(m))
    flush(stdout)
end
work = mktempdir()
for order in (4, 2)
    tr = quiet(() -> translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output=joinpath(work, "esr$(order).jl"),
                                    nst=8, integrator_order=order, sequence="ring"))
    flat = Any[]
    walk(e) = e isa O.AbstractElementSpec && kind(e) === :line ? foreach(walk, O._line_members(e)) : push!(flat, e)
    try
        walk(tr.lattice.line)
    catch
        flat = collect(tr.lattice.line)
    end
    ops = [bare(build(e)) for e in flat]
    sc = [op for op in ops if inscope(op)]
    dk = count(op -> route(op) === :drift_kick, sc)
    uniq = unique(sc)
    println("# ESR order ", order, ": elements ", length(flat), ", in the warning's family ", length(sc), " (drift-kick bodies ", dk,
            "), distinct ", length(uniq))
    nlost = 0; nc0 = 0
    for op in uniq
        tw = twin_of(op)
        m = measure(op, tw; beams=false)
        nc0 += m.w0
        any(p -> p[1] > 0 || p[2] > 0, m.pr) && (nlost += 1)
        println("ESR\t", order, "\tL=", op.L, " h=", op.h, " b0=", op.b0, " kn=", op.kn, " nst=", op.nst, "\t", fmt(m))
    end
    println("# ESR order ", order, ": distinct bodies whose drift-kick probe is lost within 100 passes at any amplitude: ", nlost,
            "; C0 warned ", nc0)
    flush(stdout)
end
