# (F5, 2026-12-12: unit U7's routes.jl, the instance table read through its current name `_rounding_instances(T)`,
# formerly `_cross_backend_regime_instances(T)`; nothing else changed)
# U7 probe (2026-12-11): the routes that compile order-2 curved drift-kick magnets whose kick carries a dipole, and
# the large-step warnings each now prints (the tree with the scope widened; every warning read from the compile's
# logs, `_id` lattice_dk_large_step_*, split by the `integrator_order` it names):
#   1. the rounding instance table's rows (`_cross_backend_regime_instances`, Float64 and Float32: the rows the
#      contracts, `validation/tracking_backend_consistency.jl`, `validation/rounding_triage.jl` and the suite compile);
#   2. the translated ESR (esr-main-10GeV-HSR275-1IP.seq, sequence ring) at the translator's default order 2 and nst
#      8, and at nst 1, 2 and 4 (a user's coarser translation), each compiled whole;
#   3. the translated HSR (the PTC reference's two sequences, hsr_00's and hsr_08's archive entries) at order 2, nst 8
#      and 2;
#   4. the `:drift_kick` cases the fingerprint (`validation/lattice_magnet_fingerprint.jl`), the rounding triage and
#      the GPU element survey name (rebuilt here from their spellings);
#   5. the translator's own suite inputs do not need this probe: their suite files run (out/suite_*.out).
# Per route: the elements in the warning's family (a curved LatticeMagnet whose kick carries a dipole) by order, the
# distinct ones, the warnings, and each warning's magnet, passes and remedy.
# run: jl-U7 --project=. routes.jl > out/routes.out
using Octopus, Logging, Printf, Test
const O = Octopus
quiet(f) = with_logger(f, NullLogger())
bare(op) = (while op isa O.MisalignedElement || op isa O.RefTilted; op = op.inner; end; op)
inscope(op) = op isa O.LatticeMagnet && typeof(op).parameters[8] && (typeof(op).parameters[3] > 0 || typeof(op).parameters[7] > 0) &&
              !iszero(O._primal(real(O._dk_dipole(op.kn, op.psi))))
function logged(f)
    logs, v = Test.collect_test_logs(f)
    w = filter(l -> l.level == Logging.Warn && startswith(string(get(l.kwargs, :_id, l.id)), "lattice_dk_large_step"), logs)
    return v, w
end
fmtw(l) = @sprintf("order %s L %.4g h %.4g b0 %.4g K0 %.4g nst %s lost %s twin %s nst_needed %s", get(l.kwargs, :integrator_order, "?"),
                   l.kwargs[:L], l.kwargs[:h], l.kwargs[:b0], l.kwargs[:K0], l.kwargs[:nst], l.kwargs[:lost_pass], l.kwargs[:twin_pass],
                   something(l.kwargs[:nst_needed], "none"))
function flatten(line)
    flat = Any[]
    walk(e) = e isa O.LineEntry ? walk(getfield(e, :spec)) :
              e isa O.AbstractElementSpec && kind(e) === :line ? foreach(walk, O.line_entries(e)) : push!(flat, e)
    walk(line)
    return flat
end
function family(flat)
    ops = Any[]
    for e in flat
        op = try bare(quiet(() -> compile_runtime(e))) catch; nothing end
        inscope(op) && push!(ops, op)
    end
    return ops
end
println("== 1. the rounding instance table's rows")
for T in (Float64, Float32)
    rows = O._rounding_instances(T)
    n = Dict(2 => 0, 4 => 0); nw = Dict(2 => 0, 4 => 0)
    for r in rows
        r.element isa O.AbstractElementSpec || continue
        flat = kind(r.element) === :line ? flatten(r.element) : Any[r.element]
        for e in flat
            op, w = logged(() -> try bare(compile_runtime(e)) catch; nothing end)
            inscope(op) || continue
            ord = typeof(op).parameters[4]
            n[ord] += 1; nw[ord] += length(w)
            for l in w
                println("  ", T, " row \"", r.label, "\": ", fmtw(l))
            end
        end
    end
    println("  ", T, ": ", length(rows), " rows; elements in the warning's family at order 2: ", n[2], " (warned ", nw[2], "), at order 4: ", n[4],
            " (warned ", nw[4], ")")
end
flush(stdout)
function translated(path, nst, order; sequence)
    work = mktempdir()
    return quiet(() -> translate_madx(path; output=joinpath(work, "t.jl"), nst=nst, integrator_order=order, sequence=sequence))
end
function route_report(name, tr)
    flat = flatten(tr.lattice.line)
    fam = family(flat)
    _, w = logged(() -> compile_runtime(tr.lattice.line))
    t = @elapsed quiet(() -> compile_runtime(tr.lattice.line))
    println(@sprintf("  %-44s elements %5d, in the family %4d (distinct %3d), warnings at the line's compile %d, a warm recompile %.3f s",
                     name, length(flat), length(fam), length(unique(fam)), length(w), t))
    for l in w
        println("      ", fmtw(l))
    end
    flush(stdout)
end
println("== 2. the translated ESR at order 2")
for nst in (8, 4, 2, 1)
    route_report("ESR order 2 nst $nst", translated("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq", nst, 2; sequence="ring"))
end
println("== 3. the translated HSR at order 2")
let work = mktempdir()
    run(`unzip -q /cfs/ad/dxu/Downloads/261129/EIC-HSR-main.zip -d $work`)
    for (entry, seq) in (("EIC-HSR-main/hi-2s/p-hiacc-275-10/hsr.madx", "hsr_hi_8s_2s"), ("EIC-HSR-main/hi-8s-2c/275-10-collision/hsr.madx", "hsr_hi_n"))
        path = joinpath(work, entry)
        for nst in (8, 2)
            tr = try
                cd(() -> translated(path, nst, 2; sequence=seq), dirname(path))
            catch e
                println("  ", entry, " nst ", nst, ": translation failed: ", first(sprint(showerror, e), 200)); continue
            end
            route_report("HSR $(seq) order 2 nst $nst", tr)
        end
    end
end
println("== 4. the drift-kick cases the scripts name")
cases = Any[]
for T in (Float64, Float32), nst in (1, 2, 4), ord in (2, 4)
    push!(cases, ("fingerprint sbend_dk_nst$(nst)_o$(ord) $T", SBendSpec{T}(L=1.0, angle=0.1, nst=nst, integrator_order=ord, bend_model=:drift_kick)))
end
push!(cases, ("fingerprint/triage drift-kick body with faces and fint", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)))
for (label, spec) in cases
    _, w = logged(() -> compile_runtime(spec))
    println("  ", rpad(label, 60), " warnings ", length(w), isempty(w) ? "" : "  " * fmtw(w[1]))
end
