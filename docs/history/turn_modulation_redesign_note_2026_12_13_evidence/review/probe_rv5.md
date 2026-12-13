# The review's probe (RV5, 2026-12-13)

The reviewer's read-only probe, run with the session's `jl-CO` wrapper on `0c76ccd6`, one thread; kept as markdown so the
record stays markdown-only. Its results are quoted in the report (`RV5_report.md`, leads RV5-1, RV5-3, RV5-10). Its
item (3) reads `update_line` at top level with a non-const global `ctx`; the coordinator re-measured it inside a
function (`../probe_costs.md`, probe L): the same allocation past 128 entries, none at or below.

```julia
# RV5 probe: (1) RF voltage-route strength modulation, today's `strength * (1 + d)` against the proposed
# `voltage = V * (1 + d)` compiled; (2) a crab cavity's today's realise against `Sx * (1 + d)` in Float64;
# (3) update_line on a >128-entry line with NO wrapper; (4) a Beam built on a knob-given reference keeps a number.
using Octopus, Printf

# (1) RF cavity, voltage route
V, e0, q = 20.0e6, 275.0e9, 1.0
b, g = reference_beta_gamma(e0, PMASS_EV)
S = rf_strength(; voltage=V, e0=e0, charge=q, beta0=b)
nd = 0; N = 100_000
for t in 0:N-1
    d = 1.0e-4 * octopus_normal(UInt64(42), RNG_PHILOX, t, UInt64(21), 0, 1024 + 2, Float64)
    today = S * (one(Float64) + d)
    proposed = rf_strength(; voltage=V * (1 + d), e0=e0, charge=q, beta0=b)
    global nd += today != proposed
end
@printf("(1) RF voltage route: today strength*(1+d) != compile at voltage V*(1+d) on %d of %d turns\n", nd, N)
# the same through the real compile at one turn
d = 1.0e-4 * octopus_normal(UInt64(42), RNG_PHILOX, 7, UInt64(21), 0, 1026, Float64)
c0 = compile_runtime(ThinRFCavitySpec(591.0e6; voltage=V, e0=e0, mc2=PMASS_EV, charge=q))
c1 = compile_runtime(ThinRFCavitySpec(591.0e6; voltage=V * (1 + d), e0=e0, mc2=PMASS_EV, charge=q))
@printf("    compile_runtime: nominal.strength*(1+d) = %.17g, compile at V(1+d) = %.17g, equal = %s\n",
        c0.strength * (1 + d), c1.strength, c0.strength * (1 + d) == c1.strength)

# (2) crab cavity, Float64: today's update against Sx*(1+d) and phi + dphi
crab = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), strengthY=(1.0e-3,), phase=(0.1,),
                             phase_noise=(WhiteNoise(1.0e-3; rng_id=11),), strength_noise=(WhiteNoise(1.0e-4; rng_id=21),))
w = compile_runtime(crab)
bad = 0
for t in 0:9_999
    ctx = TrackingContext(turn=t, seed=42)
    u = Octopus.update(w, ctx)
    dphi = 1.0e-3 * octopus_normal(UInt64(42), RNG_PHILOX, t, UInt64(11), 0, 1025, Float64)
    dd = 1.0e-4 * octopus_normal(UInt64(42), RNG_PHILOX, t, UInt64(21), 0, 1026, Float64)
    ok = u.inner.strengthX[1] == 2.0e-3 * (1 + dd) && u.inner.strengthY[1] == 1.0e-3 * (1 + dd) &&
         u.inner.phase[1] == 0.1 + dphi
    global bad += !ok
end
println("(2) crab Float64: turns where today's realised fields differ from the proposed spellings: ", bad, " of 10000")

# (3) update_line on a 130-entry line with no wrapper at all
ctx = TrackingContext(turn=7, seed=42)
for n in (120, 130)
    line = ntuple(i -> compile_runtime(DriftSpec(L=0.1 * (1 + (i % 3)))), n)
    Octopus.update_line(line, ctx); Octopus.update_line(line, ctx)
    a = @allocated Octopus.update_line(line, ctx)
    println("(3) update_line, $(n) drifts, no wrapper: $(a) B per call")
end

# (4) a Beam on a knob-given reference
@knob rv5.E0 = 2.5e9
ref = ReferenceParticle(:proton; E0=@knob_expr(rv5.E0))
beam = Beam(4, CPUThreadsExecutionPolicy(); reference=ref)
println("(4) beam.reference isa ReferenceParticle{Float64}: ", beam.reference isa ReferenceParticle{Float64},
        "; E0 = ", beam.reference.E0)
```
