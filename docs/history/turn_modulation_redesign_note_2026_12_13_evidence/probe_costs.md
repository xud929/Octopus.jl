# The cost probes of the turn-value design note (2026-12-13): M1, M2, M4 and L

The source of `result/turn_values_2026_12_13/probes/probe_costs.jl`, kept here as markdown so the record stays
markdown-only (a `.jl` file under `docs/` changes the commit's gate class). To rerun: save the block below as
`probe_costs.jl` and run it from the repository root, one thread, CUDA not loaded:

```sh
JULIA_DEPOT_PATH=<a depot of its own>:~/.julia:<the shared depots> julia --project=. --threads=1 probe_costs.jl
```

The session ran it pinned to NUMA node 1 (`numactl --cpunodebind=1 --membind=1`) on `3d68b15f`, through the
wrapper `result/turn_values_2026_12_13/bin/jl-CO` (depot `/tmp/octopus_depots/sb1-CO` first in the path).

## Source

```julia
# Probe for the turn-value design note (2026-12-13): the per-turn costs the note's decisions rest on.
# Run: result/turn_values_2026_12_13/bin/jl-CO --project=. --threads=1 result/turn_values_2026_12_13/probes/probe_costs.jl
# Single thread, host only (CUDA not loaded). Each figure is the median of 7 batches of `n` calls, ns per call, and the
# bytes allocated per call over one batch after warm-up. A demonstration, not a benchmark: the shared host's noise is
# within a factor of about 1.3 on these sizes (docs/experiences.md, placement lessons).
using Octopus, Statistics, Printf

function timed(f, n)
    f(); f()
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns()
        for _ in 1:n
            f()
        end
        push!(ts, (time_ns() - t0) / n)
    end
    a = @allocated (for _ in 1:n; f(); end)
    return median(ts), a / n
end
report(label, (t, a)) = @printf("%-68s %10.1f ns %10.1f B\n", label, t, a)

function m1()
println("# M1: per-turn element realisation, host")
ref = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
rfspec = ThinRFCavitySpec(591.0e6; voltage=20.0e6, e0=275.0e9, mc2=PMASS_EV, charge=1.0)
rf = compile_runtime(rfspec)
dep = Octopus._rf_reference_dependence(rfspec, 1.0, PMASS_EV, 3833.8451, nothing)
report("RF cavity: _prepare_nominal (typed rebuild at a live reference)",
       timed(() -> Octopus._prepare_nominal(rf, dep, ref, 7), 200_000))
report("RF cavity: compile_runtime(spec) (the whole compile, knob-free)",
       timed(() -> compile_runtime(rfspec), 20_000))
crab = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                             phase_noise=(WhiteNoise(1.0e-3; rng_id=11),), strength_noise=(WhiteNoise(1.0e-4; rng_id=12),))
w = compile_runtime(crab)
ctx = TrackingContext(turn=7, seed=42)
report("crab cavity (2 white slots): update(w, ctx) (today's per-turn realise)",
       timed(() -> Octopus.update(w, ctx), 200_000))
report("crab cavity: compile_runtime(spec) (the whole compile)", timed(() -> compile_runtime(crab), 20_000))
E = Ref(275.0e9)
report("strong beam: _strong_beam_kick_scale at a live E0 (the 7a arithmetic)",
       timed(() -> Octopus._strong_beam_kick_scale(1.0, -1.0, 1.0e11, 1.5346982e-18, PMASS_EV, E[]), 1_000_000))
return w, ctx
end
const w, ctx = m1()

println("\n# M2: evaluating a dynamic expression per turn")
@knob tvprobe.phi0::Float64 = 0.1
@knob tvprobe.sig::Float64 = 1.0e-3
const e = @knob_expr(tvprobe.phi0 + tvprobe.sig * sin(tvprobe.phi0) * 2.0)
report("knob_value(5-node expression) (the knob evaluator: lock, Any[] per node)", timed(() -> knob_value(e), 100_000))
# A typed tape: the same expression lowered to a fixed op list over a Float64 register file (a prototype of the
# note's section 4.2 lowering; ops: 1 load-const, 2 load-leaf, 3 add, 4 mul, 5 sin).
struct Op; code::Int8; a::Int32; b::Int32; c::Float64; end
function run_tape(ops::Vector{Op}, regs::Vector{Float64}, leaves::Vector{Float64})
    @inbounds for (i, op) in enumerate(ops)
        regs[i] = op.code == 1 ? op.c :
                  op.code == 2 ? leaves[op.a] :
                  op.code == 3 ? regs[op.a] + regs[op.b] :
                  op.code == 4 ? regs[op.a] * regs[op.b] : sin(regs[op.a])
    end
    return @inbounds regs[length(ops)]
end
const ops = [Op(1, 0, 0, 0.1), Op(2, 1, 0, 0.0), Op(5, 1, 0, 0.0), Op(4, 2, 3, 0.0), Op(1, 0, 0, 2.0), Op(4, 4, 5, 0.0),
       Op(3, 1, 6, 0.0)]
const regs = zeros(length(ops)); const leaves = [1.0e-3]
report("typed tape, one turn (7 ops, Float64 registers)", timed(() -> run_tape(ops, regs, leaves), 1_000_000))
@assert run_tape(ops, regs, leaves) == knob_value(e)
# The same per turn with one white draw as the leaf (the counter RNG, particle slot 0, component 1024 + 1).
leafturn(t) = (leaves[1] = 1.0e-3 * octopus_normal(UInt64(42), RNG_PHILOX, t, UInt64(11), 0, 1025, Float64);
               run_tape(ops, regs, leaves))
report("typed tape + one Philox normal draw, one turn", timed(() -> leafturn(7), 1_000_000))
# K turns at once, column-wise (the buffer's chunk): draws then the tape over a K-vector register file.
function chunk!(out, K, t0)
    @inbounds for k in 1:K
        out[k] = leafturn(t0 + k - 1)
    end
    return out
end
const out = zeros(1024)
t, a = timed(() -> chunk!(out, 1024, 0), 200)
report("chunk of K = 1024 turns, per turn", (t / 1024, a / 1024))

println("\n# M4: the >128-entry update_line fallback (Vector{Any} per turn)")
for n in (120, 130)
    line = ntuple(i -> isodd(i) ? w : compile_runtime(DriftSpec(L=0.1)), n)
    report("update_line, $(n) entries ($(cld(n, 2)) wrapped crab cavities)", timed(() -> Octopus.update_line(line, ctx), 2_000))
end
println("\n# versions: Julia $(VERSION), Octopus at $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)), threads $(Threads.nthreads())")
```

## Output (the figures the note quotes)

```
# M1: per-turn element realisation, host
RF cavity: _prepare_nominal (typed rebuild at a live reference)             5.5 ns        0.0 B
RF cavity: compile_runtime(spec) (the whole compile, knob-free)         11227.6 ns     3088.0 B
crab cavity (2 white slots): update(w, ctx) (today's per-turn realise)      105.6 ns        0.0 B
crab cavity: compile_runtime(spec) (the whole compile)                  17677.9 ns     5056.0 B
strong beam: _strong_beam_kick_scale at a live E0 (the 7a arithmetic)        0.0 ns        0.0 B

# M2: evaluating a dynamic expression per turn
knob_value(5-node expression) (the knob evaluator: lock, Any[] per node)      305.6 ns      368.0 B
typed tape, one turn (7 ops, Float64 registers)                            16.7 ns        0.0 B
typed tape + one Philox normal draw, one turn                              49.4 ns        0.0 B
chunk of K = 1024 turns, per turn                                          59.0 ns        0.0 B

# M4: the >128-entry update_line fallback (Vector{Any} per turn)
update_line, 120 entries (60 wrapped crab cavities)                      6986.2 ns        0.0 B
update_line, 130 entries (65 wrapped crab cavities)                     21062.6 ns    63680.0 B

# versions: Julia 1.12.4, Octopus at 3d68b15f, threads 1
EXIT 0
```

## Output of the first version, which read non-const globals from its closures

Kept for the lesson it carries: the same calls, captured as untyped globals, read 64 B and 112 B per call where
the typed calls allocate nothing, and up to 8 times the time (the RF rebuild 46.3 ns against 5.5) (`docs/experiences.md`, the session's small lessons).

```
# M1: per-turn element realisation, host
RF cavity: _prepare_nominal (typed rebuild at a live reference)            46.3 ns       64.0 B
RF cavity: compile_runtime(spec) (the whole compile, knob-free)         11130.1 ns     3088.0 B
crab cavity (2 white slots): update(w, ctx) (today's per-turn realise)      140.9 ns      112.0 B
crab cavity: compile_runtime(spec) (the whole compile)                  17666.1 ns     5056.0 B
strong beam: _strong_beam_kick_scale at a live E0 (the 7a arithmetic)        0.0 ns        0.0 B

# M2: evaluating a dynamic expression per turn
knob_value(5-node expression) (the knob evaluator: lock, Any[] per node)      356.9 ns      368.0 B
typed tape, one turn (7 ops, Float64 registers)                            35.4 ns        0.0 B
typed tape + one Philox normal draw, one turn                              81.8 ns       16.0 B
chunk of K = 1024 turns, per turn                                         106.8 ns       16.0 B

# M4: the >128-entry update_line fallback (Vector{Any} per turn)
update_line, 120 entries (60 wrapped crab cavities)                      7369.4 ns        0.0 B
update_line, 130 entries (65 wrapped crab cavities)                     20302.2 ns    63680.0 B

# versions: Julia 1.12.4, Octopus at 3d68b15f, threads 1
EXIT 0
```

## Probe L: `update_line` on long lines with no wrapper (after the review's RV5-10)

`result/turn_values_2026_12_13/probes/probe_long_line.jl`, inside a function (no global capture), one thread, NUMA node 0,
on `0c76ccd6` (no `src/` change since `3d68b15f`):

```julia
# update_line on long lines of plain drifts (no wrapper), measured inside a function (the review's RV5-10, re-measured
# without a global capture). Run: jl-CO --project=. --threads=1 <this file>
using Octopus
function measure(n)
    ctx = TrackingContext(turn=7, seed=42)
    line = ntuple(i -> compile_runtime(DriftSpec(L=0.1 * (1 + (i % 3)))), n)
    Octopus.update_line(line, ctx); Octopus.update_line(line, ctx)
    a = @allocated Octopus.update_line(line, ctx)
    t0 = time_ns(); for _ in 1:2000; Octopus.update_line(line, ctx); end
    return a, (time_ns() - t0) / 2000
end
for n in (120, 128, 129, 130, 300)
    a, t = measure(n)
    println("update_line, $(n) drifts, no wrapper: $(a) B, $(round(t; digits=1)) ns per call")
end
```

```
update_line, 120 drifts, no wrapper: 0 B, 12984.8 ns per call
update_line, 128 drifts, no wrapper: 0 B, 26624.3 ns per call
update_line, 129 drifts, no wrapper: 65328 B, 167261.3 ns per call
update_line, 130 drifts, no wrapper: 65792 B, 18084.7 ns per call
update_line, 300 drifts, no wrapper: 151432 B, 32765.9 ns per call
```
