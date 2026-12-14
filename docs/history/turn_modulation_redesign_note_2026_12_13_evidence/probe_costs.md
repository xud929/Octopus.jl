# The cost probes of the turn-value design note (2026-12-13): M1, M2, M4, L, R and T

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

## Probe R: the per-turn rebuild of one element, by kind and route (after the owner's decision: host only)

`result/turn_values_2026_12_13/probes/probe_rebuild_host.jl`, one thread, NUMA node 1, on `776a6b95` (no `src/` change since
`3d68b15f`). Its first run timed the typed struct builds without storing the result and read 0.0 ns (the compiler
dropped the unused struct); the second stores each result in a `Ref`, and is the one quoted.

```julia
# Probe R (the turn-value note, 2026-12-13, after the owner's decision that turn-modulated elements are rebuilt on the
# host once per turn, never in the kernel): what a per-turn rebuild costs per element kind, by route.
#   typed   -- the runtime struct built from its numeric fields (the lower bound of a typed realiser)
#   typed+  -- a typed derivation the compile already has as a function (the RF cavity's `_prepare_nominal`)
#   generic -- the spec built again and `compile_runtime` (the note's first "replay" route)
# Run: jl-CO --project=. --threads=1 <this file>  (one thread, CUDA not loaded). Median of 7 batches, ns per call; bytes
# allocated per call over one batch after warm-up. Every closure captures typed locals (no global capture).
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
report(label, (t, a)) = @printf("%-78s %12.1f ns %10.1f B\n", label, t, a)

function rf_cases()
    ref = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
    spec = ThinRFCavitySpec(591.0e6; voltage=20.0e6, e0=275.0e9, mc2=PMASS_EV, charge=1.0)
    rf = compile_runtime(spec)
    dep = Octopus._rf_reference_dependence(spec, 1.0, PMASS_EV, 3833.8451, nothing)
    v = Ref(20.0e6)
    report("RF cavity, typed+: _prepare_nominal at a live reference", timed(() -> Octopus._prepare_nominal(rf, dep, ref, 7), 500_000))
    sink = Ref(rf)
    report("RF cavity, typed: the struct from its fields (strength, phase moved), stored",
           timed(() -> sink[] = typeof(rf)(rf.method, rf.strength * (1 + 1e-4 * v[] / 2.0e7), rf.k, rf.phase + 1e-4, rf.L,
                                  rf.beta0, rf.gamma0, rf.ds_turn), 1_000_000))
    report("RF cavity, generic: the spec built again and compile_runtime",
           timed(() -> compile_runtime(ThinRFCavitySpec(591.0e6; voltage=v[], e0=275.0e9, mc2=PMASS_EV, charge=1.0)), 20_000))
end

function crab_cases()
    for N in (1, 3)
        spec = ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(i -> 2.0e-3 / i, N), phase=ntuple(i -> 0.0, N))
        c = compile_runtime(spec)
        d = Ref(1.0e-4)
        csink = Ref(c)
        report("crab cavity N=$N, typed: the struct with every phase and strength moved, stored",
               timed(() -> csink[] = typeof(c)(c.method, c.kcc, map(s -> s * (1 + d[]), c.strengthX), map(s -> s * (1 + d[]), c.strengthY),
                                     map(p -> p + d[], c.phase)), 1_000_000))
        noisy = ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(i -> 2.0e-3 / i, N), phase=ntuple(i -> 0.0, N),
                                      phase_noise=ntuple(i -> WhiteNoise(1e-3; rng_id=1000 + 10N + i), N),
                                      strength_noise=ntuple(i -> WhiteNoise(1e-4; rng_id=2000 + 10N + i), N))
        w = compile_runtime(noisy)
        ctx = TrackingContext(turn=7, seed=42)
        report("crab cavity N=$N, today's update: $(2N) white draws and the struct", timed(() -> Octopus.update(w, ctx), 500_000))
        report("crab cavity N=$N, generic: the spec built again and compile_runtime",
               timed(() -> compile_runtime(ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(i -> 2.0e-3 / i * (1 + d[]), N),
                                                                 phase=ntuple(i -> d[], N))), 10_000))
    end
end

function linear6d_cases()
    ip = LinearOptics(; beta=(0.8, 0.072, 6.0e-2 / 6.6e-4), alpha=(0.0, 0.0, 0.0))
    mu = Ref(2pi * 0.228)
    spec = Linear6DSpec{Float64}(ip, ip; dmu=(mu[], 2pi * 0.21, 2pi * 0.01))
    L = compile_runtime(spec)
    lsink = Ref(L)
    report("Linear6D (tune modulation), typed: the struct from 36 entries, its symplectic check, stored",
           timed(() -> lsink[] = Linear6D(L.method, L.matrix), 1_000_000))
    report("Linear6D, typed+: _linear6d_matrix_from_optics on the stored spec",
           timed(() -> Octopus._linear6d_matrix_from_optics(spec), 100_000))
    report("Linear6D, generic: Linear6DSpec(optics, optics; dmu) and compile_runtime",
           timed(() -> compile_runtime(Linear6DSpec{Float64}(ip, ip; dmu=(mu[], 2pi * 0.21, 2pi * 0.01))), 10_000))
end

function strong_beam_cases()
    for ns in (1, 7, 31)
        spec = GaussianStrongBeamSpec{Float64}(; kbb=1.0e-4, klum=1.0, beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6), ns=ns,
                                               sigz=0.007, slice_method=:equal_area)
        g = compile_runtime(spec)
        kb = Ref(1.0e-4)
        report("Gaussian strong beam ns=$ns, typed in place: thin.kbb written (7a, orbit alike)",
               timed(() -> (g.thin.kbb = kb[]; nothing), 1_000_000))
        sx = Ref(95.0e-6)
        report("Gaussian strong beam ns=$ns, generic: spec at a new sigma and compile_runtime (size noise)",
               timed(() -> compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=1.0e-4, klum=1.0, beta=(0.55, 0.056),
                                                                          sigma=(sx[], 8.5e-6), ns=ns, sigz=0.007,
                                                                          slice_method=:equal_area)), 5_000))
    end
end

println("# Probe R: the per-turn rebuild of one element, by kind and route (host, one thread)")
rf_cases()
crab_cases()
linear6d_cases()
strong_beam_cases()
println("\n# versions: Julia $(VERSION), Octopus at $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)), threads $(Threads.nthreads())")
```

