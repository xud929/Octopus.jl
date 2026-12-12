# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_u1b.jl (reviewer RV, 2026-12-12): unit U1b on main
# (f431b28, 67a8532; f57d577). (1) The label filter: rows that draw from the counter RNG (their rule or element given a
# stream id at build), built alone through `labels=` and in the whole set, their compiled lines' keys (`_line_key`, which
# holds a rule's `rng_id`) compared, both precisions; the whole set built twice in one process compared too. (2) The
# element contract's G (`_contract_rounding_verdict!` through `_rounding_g`), CPU against CUDA, 2000 particles: a
# quadrupole; the quarter-turn bend alone at 3 and at 4 turns; a line holding it; a line holding a near-round beam (an
# exact-only declaration, G judged); a Float32 beam; the metrics' keys. (3) `_rounding_g` on synthetic arms: a drift's
# CUDA arm moved 400 ulps in px; the quarter-turn bend's moved 1000 ulps in x (within its declared 32768).
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
key(r) = sprint(show, O._line_key(Tuple(O._rounding_compiled_ops(r.element))); context=:limit => false)
ids(r) = [m.match for m in eachmatch(r"rng_id = 0x[0-9a-f]+|rng_id=0x[0-9a-f]+|\b\d{7,}\b", key(r))]
drawing = ["rf modulated", "crab modulated", "radiation exciting", "radiation exciting in maps", "radiation damping in maps",
           "class point: lumped_radiation", "example: thin_crab_cavity", "linear6d particle tunes"]
for T in (Float64, Float32)
    whole1 = with_logger(() -> O._rounding_instances(T), NullLogger())
    whole2 = with_logger(() -> O._rounding_instances(T), NullLogger())
    present = [l for l in drawing if any(r -> r.label == l, whole1)]
    sub = with_logger(() -> O._rounding_instances(T; labels=present), NullLogger())
    nwhole = count(i -> key(whole1[i]) == key(whole2[i]), eachindex(whole1))
    println("(1) $(T): whole set built twice, $(nwhole) of $(length(whole1)) rows with equal keys")
    for i in eachindex(whole1)
        key(whole1[i]) == key(whole2[i]) || println("      differs between two whole builds: ", whole1[i].label)
    end
    for r in sub
        w = only(x for x in whole1 if x.label == r.label)
        same = key(r) == key(w)
        println("(1) $(T) $(rpad(r.label, 34)) alone vs whole: keys ", same ? "equal" : "DIFFER",
                same ? "" : "; numbers in the alone key not in the whole one: " * join(setdiff(ids(r), ids(w)), ", "))
    end
end
cuda_ok = O._contract_backends_available(CUDABackend)[1]
println("# CUDA ", cuda_ok ? "active" : "inactive")
if cuda_ok
    quarter = SBendSpec(L=1.0, h=2.5, b0=2.5)
    near = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                                  sigma=(100.0e-6 * sqrt((1 + 0.02) / (1 - 0.02)), 100.0e-6)))
    d = DriftSpec(L=0.3)
    cases = [("quadrupole L 0.3 k1 1.2", (QuadrupoleSpec(L=0.3, k1=1.2),), 3, nothing),
             ("quarter-turn bend alone, 3 turns", (quarter,), 3, nothing),
             ("quarter-turn bend alone, 4 turns", (quarter,), 4, nothing),
             ("drift | quarter-turn bend | drift, 3 turns", (d, quarter, d), 3, nothing),
             ("drift | near-round beam eta 0.02 | drift, 3 turns", (d, near, d), 3, nothing),
             ("quadrupole, a Float32 beam", (QuadrupoleSpec{Float32}(L=0.3, k1=1.2),), 3, O._contract_default_initial_rep(2000, Float32))]
    for (label, line, turns, rep) in cases
        res = with_logger(NullLogger()) do
            validate(ElementTrackingBackendConsistencyContract(; line=line, n_particles=2000, turns=turns,
                     backend_a=CPUThreadsBackend, backend_b=CUDABackend, initial_rep=rep))
        end
        m = res.metrics
        @printf("(2) %-52s status %s; judged %s; note: %s\n", label, string(res.status), string(m[:rounding_judged]),
                first(m[:rounding_note], 240))
        println("      keys: ", join(sort!([string(k) for k in keys(m) if startswith(string(k), "rounding_")]), ", "),
                "; summary: ", first(m[:rounding_summary], 200))
    end
    # (3) synthetic arms
    for (label, el, coord, k) in (("drift L 0.35, CUDA px + 400 ulps", DriftSpec(L=0.35), 2, 400),
                                  ("quarter-turn bend, CUDA x + 1000 ulps", quarter, 1, 1000))
        base = O._contract_default_initial_rep(400, Float64)
        cpu = O._rounding_host(base); cud = O._rounding_host(base)
        task = TrackingTask((el,); policy=CPUThreadsExecutionPolicy())
        set_global_rng!(seed=O._cross_backend_point_rng().seed, method=O._cross_backend_point_rng().method)
        execute!(task, cpu; turns=1)
        set_global_rng!(seed=O._cross_backend_point_rng().seed, method=O._cross_backend_point_rng().method)
        execute!(TrackingTask((el,); policy=CPUThreadsExecutionPolicy()), cud; turns=1)
        arrays = [copy(a) for a in coordinate_arrays(cud)]
        S = max(maximum(abs, coordinate_arrays(base)[coord]), maximum(abs, arrays[coord]))
        arrays[coord][1] += k * eps(S)
        member(rep) = (set_global_rng!(seed=O._cross_backend_point_rng().seed, method=O._cross_backend_point_rng().method);
                       execute!(TrackingTask((el,); policy=CPUThreadsExecutionPolicy()), rep; turns=1); rep)
        ops = O._element_boundary_plan(O._physics_line(O._runtime_entries(task)))
        g = O._rounding_g(ops, base, cpu, O.Phase6DRep(arrays...), member; turns=1, label=label)
        @printf("(3) %-40s judged %s, %d violations; %s\n", label, g.judged, length(g.violations),
                isempty(g.violations) ? first(g.note, 200) : first(g.violations[1], 240))
    end
end
