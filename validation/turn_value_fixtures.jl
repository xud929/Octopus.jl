#=
Turn-value preservation against the frozen stage 0 fixtures.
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
one backend, precision and host. The RF strength and offset comparison measures the D8 change in arithmetic.
Legacy labels and FNV digests below are comparison keys only. These are preservation data, not a physics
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
function receipt(key, audit, turns; beams=1)
    receipts = execution_receipts(audit)
    rr = filter(r -> r.consumer === :turn_values, receipts)
    @assert [r.values.beam for r in rr] == 1:beams
    @assert all(r -> r.backend === (GPU ? CUDABackend : CPUThreadsBackend) &&
        r.values.first_turn == 0 && r.values.turns == turns && r.values.fills == turns, rr)
    r = first(rr)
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
    return map(x -> x.values, rr)
end

# Check the committed window as well as the planned turns in the receipt.
function recorded_window(key, path, seed, rc)
    out = TaskOutput(path)
    ledger = read(out, :execution)
    @assert only(ledger.start_turn) == 0 && only(ledger.turns) == NTURNS
    @assert only(ledger.current_turn) == NTURNS - 1
    @assert only(ledger.rng_seed) == seed && only(ledger.rng_method) == "philox"
    record("$key.seed", only(ledger.rng_seed))
    record("$key.rng_method", only(ledger.rng_method))
    entry = only(read(out, :turn_values))
    @assert entry.first_turn == 0 && entry.turns == NTURNS
    @assert Tuple(entry.sources) == Tuple(rc.source_metadata)
    @assert Tuple(entry.placements) == Tuple(rc.placements)
    @assert size(entry.values) == (NTURNS, rc.sources)
    @assert size(entry.fields) == (NTURNS, length(entry.placements))
    @assert all(isfinite, entry.values) && all(isfinite, entry.fields)
    @assert all(s -> s.beam == 1 && s.outputs == 1, entry.sources)
    return entry
end

# Project actual source metadata onto the old comparison keys. For a table
# the pinned hash covers *all* rows, not just the 128 rows of this window.
function stage0_slot(s, slot; table=nothing, name="")
    if table === nothing
        @assert s.kind in (:white, :pink)
        return (;slot, kind=s.kind, rng_id=s.rng_id, digest=UInt64(0), name="", length=0,
                sigma=s.sigma, octaves=get(s,:octaves,0))
    end
    @assert s.kind in (:table, :spectral)
    bytes = reinterpret(UInt8, vec(table))
    @assert s.sha256 == bytes2hex(sha256(bytes)) && length(table) == s.rows
    digest = foldl((h, x) -> (h ⊻ UInt64(x)) * 0x100000001b3, bytes; init=0xcbf29ce484222325)
    return (;slot, kind=:table, rng_id=UInt64(0), digest, name, length=s.rows, sigma=0.0, octaves=0)
end

function save_series(key, slot, nominal, samples, projected)
    record("$key.$slot.source", projected)
    record("$key.$slot.nominal", nominal)
    record("$key.$slot.series_sha256", bytes2hex(sha256(reinterpret(UInt8, collect(samples)))))
end