```
# Probe R: the per-turn rebuild of one element, by kind and route (host, one thread)
RF cavity, typed+: _prepare_nominal at a live reference                                 5.5 ns        0.0 B
RF cavity, typed: the struct from its fields (strength, phase moved), stored            1.2 ns        0.0 B
RF cavity, generic: the spec built again and compile_runtime                        27764.6 ns     9568.0 B
crab cavity N=1, typed: the struct with every phase and strength moved, stored          1.2 ns        0.0 B
crab cavity N=1, today's update: 2 white draws and the struct                         107.3 ns        0.0 B
crab cavity N=1, generic: the spec built again and compile_runtime                  27985.2 ns     8560.0 B
crab cavity N=3, typed: the struct with every phase and strength moved, stored          1.2 ns        0.0 B
crab cavity N=3, today's update: 6 white draws and the struct                         306.5 ns        0.0 B
crab cavity N=3, generic: the spec built again and compile_runtime                  31364.6 ns    10512.0 B
Linear6D (tune modulation), typed: the struct from 36 entries, its symplectic check, stored        261.8 ns        0.0 B
Linear6D, typed+: _linear6d_matrix_from_optics on the stored spec                  172990.2 ns   113024.0 B
Linear6D, generic: Linear6DSpec(optics, optics; dmu) and compile_runtime           194342.8 ns   126688.0 B
Gaussian strong beam ns=1, typed in place: thin.kbb written (7a, orbit alike)           0.2 ns        0.0 B
Gaussian strong beam ns=1, generic: spec at a new sigma and compile_runtime (size noise)      53620.4 ns    21344.0 B
Gaussian strong beam ns=7, typed in place: thin.kbb written (7a, orbit alike)           0.2 ns        0.0 B
Gaussian strong beam ns=7, generic: spec at a new sigma and compile_runtime (size noise)      69785.3 ns    25168.0 B
Gaussian strong beam ns=31, typed in place: thin.kbb written (7a, orbit alike)          0.2 ns        0.0 B
Gaussian strong beam ns=31, generic: spec at a new sigma and compile_runtime (size noise)     134681.8 ns    43808.0 B

# versions: Julia 1.12.4, Octopus at 776a6b95, threads 1
```

