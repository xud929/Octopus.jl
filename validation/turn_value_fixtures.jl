#=
Turn-value stage 0, additional preservation fixtures on the unchanged tracking code.
Run from the project root with Julia 1.12, one process per backend, e.g.
  julia --startup-file=no --project=. --threads=4 validation/turn_value_fixtures.jl backend=cpu out=result/tv-cpu
Arguments: backend=cpu|cuda, case=all|rf, out=<empty directory>. No environment switches.
The CPU arm includes the suite's strong-strong window and receipt test. The RF-only
arm exercises both precisions without loading the crab example or the suite.
GATE-CUDA-ARM: args backend=cuda case=rf out=@TMP@ ; verdict "TURN-VALUE FIXTURES COMPLETE"

Reference: the crab noise example (128 turns, all active rule kinds), an RF
cavity with voltage input and relative strength noise, and the named suite
fixture. Compare the artifact and receipt with the requested rule and backend,
and each recorded offset with the rule evaluated for the same turn (bitwise).
Save fixtures.tsv (sorted key, value), per-case HDF5 artifacts and final
coordinate bytes. SHA-256 over the native coordinate vectors in coordinate_arrays
order and over individual Float64 series, no framing. Compare digests within
one backend, precision and host. RF strengths are retained for measuring the
subsequent change of rounding order. These are preservation data, not a physics
tolerance for differences between CPU and CUDA.
=#
using Octopus, SHA, Test
import CUDA

const ROOT = normpath(joinpath(@__DIR__, ".."))
const NTURNS = 128
const ROWS = Dict{String,String}()

function options(args)
    opts = Dict("backend" => "cpu", "case" => "all", "out" => "result/turn-value-fixtures")
    seen = Set{String}()
    for arg in args
        kv = split(arg, '='; limit=2)
        length(kv) == 2 && haskey(opts, kv[1]) && !isempty(kv[2]) || error("invalid argument $arg")
        kv[1] in seen && error("duplicate option $(kv[1])")
        push!(seen, kv[1])
        opts[kv[1]] = kv[2]
    end
    opts["backend"] in ("cpu", "cuda") || error("backend must be cpu or cuda")
    opts["case"] in ("all", "rf") || error("case must be all or rf")
    if opts["backend"] == "cuda"
        CUDA.functional() || error("CUDA requested but unavailable")
    end
    dest = abspath(opts["out"])
    mkpath(dest)
    isempty(readdir(dest)) || error("out=$dest must be empty")
    return opts["backend"] == "cuda", opts["case"], dest
end
const GPU, CASE, OUT = options(ARGS)

function record(key, value)
    haskey(ROWS, key) && error("duplicate fixture key $key")
    occursin(r"[\t\r\n]", key * string(value)) && error("invalid TSV entry for $key")
    ROWS[key] = string(value)
end

function coordinates(key, beam, T, n)
    xyz = map(Array, coordinate_arrays(beam))
    @assert length(xyz) == 6 && all(a -> eltype(a) === T && length(a) == n && all(isfinite, a), xyz)
    path = joinpath(OUT, key * ".bin")
    open(path, "w") do io
        foreach(a -> write(io, a), xyz)
    end
    record("$key.particles", n)
    record("$key.type", T)
    record("$key.coordinates_sha256", bytes2hex(open(sha256, path)))
end

# The audit identifies the backend that executed. Check that the matching
# consumer ran, and that this call has one complete modulation window.
function receipt(key, audit, turns)
    receipts = execution_receipts(audit)
    r = only(r for r in receipts if r.consumer === :turn_modulation)
    @assert r.backend === (GPU ? CUDABackend : CPUThreadsBackend)
    if GPU
        @assert any(r -> r.consumer === :cuda_device, receipts)
        @assert any(r -> r.consumer in (:cuda_fused_launch, :cuda_weak_strong_launch), receipts)
    else
        workers = [r.values for r in receipts if r.consumer === :cpu_logical_workers]
        @assert !isempty(workers) && all(w -> w.pool_threads == Threads.nthreads(:default), workers)
        record("$key.pool_threads", first(workers).pool_threads)
    end
    @assert r.values.first_turn == 0 && r.values.turns == turns
    record("$key.backend", r.backend)
    record("$key.first_turn", r.values.first_turn)
    record("$key.turns", r.values.turns)
    return r.values.elements
