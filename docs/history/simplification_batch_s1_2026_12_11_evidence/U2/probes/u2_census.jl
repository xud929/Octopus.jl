# U2: every instance of the census's set (the rounding triage's instances + unit U0's added rows and case L at 32 cells,
# U0/probes/u0_run.jl `main`) routes and verifies through src/ alone, no probe seam installed: per instance and precision,
# the reference built by `Octopus._cross_backend_exact_reference` and tracked inside `Octopus._with_exact_reference(T)` at
# the class's turns on U2_N particles, then the triage's three checks (`verify_reference!`: every float leaf a BigFloat,
# the 2^-180 nudge, the 512-bit rerun on 16 particles), plus `Octopus._no_exact_route` (no declaration expected).
# Usage: U2_N=16 U2_SHARD=i/n jl-U2 --project=<tree> --threads=4 u2_census.jl <tree>
const TREE = ARGS[1]
ENV["OCTOPUS_TRIAGE_ONLY"] = "__u2_no_instance__"
using Octopus, Printf
const O = Octopus
redirect_stdout(devnull) do
    include(joinpath(TREE, "validation", "rounding_triage.jl"))
end
setprecision(BigFloat, 256)
Pp(spec) = T -> O._cross_backend_in_precision(spec, T)
include(joinpath(@__DIR__, "u0_added_rows.jl"))       # U0's added_list() and caseL32(), verbatim (u0_run.jl:54-114)
const NU = parse(Int, get(ENV, "U2_N", "16"))
const SH = parse.(Int, split(get(ENV, "U2_SHARD", "0/1"), "/"))
list = Any[(i, nothing) for i in all_instances()]
append!(list, [(i, t) for (i, _, t) in added_list()])
append!(list, [(i, t) for (i, _, t, _) in caseL32()])
list = [x for (j, x) in enumerate(list) if (j - 1) % SH[2] == SH[1]]
println("U2 census routes: tree ", TREE, ", ", length(list), " instances (shard ", SH, "), N = ", NU, ", threads ",
        Threads.nthreads(), ", precision ", precision(BigFloat))
ok = 0; bad = 0
for (inst, tover) in list, T in PRECISIONS
    t0 = time()
    rec = Dict{Symbol,Any}(:notes => String[])
    status = try
        el = inst.build(T)
        declared = O._no_exact_route(el)
        ct = something(tover, O._tracked_rounding_class(el).turns)
        rec[:ct] = ct
        base = O._contract_default_initial_rep(NU, T)
        exact(T) do
            big_el = inst.bigbuild(el, T)
            t1 = time()
            tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
            rec[:t_ref] = time() - t1
            verify_reference!(rec, big_el, base, ct, () -> inst.bigbuild(el, T))
        end
        declared === nothing ? (rec[:ref_ok] ? "VERIFIED" : "REFERENCE FAILED") : "STALE DECLARATION " * declared
    catch err
        "NO ROUTE: " * short(err)
    end
    status == "VERIFIED" ? (global ok += 1) : (global bad += 1)
    @printf("ROUTE | %-70s | %-7s | t=%s | %s | %s | ref %.2f s | total %.1f s\n", first(inst.label, 70), T, get(rec, :ct, "-"),
            status, get(rec, :ref_check, "-"), get(rec, :t_ref, NaN), time() - t0)
    flush(stdout)
end
println("U2 CENSUS ROUTES DONE: ", ok, " verified, ", bad, " not")