The first run (typed rows without a sink):

```
RF cavity, typed+: _prepare_nominal at a live reference                                 5.5 ns        0.0 B
RF cavity, typed: the struct from its fields (strength, phase moved)                    0.0 ns        0.0 B
crab cavity N=1, typed: the struct with every phase and strength moved                  0.0 ns        0.0 B
crab cavity N=3, typed: the struct with every phase and strength moved                  0.0 ns        0.0 B
Linear6D (tune modulation), typed: the struct from 36 entries, its symplectic check        249.7 ns        0.0 B
Linear6D, typed+: _linear6d_matrix_from_optics on the stored spec                  173355.4 ns   113024.0 B
Gaussian strong beam ns=1, typed in place: thin.kbb written (7a, orbit alike)           0.2 ns        0.0 B
Gaussian strong beam ns=7, typed in place: thin.kbb written (7a, orbit alike)           0.2 ns        0.0 B
Gaussian strong beam ns=31, typed in place: thin.kbb written (7a, orbit alike)          0.2 ns        0.0 B
```

## Probe T: what a real turn pays, modulated against plain (CUDA Float64 and Float32 at 10^6, CPU Float64 at 10^4)

`probe_turn_cost.jl` (Float64) and `probe_turn_cost_T.jl` (the same with a precision argument, run for Float32), four
threads, NUMA node 0 (the GPU's), the RTX 4500 Ada idle otherwise, on `776a6b95`. Per-turn wall time from
`turn_timings` over 200 turns after a 5-turn warm-up window.

```julia
# Probe T (the turn-value note, 2026-12-13): what today's per-turn host rebuild costs a real turn, end to end.
# A line of one Linear6D one-turn map and `ncrab` (thin crab cavity, short drift) pairs; the same line with every crab
# cavity modulated (white phase and strength noise: today's `TurnModulated`, rebuilt on the host every turn by its
# typed `update`, the route the note keeps) and without (plain cavities, which today still pay `update_line`). Per-turn
# wall time from `turn_timings` (record_turn_times = true), median over the measured turns after a warm-up window that
# compiles. Usage: jl-CO --project=. --threads=4 <this file> <backend: cuda|cpu> <particles> <turns> [Float32|Float64]
using Octopus, Printf, Statistics
const BACKEND = ARGS[1]
BACKEND == "cuda" && @eval using CUDA
const NPART = parse(Int, ARGS[2])
const TURNS = parse(Int, ARGS[3])
const T = length(ARGS) >= 4 && ARGS[4] == "Float32" ? Float32 : Float64
const REF = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
const IP = LinearOptics{T}(; beta=(0.8, 0.072, 6.0e-2 / 6.6e-4))
const EMIT = ((95.0e-6)^2 / 0.8, (8.5e-6)^2 / 0.072, 6.0e-2 * 6.6e-4)
policy() = BACKEND == "cuda" ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(4)

function build_line(ncrab, noisy, idbase)
    entries = Any[Linear6DSpec{T}(IP, IP; dmu=(2pi * 0.228, 2pi * 0.21, 2pi * 0.01))]
    for k in 1:ncrab
        pn = noisy ? (WhiteNoise(T(1.0e-6); rng_id=idbase + 2k),) : ()
        sn = noisy ? (WhiteNoise(T(1.0e-6); rng_id=idbase + 2k + 1),) : ()
        push!(entries, ThinCrabCavitySpec{1,T}(197.0e6; strengthX=(1.0e-7,), phase=(0.0,), phase_noise=pn, strength_noise=sn))
        push!(entries, DriftSpec{T}(L=1.0e-3))
    end
    return Tuple(entries)
end

function host_update_cost(line)
    rt = map(compile_runtime, line)
    ctx = TrackingContext(turn=7, seed=42)
    Octopus.update_line(rt, ctx); Octopus.update_line(rt, ctx)
    a = @allocated Octopus.update_line(rt, ctx)
    t0 = time_ns(); for _ in 1:200; Octopus.update_line(rt, ctx); end
    return (time_ns() - t0) / 200 / 1e3, a
end

function run_case(ncrab, noisy, idbase)
    line = build_line(ncrab, noisy, idbase)
    beam = Beam(NPART, policy(), T; optics=IP, emit=EMIT, rng_id=1, reference=REF)
    task = TrackingTask(line; policy=policy(), record_turn_times=true)
    execute!(task, beam; turns=5)                      # compiles the kernels and the hooks
    execute!(task, beam; turns=TURNS)
    t = turn_timings(task)[end-TURNS+1:end]
    hu, ha = host_update_cost(line)
    @printf("%-5s %-7s n=%-8d entries=%-4d modulated=%-3d %-6s turn median %9.1f us  p10 %9.1f  p90 %9.1f | host update_line %8.2f us %8d B\n",
            BACKEND, T, NPART, length(line), noisy ? ncrab : 0, noisy ? "noisy" : "plain",
            1e6 * median(t), 1e6 * quantile(t, 0.1), 1e6 * quantile(t, 0.9), hu, ha)
    flush(stdout)
end

let idbase = 10_000
    for ncrab in (1, 10, 50, 64)
        for noisy in (false, true)
            run_case(ncrab, noisy, idbase)
            idbase += 1_000
        end
    end
end
println("# versions: Julia $(VERSION), Octopus at $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`)), threads $(Threads.nthreads())")
```

```
cuda  n=1000000  entries=3    modulated=0   plain  turn median     636.4 us  p10     630.5  p90     698.4 | host update_line     0.16 us        0 B
cuda  n=1000000  entries=3    modulated=1   noisy  turn median     636.6 us  p10     629.8  p90     728.3 | host update_line     0.44 us        0 B
cuda  n=1000000  entries=21   modulated=0   plain  turn median    4849.8 us  p10    4828.2  p90    4884.3 | host update_line     1.11 us        0 B
cuda  n=1000000  entries=21   modulated=10  noisy  turn median    4862.2 us  p10    4839.7  p90    4897.4 | host update_line     4.86 us        0 B
cuda  n=1000000  entries=101  modulated=0   plain  turn median   23131.2 us  p10   22903.7  p90   23302.0 | host update_line     1.68 us        0 B
cuda  n=1000000  entries=101  modulated=50  noisy  turn median   23059.8 us  p10   22978.9  p90   28281.0 | host update_line    21.05 us        0 B
cuda  n=1000000  entries=129  modulated=0   plain  turn median   29580.6 us  p10   29364.9  p90   37244.8 | host update_line    20.55 us    44224 B
cuda  n=1000000  entries=129  modulated=64  noisy  turn median   29752.7 us  p10   29643.7  p90   37271.4 | host update_line   124.65 us    63680 B
cpu   n=10000    entries=3    modulated=0   plain  turn median     584.1 us  p10     454.7  p90     705.3 | host update_line     0.27 us        0 B
cpu   n=10000    entries=3    modulated=1   noisy  turn median     575.2 us  p10     424.6  p90     686.8 | host update_line     0.51 us        0 B
cpu   n=10000    entries=21   modulated=0   plain  turn median    1787.9 us  p10    1616.1  p90    3238.2 | host update_line     0.63 us        0 B
cpu   n=10000    entries=21   modulated=10  noisy  turn median    1761.4 us  p10    1657.6  p90    3196.5 | host update_line     5.48 us        0 B
cpu   n=10000    entries=101  modulated=0   plain  turn median    7902.8 us  p10    7810.8  p90    8056.6 | host update_line     1.30 us        0 B
cpu   n=10000    entries=101  modulated=50  noisy  turn median    8008.1 us  p10    7908.1  p90    8411.0 | host update_line    22.36 us        0 B
cpu   n=10000    entries=129  modulated=0   plain  turn median   46932.6 us  p10   32547.1  p90   59499.5 | host update_line    23.55 us    44224 B
cpu   n=10000    entries=129  modulated=64  noisy  turn median   61905.9 us  p10   48113.0  p90   67300.1 | host update_line    52.21 us    63680 B
cuda  Float32 n=1000000  entries=3    modulated=0   plain  turn median      96.5 us  p10      95.1  p90      98.2 | host update_line     0.25 us        0 B
cuda  Float32 n=1000000  entries=3    modulated=1   noisy  turn median      95.9 us  p10      94.4  p90      97.6 | host update_line     0.23 us        0 B
cuda  Float32 n=1000000  entries=21   modulated=0   plain  turn median     410.6 us  p10     407.0  p90     416.2 | host update_line     0.30 us        0 B
cuda  Float32 n=1000000  entries=21   modulated=10  noisy  turn median     415.7 us  p10     412.4  p90     420.2 | host update_line     1.70 us        0 B
cuda  Float32 n=1000000  entries=101  modulated=0   plain  turn median    4719.5 us  p10    4341.4  p90    4871.9 | host update_line     0.87 us        0 B
cuda  Float32 n=1000000  entries=101  modulated=50  noisy  turn median    4943.1 us  p10    4559.5  p90    5015.3 | host update_line    15.57 us        0 B
cuda  Float32 n=1000000  entries=129  modulated=0   plain  turn median    6347.9 us  p10    6028.1  p90    6512.3 | host update_line    19.92 us    29488 B
cuda  Float32 n=1000000  entries=129  modulated=64  noisy  turn median    6546.0 us  p10    6438.2  p90   13045.7 | host update_line    44.59 us    43824 B
```

## Probe A: where the Float32 CUDA overhead goes

`probe_attribution.jl` with its line builder `probe_turn_cost_lines.jl` (probe T's, Float32), on `776a6b95`:

```julia
# The line builder of probe T, Float32, for probe A.
using Octopus
const T = Float32
const REF = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
const IP = LinearOptics{T}(; beta=(0.8, 0.072, 6.0e-2 / 6.6e-4))
const EMIT = ((95.0e-6)^2 / 0.8, (8.5e-6)^2 / 0.072, 6.0e-2 * 6.6e-4)

