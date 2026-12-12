# numactl --cpunodebind=0 --membind=0 jl-F1 --project=<tree> --threads=4 f1_rv5_red.jl (unit F1, 2026-12-12; lead RV-5): the
# red-witness testset's (9) as a probe, on the base tree df4f7f0 (exported) and on F1's tree, and the recorder's cost.
# (1) RV-5's line (a thin quadrupole k1l 99, a 1 m drift, a 1 mm aperture; Float64, 400 particles, one turn): the
# reader's scale per coordinate against the survivors' own peak (input and turn end: the lens sets px and py, the drift
# and the aperture keep them; x's and y's peaks lie inside the line, so only px and py are compared), and the reader on a
# synthetic CUDA arm moving every survivor's px by 200 ulps of the survivors' px scale. (2) The cost of the 256-bit
# reference's own run with the recorder (`_rounding_reference_series`, 400 particles, the instance's turns), best of
# three after a warm-up, on case L at 32 cells (321 elements, 3 turns), the faces twin of 64 steps and RV-5's line.
using Octopus, Logging, Printf
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
T = Float64
line = (ThinQuadrupoleSpec(k1l=99.0), DriftSpec(L=1.0), ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=1.0))
plain = with_logger(() -> O._rounding_read("RV-5's line", line, T; turns=1, arms=:cpu), NullLogger())
in400 = O._contract_default_initial_rep(400, T)
out = O._rounding_series(line, O._contract_policy(CPUThreadsBackend), in400, 1)[1]
kept = [i for i in 1:400 if all(k -> isfinite(coordinate_arrays(out)[k][i]), 1:6)]
for (k, c) in ((2, :px), (4, :py))
    surv = maximum(max(abs(coordinate_arrays(in400)[k][i]), abs(coordinate_arrays(out)[k][i])) for i in kept)
    S = only(row.scale for row in plain.rows if row.t == 1 && row.c === c)
    @printf("(1) %d of 400 kept; %s: the reader's scale %.6g, the survivors' peak %.6g, ratio %.4g\n", length(kept), c, S, surv, S / surv)
end
Spx = only(row.scale for row in plain.rows if row.t == 1 && row.c === :px)
surv_px = maximum(max(abs(in400.px[i]), abs(out.px[i])) for i in kept)
shift = 200 * eps(surv_px)
lifted(series) = Dict(t => (a = [copy(v) for v in coordinate_arrays(rep)]; a[2] .= ifelse.(isfinite.(a[2]), a[2] .+ shift, a[2]);
                            O.Phase6DRep(a...)) for (t, rep) in series)
r = with_logger(() -> O._rounding_read("RV-5's line, CUDA px + 200 ulps of the survivors' px scale", line, T; turns=1, cuda_series=lifted), NullLogger())
d = only(row for row in r.rows if row.t == 1 && row.c === :px)
@printf("    a CUDA arm moving the survivors' px by 200 ulps of their scale: CUDA px %.4g ulps from exact, CPU against CUDA %.4g; %d violations\n",
        d.d_cuda, d.cc, length(r.violations))
foreach(v -> println("      RED ", v), r.violations)
# (2) the reference's run with the recorder
cl = O._rounding_case_l(T, 32)
faces = O._cross_backend_in_precision(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=:exact,
                                                bend_fringe=false, e1=0.05, e2=0.05), T)
for (label, el, turns) in (("case L, 32 cells (321 elements)", cl, 3), ("faces twin exact, 64 steps", faces, 3), ("RV-5's line", line, 1))
    best = O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            big = O._cross_backend_exact_reference(el, T)
            O._rounding_reference_series(big, in400, turns)
            minimum(1:3) do _
                t0 = time(); O._rounding_reference_series(big, in400, turns); time() - t0
            end
        end
    end
    @printf("(2) %-34s %d turns, 400 particles: the reference's run with the recorder, best of 3: %.3f s\n", label, turns, best)
end
