# numactl --cpunodebind=1 --membind=1 jl-F4 --project=. --threads=4 f4_set_audit.jl (unit F4, 2026-12-12)
# The instance set's turns and stream ids, both precisions: (1) every row's turns, the rows below 3 listed with the
# stated turns; (2) two whole builds in one process compared by their compiled lines' keys (`_line_key`, which holds a
# rule's or element's stream id), every row; (3) every row built alone through `labels=` against the whole set
# (keys, turns, arms, runtime label, aperture). Leads RV-14 and RV-15.
using Octopus, Logging
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)), threads $(Threads.nthreads())")
key(r) = sprint(show, O._line_key(Tuple(O._rounding_compiled_ops(r.element))); context=:limit => false)
const ALONE = get(ENV, "F4_ALONE", "all")   # "all": every row alone; "drawing": the six drawing rows and their neighbours
for T in (Float64, Float32)
    t0 = time()
    whole1 = with_logger(() -> O._rounding_instances(T), NullLogger())
    t1 = time()
    whole2 = with_logger(() -> O._rounding_instances(T), NullLogger())
    println("(0) $(T): $(length(whole1)) rows; whole build $(round(t1 - t0; digits=1)) s, again $(round(time() - t1; digits=1)) s")
    below = [(r.label, r.turns) for r in whole1 if r.turns != 3]
    println("(1) $(T): $(length(below)) rows below 3 turns")
    for (l, t) in below
        println("      ", t, "  ", l)
    end
    k1 = map(key, whole1); k2 = map(key, whole2)
    neq = [whole1[i].label for i in eachindex(whole1) if k1[i] != k2[i]]
    println("(2) $(T): two whole builds, $(length(whole1) - length(neq)) of $(length(whole1)) rows with equal keys")
    foreach(l -> println("      differs: ", l), neq)
    labels = ALONE == "all" ? [r.label for r in whole1] :
             ["rf modulated", "crab modulated", "radiation exciting", "radiation exciting in maps",
              "radiation damping in maps", "radiation neither", "class point: lumped_radiation", "example: thin_crab_cavity"]
    nsame = 0; diffs = String[]
    t2 = time()
    for (i, r) in enumerate(whole1)
        r.label in labels || continue
        a = only(with_logger(() -> O._rounding_instances(T; labels=[r.label]), NullLogger()))
        same = key(a) == k1[i] && (a.turns, a.arms, a.runtime_label, a.aperture) == (r.turns, r.arms, r.runtime_label, r.aperture)
        same ? (nsame += 1) : push!(diffs, r.label)
    end
    println("(3) $(T): $(nsame) of $(count(r -> r.label in labels, whole1)) rows built alone equal to the whole set's ",
            "($(round(time() - t2; digits=1)) s)")
    foreach(l -> println("      differs alone: ", l), diffs)
end
