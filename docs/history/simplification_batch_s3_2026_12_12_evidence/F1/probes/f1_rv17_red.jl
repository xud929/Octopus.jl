# numactl --cpunodebind=0 --membind=0 jl-F1 --project=<tree> --threads=4 f1_rv17_red.jl (unit F1, 2026-12-12; lead RV-17):
# the contract's G (`_rounding_g`) on two losses, on the base tree df4f7f0 (exported) and on F1's tree: (a) a quadrupole
# whose CUDA arm loses every particle the CPU keeps; (b) a line holding a quarter-turn bend (a member whose declaration
# bounds CPU against CUDA) whose CUDA arm loses one particle. Float64, 400 particles, one turn, the CUDA arm the CPU arm
# edited (no device). On df4f7f0 both read NOT JUDGED (the loss check sat after the NOT JUDGED returns); on F1's tree
# both are judged red, the ulps' NOT JUDGED named. (c) whether `_rounding_g` takes the reader's scale and member series.
using Octopus, Logging
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
T = Float64
cpu = O._contract_policy(CPUThreadsBackend)
b = O._contract_default_initial_rep(400, T)
quad = (QuadrupoleSpec(L=0.3, k1=1.2),)
c = O._rounding_series(quad, cpu, b, 1)[1]
dead = O.Phase6DRep((fill(NaN, length(a)) for a in coordinate_arrays(c))...)
g = O._rounding_g(O._rounding_compiled_ops(quad), b, c, dead, nothing; turns=1, label="(a) a quadrupole, the CUDA arm loses every particle")
println("(a) judged $(g.judged), violations $(length(g.violations)): ", g.note)
foreach(v -> println("      RED ", v), g.violations)
qline = (DriftSpec(L=0.5), SBendSpec(L=1.0, h=2.5, b0=2.5))
cq = O._rounding_series(qline, cpu, b, 1)[1]
one_lost = O._rounding_host(cq); one_lost.x[3] = NaN
g = O._rounding_g(O._rounding_compiled_ops(qline), b, cq, one_lost, nothing; turns=1, label="(b) a line holding a quarter-turn bend, the CUDA arm loses one particle")
println("(b) judged $(g.judged), violations $(length(g.violations)): ", g.note)
foreach(v -> println("      RED ", v), g.violations)
println("(c) `_rounding_g` takes `scale` and `member_run`: ",
        all(k -> k in Base.kwarg_decl(only(methods(O._rounding_g))), (:scale, :member_run)))