end

# Check the committed window as well as the planned turns in the receipt.
function recorded_elements(key, path, seed)
    out = TaskOutput(path)
    ledger = read(out, :execution)
    @assert only(ledger.start_turn) == 0 && only(ledger.turns) == NTURNS
    @assert only(ledger.current_turn) == NTURNS - 1
    @assert only(ledger.rng_seed) == seed && only(ledger.rng_method) == "philox"
    record("$key.seed", only(ledger.rng_seed))
    record("$key.rng_method", only(ledger.rng_method))
    return only(read(out, :turn_modulation)).elements
end

# Compare all active columns, retaining the slot number in the RNG key even
# when a preceding harmonic is inactive. Recompile only for this check.
function series(key, elem, rc, spec, T, seed)
    w = compile_runtime(spec)
    slots = Octopus._slot_rules(w.rule)
    nominals = Octopus._slot_nominals(w.rule, w.base)
    @assert (elem.first_turn, elem.turns) == (0, NTURNS)
    @assert (elem.beam, elem.element) == (rc.beam, rc.element)
    @assert length(elem.slots) == length(rc.slots) == count(p -> last(p) !== nothing, slots) > 0
    for (s, reported) in zip(elem.slots, rc.slots)
        @assert all(k -> getproperty(s, k) == getproperty(reported, k), keys(reported))
        lane = only(i for i in eachindex(slots) if slots[i][1] == s.slot)
        rule = slots[lane][2]
        @assert s.kind == Octopus._rule_kind(rule)
        @assert s.nominal === map(Float64, nominals[lane])
        @assert length(s.series) == NTURNS && all(isfinite, s.series)
        if rule isa TurnTable
            @assert (s.name, s.digest, s.length) == (rule.name, rule.digest, length(rule.offsets))
        else
            @assert s.rng_id == rule.rng_id && s.sigma == rule.sigma
        end
        for (i, value) in enumerate(s.series)
            ctx = TrackingContext(turn=i-1, seed=seed, rng_method=:philox)
            expected = first(Octopus._turn_offset(rule, ctx, lane, T))
            value === Float64(expected) || error("$key.$(s.slot) disagrees at turn $(i-1)")
        end
        record("$key.$(s.slot).source", reported)
        record("$key.$(s.slot).nominal", s.nominal)
        record("$key.$(s.slot).series_sha256", bytes2hex(sha256(reinterpret(UInt8, s.series))))
    end
    return w
end

function rf(T)
    key = "rf.$T"
    seed = 42
    set_global_rng!(seed=seed, method=:philox)
    policy = GPU ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy()
    ref = ReferenceParticle(:proton; E0=275e9)
    beam = Beam(129, policy, T; reference=ref, npart=1e10, rng_id=1,
                beta=(1,1,1), emit=(1e-8,1e-8,1e-6))
    spec = ThinRFCavitySpec{T}(400.8e6; voltage=12.0e6, reference=ref, phase=0.3,
                               strength_noise=WhiteNoise(1e-4; rng_id=21))
    path = joinpath(OUT, "$key.h5")
    task = TrackingTask((spec,); policy, artifact=RunArtifact(path; record_turn_modulation=true))
    audit = with_execution_audit() do
        execute!(task, beam; turns=NTURNS)
    end
    rc = only(receipt(key, audit, NTURNS))
    elem = only(recorded_elements(key, path, seed))
    w = series(key, elem, rc, spec, T, seed)
    s = only(elem.slots)
    @assert s.slot == "strength_noise" && s.kind == :white && s.rng_id == 21
    strengths = map(eachindex(s.series)) do i
        ctx = TrackingContext(turn=i-1, seed=seed, rng_method=:philox)
        v = first(Octopus._realize(w.rule, w.base, ctx)).strength
        @assert v === w.base.strength * (one(T) + T(s.series[i]))
        v
    end
    @assert eltype(strengths) === T && !allequal(strengths)
    record("$key.strengths", join(strengths, ','))
    coordinates(key, beam, T, 129)
