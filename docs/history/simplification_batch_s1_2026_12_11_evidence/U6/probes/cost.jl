# U6 cost probe: the compile cost of the large-step warning, base tree (65d772b, the q trigger) against the tree with
# C3o, one process per tree, pinned to one core (numactl --physcpubind=56 --membind=1), one thread; run interleaved.
# Every time is the median of REPS repetitions after a warm-up (the JIT excluded; the first-call latency reported apart).
#   fresh  : a magnet of values never compiled in the process (the angle moved by 1e-9 per repetition): the design
#            memo and the verdict memo miss
#   repeat : the same magnet again (both memos hit)
#   ESR    : the translated ESR line (747 drift-kick bodies at nst 8, 21 distinct), compile_runtime(line), with both
#            memos emptied first (cold) and without (warm)
#   scan   : a recompiling route, a knob scan: the DBA ring (h 0.2) with its bends drift-kick at nst 2, its bend's k1
#            moved to a new value per step (every step a fresh bend), compile_runtime(line) per step
# usage: TREE=<label> jl --project=<tree> cost.jl
using Octopus, Logging, Printf, Statistics
const O = Octopus
const REPS = parse(Int, get(ENV, "REPS", "40"))
quiet(f) = with_logger(f, NullLogger())
memoreset() = (O._design_memo_reset!(); isdefined(O, :_DK_SURVIVAL_MEMO) && O._design_memo_reset!(O._DK_SURVIVAL_MEMO))
med(f, n) = (ts = Float64[]; for i in 1:n; push!(ts, @elapsed f(i)); end; median(ts))
dk(angle; k1=0.0, nst) = SBendSpec(L=1.0, angle=angle, k1=k1, nst=nst, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)
tree = get(ENV, "TREE", "?")
t_first = @elapsed quiet(() -> compile_runtime(dk(0.8; nst=1)))
println(@sprintf("%-6s first compile in the process (JIT included), the warned magnet angle 0.8 nst 1: %.3f s", tree, t_first))
cases = (("warned: angle 0.8, nst 1 (lost at pass 1)", a -> dk(a; nst=1), 0.8),
         ("warned: angle 1.2, nst 2 (lost at pass 4)", a -> dk(a; nst=2), 1.2),
         ("silent: angle 0.1, nst 4 (the probe lives 30 passes)", a -> dk(a; nst=4), 0.1),
         ("silent: angle 0.6, k1 1.0, nst 4 (both lose it)", a -> dk(a; k1=1.0, nst=4), 0.6),
         ("out of scope: a straight quadrupole, nst 4", a -> QuadrupoleSpec(L=1.0, k1=a, nst=4, integrator_order=4), 0.5))
for (label, mk, a0) in cases
    quiet(() -> compile_runtime(mk(a0 + 0.5e-9)))                      # warm-up (JIT)
    fresh = med(i -> quiet(() -> compile_runtime(mk(a0 + i * 1.0e-9))), REPS)
    s = mk(a0); quiet(() -> compile_runtime(s))
    rep = med(_ -> quiet(() -> compile_runtime(s)), REPS)
    println(@sprintf("%-6s %-55s fresh %8.1f us   repeat %8.1f us", tree, label, 1e6 * fresh, 1e6 * rep))
end
work = mktempdir()
tr = quiet(() -> translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output=joinpath(work, "esr.jl"),
                                nst=8, integrator_order=4, sequence="ring"))
line = tr.lattice.line
quiet(() -> compile_runtime(line))
cold = med(_ -> (memoreset(); quiet(() -> compile_runtime(line))), max(5, REPS ÷ 8))
warm = med(_ -> quiet(() -> compile_runtime(line)), max(5, REPS ÷ 8))
println(@sprintf("%-6s %-55s cold %8.2f ms   warm %8.2f ms", tree, "ESR line, 5446 elements, 747 drift-kick bodies", 1e3 * cold, 1e3 * warm))
ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=3.0e9)
dba(k1) = BeamLine("DBA", QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4), DriftSpec(L=0.6),
                   SBendSpec(L=1.0, h=0.2, b0=0.2, k1=k1, nst=2, integrator_order=4, bend_model=:drift_kick), DriftSpec(L=0.6),
                   QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4), DriftSpec(L=0.6),
                   SBendSpec(L=1.0, h=0.2, b0=0.2, k1=k1, nst=2, integrator_order=4, bend_model=:drift_kick), DriftSpec(L=0.6),
                   QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4), ThinRFCavitySpec(400.0e6; strength=0.02, reference=ref))
quiet(() -> compile_runtime(dba(0.01)))
scan = med(i -> quiet(() -> compile_runtime(dba(0.01 + i * 1.0e-6))), REPS)
same = med(_ -> quiet(() -> compile_runtime(dba(0.01))), REPS)
println(@sprintf("%-6s %-55s per step %8.1f us   unchanged %8.1f us", tree, "knob scan: the DBA ring's bend k1 moved per step", 1e6 * scan, 1e6 * same))
