# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_lines.jl (reviewer RV, 2026-12-12): the reader's
# rule for a line holding a declared member (the note's section 1, item 5; question 15), which no instance of the set
# reaches on this tree (the two `cuda.jl` strong-beam lines lost their member with unit U3) and no testset exercises.
# Each line is read in both precisions, 400 particles, 3 turns (CUDA when functional), and its members, its NAMED and
# RED sentences printed: (a) drift | the quarter-turn bend (F-162) | drift (a member bounding CPU against CUDA in both
# precisions: G NOT JUDGED, X NOT JUDGED); (b) drift | the 10 mrad pitched sextupole | drift (an exact bound only: X NOT
# JUDGED, G judged); (c) drift | a near-round strong beam (eta 0.02) | drift (Float64 only); (d) a one-entry `:line`
# spec holding the quarter-turn bend (P = 1: declared instance or line?); (e) a misaligned two-entry line (a girder)
# holding the pitched sextupole; (f) the quarter-turn bend alone (the declared instance, for comparison).
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
println("# CUDA ", cuda === nothing ? "inactive" : "active")
quarter = SBendSpec(L=1.0, h=2.5, b0=2.5)
pitched = SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=0.0099)
near = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                              sigma=(100.0e-6 * sqrt((1 + 0.02) / (1 - 0.02)), 100.0e-6)))
d = DriftSpec(L=0.3)
lines = [
    ("(a) drift | quarter-turn bend | drift", (d, quarter, d)),
    ("(b) drift | 10 mrad pitched sextupole | drift", (d, pitched, d)),
    ("(c) drift | near-round strong beam eta 0.02 | drift", (d, near, d)),
    ("(d) a one-entry :line spec holding the quarter-turn bend", BeamLine("ONE", quarter)),
    ("(e) a misaligned two-entry line holding the pitched sextupole", BeamLine("GIRDER", d, pitched; x_offset=1.0e-5)),
    ("(f) the quarter-turn bend alone", quarter),
]
for (label, el) in lines, T in (Float64, Float32)
    e = try
        el isa Tuple ? map(s -> O._cross_backend_in_precision(s, T), el) : O._cross_backend_in_precision(el, T)
    catch err
        println(label, " [$(T)]: the build threw ", first(sprint(showerror, err), 200)); continue
    end
    t0 = time()
    r = try
        with_logger(NullLogger()) do
            O._rounding_read(label, e, T; turns=3, cuda=cuda)
        end
    catch err
        println(label, " [$(T)]: THREW ", first(sprint(showerror, err), 300)); continue
    end
    ops = O._rounding_compiled_ops(e)
    @printf("%s [%s]: P1 %d, %d ops, declared %s, members %d, %d violations, %d named, %.1f s\n", label, T,
            O._rounding_spec_count(e), length(ops), r.declared === nothing ? "none" : "\"" * r.declared.regime * "\"",
            length(r.members), length(r.violations), length(r.named), time() - t0)
    foreach(v -> println("      NAMED ", first(v, 330)), r.named)
    foreach(v -> println("      RED ", first(v, 330)), r.violations)
end