end

# Execute the example itself in a fresh namespace. Only its two configuration
# assignments are amended in memory, exactly once each. This keeps beam, optics,
# noise sources, tracking, recording and readback coupled to the actual example.
function crab(rule)
    m = Module(gensym())
    @eval m using Octopus
    run = (; execution=GPU ? :cuda : :threads, turns=NTURNS)
    seen = Symbol[]
    function configure(ex)
        if ex isa Expr && ex.head === :(=) && ex.args[1] in (:input, :config)
            lhs, rhs = ex.args
            push!(seen, lhs)
            lhs === :config && return :(config = merge($rhs, $run))
            return :(input = let base = $rhs
                merge(base, (; result_dir=$OUT, crab_noise=merge(base.crab_noise, (;rule=$(QuoteNode(rule))))))
            end)
        end
        return ex
    end
    Base.include(configure, m, joinpath(ROOT, "examples", "crab_cavity_noise.jl"))
    @assert seen == [:input, :config]
    Base.invokelatest(check_crab, m, rule)
end

function check_crab(m, rule)
    key = "crab.$rule"
    rc = receipt(key, m.audit, NTURNS)
    elems = recorded_elements(key, m.artifact_path, m.input.seed)
    @assert m.cn.rule === rule && length(elems) == length(rc) == length(m.modulated_cavities) == 2
    for (label, elem, entry) in zip(m.modulated_cavities, elems, rc)
        spec = getproperty(m, Symbol(label))
        series("$key.$label", elem, entry, spec, Float64, m.input.seed)
        @assert length(elem.slots) == 2 * count(!iszero, m.input.crab_cavity.harmonic_weights)
        for s in elem.slots
            @assert s.kind == (rule === :spectral ? :table : rule)
            @assert startswith(s.name, "spectral(") == (rule === :spectral)
        end
    end
    coordinates(key, m.beam, Float64, m.config.n_macro)
end

# Use the suite's parser and the unabridged testset. Append one observation
# inside the existing local scope so the baseline needs no copy of its setup,
# assertions, parameters or tracking calls.
include(joinpath(ROOT, "test", "suite_structure.jl"))
function capture_strong(audit, b1, b2, turns)
    entries = receipt("strong", audit, turns)
    record("strong.seed", global_rng_seed())
    record("strong.rng_method", global_rng_method())
    for (i, (entry, beam)) in enumerate(zip(entries, (b1, b2)))
        key = "strong.beam$i"
        record("$key.receipt", entry)
        coordinates(key, beam, Float64, 64)
    end
end
function strong()
    # The independent crab run has finished. Its radiation element and the
    # suite's second beam both use id 2, under different seeds.
    reset_rng_id_counter!()
    title = "Turn modulation: the strong-strong window and receipt"
    path = joinpath(ROOT, "test", "suite", "turn_modulation.jl")
    unit = only(u for u in suite_units(read(path, String); filename=path)
                if u.kind === :testset && u.name == title)
    block = unit.expr.args[end]
    @assert block.head === :block
    push!(block.args, :(capture_strong(audit, b1, b2, task.next_turn[])))
    counts = Test.get_test_counts(Core.eval(Main, unit.expr))
    @assert counts.passes > 0 && counts.broken == counts.cumulative_broken == 0
    record("strong.passes", counts.passes + counts.cumulative_passes)
end

for T in (Float32, Float64)
    rf(T)
end
if CASE == "all"
    kinds = Octopus._turn_rule_kinds()
    length(kinds) == 4 || error("check the baseline coverage against the rule catalogue: $kinds")
    foreach(crab, kinds)
    GPU || strong()
end
open(joinpath(OUT, "fixtures.tsv"), "w") do io
    for key in sort!(collect(keys(ROWS)))
        println(io, key, '\t', ROWS[key])
    end
end
println("TURN-VALUE FIXTURES COMPLETE ", CASE, " ", length(ROWS), " entries")