function rf(T)
    key = "rf.$T"
    seed = 42
    set_global_rng!(seed=seed, method=:philox)
    policy = GPU ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy()
    ref = ReferenceParticle(:proton; E0=275e9)
    beam = Beam(129, policy, T; reference=ref, npart=1e10, rng_id=1,
                beta=(1,1,1), emit=(1e-8,1e-8,1e-6))
    source = WhiteNoise(1e-4; rng_id=21, lane=2)
    cavity(v) = ThinRFCavitySpec{T}(400.8e6; voltage=v, reference=ref, phase=0.3)
    v0 = 12.0e6
    spec = cavity(v0 * (1 + source))
    path = joinpath(OUT, "$key.h5")
    task = TrackingTask((spec,); policy, artifact=RunArtifact(path; record_turn_values=true))
    audit = with_execution_audit() do
        execute!(task, beam; turns=NTURNS)
    end
    rc = only(receipt(key, audit, NTURNS))
    entry = recorded_window(key, path, seed, rc)
    s = only(entry.sources)
    @assert s.kind === :white && s.rng_id == 21 && s.lanes == (2,)
    @assert only(entry.placements).field == "voltage"
    plan = Octopus._turn_plan(task)
    binding = only(plan.bindings)
    nominal = (;phase=Float64(binding.base.phase),strength=Float64(binding.base.strength))
    samples = vec(entry.values)
    save_series(key, "strength_noise", nominal, samples, stage0_slot(s, "strength_noise"))
    strengths = T[]
    previous = Float64[]
    # Replay the same plan and compare every strength with a fresh numeric
    # construction at the *recorded* voltage. Keep the old draws separately
    # so that even a changed low bit can be measured without h5py.
    Octopus._turn_window!(plan, 0, NTURNS)
    try
        for i in eachindex(samples)
            n = i - 1
            Octopus._refresh_plan!(plan, nothing, n)
            @assert samples[i] === turn_value(source, n; seed, method=:philox)
            voltage = only(view(entry.fields, i, :))
            @assert voltage === v0 * (1 + samples[i])
            tracked = binding.cell.value.strength
            @assert tracked === compile_runtime(cavity(voltage)).strength
            push!(strengths, tracked)
            u = Octopus.octopus_normal(UInt64(seed), Octopus.rng_method_code(:philox), Int64(n),
                                       s.rng_id, 0, Octopus._RULE_COMPONENT_BASE + only(s.lanes), T)
            push!(previous, Float64(T(s.sigma) * u))
        end
    finally
        Octopus._restore_plan!(plan)
    end
    @assert !allequal(strengths)
    open(joinpath(OUT, "$key.draws.bin"), "w") do f
        write(f, previous, samples)
    end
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
    rc = only(receipt(key, m.audit, NTURNS))
    entry = recorded_window(key, m.artifact_path, m.input.seed, rc)
    @assert m.cn.rule === rule && rc.sources == 4 * count(!iszero, m.input.crab_cavity.harmonic_weights)
    @assert Set(p.name for p in entry.placements) == Set(["tccb", "tcca"])
    for (j, s) in enumerate(entry.sources)
        @assert s.kind === rule
        tag = match(r"^(tccb|tcca)\.(phase|strength)\[([0-9]+)\]$", s.name)
        @assert tag !== nothing
        cavity, signal = String(tag[1]), String(tag[2])
        i = parse(Int, tag[3])
        lane = signal == "phase" ? i : m.N_harmonics + i
        slot = "$(signal)_noise[$i]"
        inputs = getproperty(m, Symbol(cavity * "_noise"))
        source = getproperty(inputs, Symbol(signal))[i]
        samples = entry.values[:,j]
        if rule === :table
            @assert s.input_type === Float64
            table = source.source.values
            projected = stage0_slot(s, slot; table, name="$(cavity)_$(slot)_synthetic_white")
            @assert isequal(samples, table[1:NTURNS])
        else
            @assert s.lanes == (lane,) && s.rng_id == (cavity == "tccb" ? 10 : 20) + lane
            @assert s.seed == m.input.seed && s.method === :philox
            if rule === :spectral
                @assert s.band == m.cn.band && s.amplitudes === m.cn.amplitudes
                @assert s.spectrum == string(m.cn.spectrum)
                table = spectral_turn_table(m.cn.spectrum, s.sigma, m.cn.band;
                    turns=m.cn.table_turns, seed=m.input.seed, rng_id=s.rng_id, lane,
                    amplitudes=m.cn.amplitudes).source
                projected = stage0_slot(s, slot; table=table.values, name=replace(table.name, "lane="=>"slot="))
                @assert isequal(samples, table.values[1:NTURNS])
            else
                projected = stage0_slot(s, slot)
                @assert all(n -> samples[n+1] === turn_value(source, n; seed=m.input.seed, method=:philox),
                            0:NTURNS-1)
            end
        end
        nominal = (;phase=m.input.crab_cavity.phase[i], strengthX=m.cc_strength_x[i],
                   strengthY=m.input.crab_cavity.strength_y[i])
        for field in (signal == "phase" ? (:phase,) : (:strengthX, :strengthY))
            k = only(findall(p -> p.name == cavity && p.field == "$field[$i]", entry.placements))
            want = field === :phase ? nominal.phase .+ samples : getproperty(nominal,field) .* (1 .+ samples)
            @assert isequal(entry.fields[:,k], want)
        end
        save_series("$key.$cavity", slot, nominal, samples, projected)
    end
    coordinates(key, m.beam, Float64, m.config.n_macro)
end

# Use the suite's parser and the unabridged testset. Append one observation
# inside the existing local scope so the baseline needs no copy of its setup,
# assertions, parameters or tracking calls.
include(joinpath(ROOT, "test", "suite_structure.jl"))
function capture_strong(audit, b1, b2, task)
    turns = task.next_turn[]
    entries = receipt("strong", audit, turns; beams=2)
    record("strong.seed", global_rng_seed())
    record("strong.rng_method", global_rng_method())
    for (i, (entry, beam)) in enumerate(zip(entries, (b1, b2)))
        key = "strong.beam$i"
        source = only(entry.source_metadata)
        @assert all(p -> p.kind === :thin_crab_cavity && p.beam == i, entry.placements)
        if i == 1
            @assert source.kind === :white && source.lanes == (1,)
            projected = stage0_slot(source, "phase_noise[1]")
        else
            table = only(task.runtime_entries_cache2[][1].turn_plan.row.sources)
            projected = stage0_slot(source, "strength_noise[1]"; table=table.values, name=source.name)
        end
        record("$key.receipt", (;element="ThinCrabCavity", beam=entry.beam, slots=Any[projected]))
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
    push!(block.args, :(capture_strong(audit, b1, b2, task)))
    counts = Test.get_test_counts(Core.eval(Main, unit.expr))
    @assert counts.passes > 0 && counts.broken == counts.cumulative_broken == 0
    record("strong.passes", counts.passes + counts.cumulative_passes)
end

for T in (Float32, Float64)
    rf(T)
end
if CASE == "all"
    # The historical baseline predates the joint process and the program,
    # function, TURN and in-order sources. A new kind requires a coverage decision.
    kinds = filter(k -> k ∉ (:correlated, :turn, :program, :function, :generator,
                              :random_walk, :ornstein_uhlenbeck), Octopus._turn_source_kinds())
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