function build_line(ncrab, noisy, idbase)
    entries = Any[Linear6DSpec{T}(IP, IP; dmu=(2pi * 0.228, 2pi * 0.21, 2pi * 0.01))]
    for k in 1:ncrab
        pn = noisy ? (WhiteNoise(T(1.0e-6); rng_id=idbase + 2k),) : ()
        sn = noisy ? (WhiteNoise(T(1.0e-6); rng_id=idbase + 2k + 1),) : ()
        push!(entries, ThinCrabCavitySpec{1,T}(197.0e6; strengthX=(1.0e-7,), phase=(0.0,), phase_noise=pn, strength_noise=sn))
        push!(entries, DriftSpec{T}(L=1.0e-3))
    end
    return Tuple(entries)
end


# Probe A (the turn-value note, 2026-12-13): where the +4.7% of a Float32 CUDA turn with 50 modulated crab cavities
# (probe T) goes, when the element rebuild itself (update_line) is 15.6 us of it. On the 101-entry line of probe T,
# plain against modulated: the :cuda_fused_launch receipt's segments, and the host cost of converting the line for a
# launch (CUDA.cudaconvert of the tuple), the step a changed tuple cannot skip.
using Octopus, CUDA, Printf, Statistics
include(joinpath(@__DIR__, "probe_turn_cost_lines.jl"))
for noisy in (false, true)
    line = build_line(50, noisy, noisy ? 90_000 : 80_000)
    rt = map(compile_runtime, line)
    beam = Beam(1_000_000, CUDAExecutionPolicy(), T; optics=IP, emit=EMIT, rng_id=1, reference=REF)
    task = TrackingTask(line; policy=CUDAExecutionPolicy())
    execute!(task, beam; turns=2)
    audit = with_execution_audit() do
        execute!(task, beam; turns=1)
    end
    r = [x for x in execution_receipts(audit) if x.consumer === :cuda_fused_launch]
    segs = isempty(r) ? "none" : string(r[end].values.segments)
    CUDA.cudaconvert(rt); CUDA.cudaconvert(rt)
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns(); for _ in 1:200; CUDA.cudaconvert(rt); end; push!(ts, (time_ns() - t0) / 200 / 1e3)
    end
    @printf("%-6s segments %s | cudaconvert of the 101-entry line %8.2f us per launch | converted %d B, host tuple %d B\n",
            noisy ? "noisy" : "plain", segs, median(ts), sizeof(typeof(CUDA.cudaconvert(rt))), sizeof(typeof(rt)))
end
```

```
plain  segments 1 | cudaconvert of the 101-entry line   104.38 us per launch | converted 5344 B, host tuple 5344 B
noisy  segments 1 | cudaconvert of the 101-entry line   205.79 us per launch | converted 5344 B, host tuple 7744 B
```
