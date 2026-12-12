# (F5, 2026-12-12: unit U7's cost2.jl with two cases added at the end of `cases`, magnets whose verdict the 0.1 m
# loss rule moves; run on the base copy df4f7f0 and on the F5 tree by run_cost5.sh)
# U7 cost probe (2026-12-11): the compile cost of the large-step warning at integrator ORDER 2, the base tree (7931719,
# the warning order 4 only: an order-2 compile runs no probe) against the tree with the scope widened, one process per
# tree, pinned to one core (numactl --physcpubind=56 --membind=1), one thread; run interleaved (run_cost2.sh). Unit U6's
# cost.jl with every magnet at order 2 (U6 measured order 4). Every time is the median of REPS repetitions after a
# warm-up (the JIT excluded; the first-call latency reported apart).
#   fresh  : a magnet of values never compiled in the process (the angle moved by 1e-9 per repetition): the design
#            memo and the verdict memo miss
#   repeat : the same magnet again (both memos hit)
#   ESR    : the translated ESR line at the translator's defaults (nst 8, integrator order 2: 747 drift-kick bodies, 21
#            distinct), compile_runtime(line), with both memos emptied first (cold) and without (warm)
#   scan   : a recompiling route, a knob scan: the DBA ring (h 0.2) with its bends drift-kick at nst 2, order 2, its
#            bend's k1 moved to a new value per step (every step a fresh bend), compile_runtime(line) per step
# usage: TREE=<label> jl --project=<tree> cost2.jl
using Octopus, Logging, Printf, Statistics
const O = Octopus
const REPS = parse(Int, get(ENV, "REPS", "40"))
quiet(f) = with_logger(f, NullLogger())
memoreset() = (O._design_memo_reset!(); isdefined(O, :_DK_SURVIVAL_MEMO) && O._design_memo_reset!(O._DK_SURVIVAL_MEMO);
               isdefined(O, :_DK_SURVIVAL_DESIGNS) && O._design_memo_reset!(O._DK_SURVIVAL_DESIGNS))
med(f, n) = (ts = Float64[]; for i in 1:n; push!(ts, @elapsed f(i)); end; median(ts))
dk(angle; k1=0.0, nst) = SBendSpec(L=1.0, angle=angle, k1=k1, nst=nst, integrator_order=2, bend_model=:drift_kick, bend_fringe=false)
fx1b(angle; k1, nst) = MultipoleSpec(L=1.0, h=angle, kn=(1.001 * angle, k1), nst=nst, integrator_order=2)
tree = get(ENV, "TREE", "?")
t_first = @elapsed quiet(() -> compile_runtime(dk(0.8; nst=1)))
println(@sprintf("%-6s first compile in the process (JIT included), angle 0.8 nst 1 order 2: %.3f s", tree, t_first))
# (the first case was labelled "warned" in the run of out/cost2.out; at order 2 that magnet is silent, its probe living)
cases = (("silent: angle 0.8, nst 1, order 2 (the probe lives)", a -> dk(a; nst=1), 0.8),
         ("warned: FX1b angle 1.0, nst 4, k1 -2, K0 1.001 h", a -> fx1b(a; k1=-2.0, nst=4), 1.0),
         ("silent: angle 0.1, nst 4 (the probe lives 30 passes)", a -> dk(a; nst=4), 0.1),
         ("silent: angle 0.6, k1 1.0, nst 4 (both lose it)", a -> dk(a; k1=1.0, nst=4), 0.6),
         ("out of scope: a straight quadrupole, nst 4", a -> QuadrupoleSpec(L=1.0, k1=a, nst=4, integrator_order=2), 0.5),
         # added by F5: magnets whose verdict the 0.1 m loss rule moves
         ("o2 rectangular L 2, 1.5 rad, nst 2 (0.1 m: warned, remedy 62)",
          a -> SBendSpec(L=2.0, angle=a, e1=0.5 * a, e2=0.5 * a, nst=2, integrator_order=2, bend_model=:drift_kick), 1.5),
         ("o4 angle 0.8, k1 -0.3, nst 1 (0.1 m: warned, remedy 2)",
          a -> SBendSpec(L=1.0, angle=a, k1=-0.3, nst=1, integrator_order=4, bend_model=:drift_kick, bend_fringe=false), 0.8))
for (label, mk, a0) in cases
    quiet(() -> compile_runtime(mk(a0 + 0.5e-9)))                      # warm-up (JIT)
    fresh = med(i -> quiet(() -> compile_runtime(mk(a0 + i * 1.0e-9))), REPS)
    s = mk(a0); quiet(() -> compile_runtime(s))
    rep = med(_ -> quiet(() -> compile_runtime(s)), REPS)
    println(@sprintf("%-6s %-55s fresh %8.1f us   repeat %8.1f us", tree, label, 1e6 * fresh, 1e6 * rep))
end
work = mktempdir()
tr = quiet(() -> translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output=joinpath(work, "esr.jl"),
                                sequence="ring"))
line = tr.lattice.line
quiet(() -> compile_runtime(line))
cold = med(_ -> (memoreset(); quiet(() -> compile_runtime(line))), max(5, REPS ÷ 8))
warm = med(_ -> quiet(() -> compile_runtime(line)), max(5, REPS ÷ 8))
println(@sprintf("%-6s %-55s cold %8.2f ms   warm %8.2f ms", tree, "ESR line at the defaults (nst 8, order 2)", 1e3 * cold, 1e3 * warm))
ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=3.0e9)
dba(k1) = BeamLine("DBA", QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=2), DriftSpec(L=0.6),
                   SBendSpec(L=1.0, h=0.2, b0=0.2, k1=k1, nst=2, integrator_order=2, bend_model=:drift_kick), DriftSpec(L=0.6),
                   QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=2), DriftSpec(L=0.6),
                   SBendSpec(L=1.0, h=0.2, b0=0.2, k1=k1, nst=2, integrator_order=2, bend_model=:drift_kick), DriftSpec(L=0.6),
                   QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=2), ThinRFCavitySpec(400.0e6; strength=0.02, reference=ref))
quiet(() -> compile_runtime(dba(0.01)))
scan = med(i -> quiet(() -> compile_runtime(dba(0.01 + i * 1.0e-6))), REPS)
same = med(_ -> quiet(() -> compile_runtime(dba(0.01))), REPS)
println(@sprintf("%-6s %-55s per step %8.1f us   unchanged %8.1f us", tree, "knob scan: the DBA ring's bend k1 moved per step", 1e6 * scan, 1e6 * same))
