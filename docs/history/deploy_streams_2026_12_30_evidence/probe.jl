# Run in a fresh process at the repository root. Writes deterministic TOML to stdout.
# julia --startup-file=no --project=. --threads=4 docs/history/deploy_streams_2026_12_30_evidence/probe.jl
# CPU Float64, default contract particle count, seed 0, Philox, explicit registry resets.
# Compare recorded assignments and payloads with verify.py, including its independent
# per-particle Philox replay. Keep the contract's movement and rotation tolerances.
using Octopus, Random, SHA, TOML
using Octopus: _contract_policy, _contract_default_initial_rep, _contract_rep_for_backend,
               _GLOBAL_RNG_ID_COUNTER, _unheld_rng_id, _rng_id_held_by

const ROOT = normpath(joinpath(@__DIR__, "../../.."))
@assert realpath(pathof(Octopus)) == realpath(joinpath(ROOT, "src/Octopus.jl"))
@assert Threads.nthreads() == 4 && isempty(ARGS)
const INPUTS = ("Project.toml", "Manifest.toml", "src/contracts/Contracts.jl",
                "src/elements/particle_tunes.jl", "src/tasks/ParticleTunes.jl",
                "src/math/counter_rng.jl", "src/knobs/turn_noise.jl",
                "src/tasks/RunArtifact.jl", "src/tasks/BPMObserver.jl",
                "src/tasks/BeamObservers.jl", "src/tasks/turn_record.jl",
                relpath(@__FILE__, ROOT))
hashes() = Dict(name => bytes2hex(sha256(read(joinpath(ROOT, name)))) for name in INPUTS)
const BEFORE = hashes()

# Reuse the original fixture expressions. Bind local callables at the two
# observation points. Never replace methods in Octopus. Exclude the unrelated
# strong-strong execution between the two tracking fixtures.
const SOURCE = readlines(joinpath(ROOT, "src/contracts/Contracts.jl"))
at(prefix) = only(findall(l -> startswith(l, prefix), SOURCE))
part(a, b) = join(SOURCE[at(a):at(b)-1], "\n")
Base.include_string(@__MODULE__, """
function traced_tunes(execute!, TuneHistogram, receipt_transform)
    backend = CPUThreadsBackend
    spec_transform = identity
$(part("    metrics = Dict{Symbol,Any}(:backend => backend, :subsets_checked", "function _reference_program_effectiveness()"))
function artifacts(dir, _unheld_rng_id)
    contract = PublicConfigurationEffectivenessContract()
    $(SOURCE[at("    base = _contract_default_initial_rep(contract.n_particles, Float64)")])
$(part("    line = (CrabDispersionSpec{Float64}(zeta1=0.02", "    rep_cpu = nothing"))
$(part("        cpu = CPUThreadsExecutionPolicy(threads=first(worker_sweep))", "        # Explicit kbb, as the equal-configuration probe"))
$(part("        mem_path = joinpath(dir, \"output_memory.h5\")", "        mem_live = read(TaskOutput(mem_task.artifact)"))
    file = observation(task, jitter, hooks, audit_fresh, audit_continued)
    memory = observation(mem_task, mem_jitter, mem_hooks, audit_mem_fresh, audit_mem_continued)
    @assert mem_nothing_on_disk && isfile(task.artifact.path)
    saved = save_run_artifact(mem_task.artifact)
    @assert saved == mem_path && isfile(saved) && !isfile(saved * ".lock")
    return (;file, memory, saved=payload(saved))
end
""", "contract_fixtures")

# Let the actual histogram sampler ask for both uniforms through a forwarding
# RNG. Each draw comes from Julia's rand(adapter), including its bit selection.
const draws = NamedTuple[]
struct Meter{R} <: Random.AbstractRNG
    rng::R
end
function Random.rand(m::Meter)
    r = m.rng
    ordinal = r.ordinal
    u = rand(r)
    @assert r.ordinal == ordinal + 1
    push!(draws, (; id=r.rng_id, particle=r.particle_id, mask=r.plane_mask,
                    epoch=r.epoch, seed=r.seed, method=r.method, ordinal, u))
    return u
end

struct Watched{H}
    histogram::H
    reuse::Int
end
function Random.rand(r::Random.AbstractRNG, h::Watched)
    # Inject the first trial's stream for a prefix of trial two only in
    # the sensitivity experiment. Leave assignment and receipts untouched.
    if h.reuse > 0 && length(draws) >= 8 && r.particle_id <= h.reuse
        r = deepcopy(r)
        r.rng_id = first(draws).id
    end
    return rand(Meter(r), h.histogram)
end

function trials(reuse=0)
    empty!(draws)
    tables, receipts = NamedTuple[], NamedTuple[]
    function record!(task, rep; turns)
        x, px = map(copy, coordinate_arrays(rep)[1:2])
        result = execute!(task, rep; turns)
        t = only(particle_tune_tables(task))
        if !iszero(t.rng_id)
            @assert t.bound && t.planes == (:nux,) && t.global_range == (1:4)
            @assert _rng_id_held_by(t.rng_id, :particle_tunes)
            push!(tables, (; id=t.rng_id, seed=t.seed, method=t.rng_method, epoch=t.epoch,
                             x, px, nux=t.tunes.nux, final_x=copy(rep.x), final_px=copy(rep.px)))
        end
        return result
    end
    function record(rs)
        r = only(filter(r -> r.consumer === :particle_tune_initialization, rs))
        @assert r.backend === CPUThreadsBackend
        iszero(r.values.rng_id) || push!(receipts, r.values)
        return rs
    end
    result = traced_tunes(record!, (args...) -> Watched(TuneHistogram(args...), reuse), record)
    result.passed || (reuse == 4 &&
        result.message == "distinct particle-tune rng_id values did not change tracked coordinates") ||
        error(result.message)
    @assert length(tables) == length(receipts) == 2 && length(draws) == 16
    return (; passed=result.passed, ids=result.metrics[:streams], movement=result.metrics[:rng_id],
              receipts, tables, samples=copy(draws))
end

function payload(artifact)
    out = TaskOutput(artifact)
    ledger = read(out, :execution)
    windows = map(turn_value_provenance(artifact)) do w
        source, placement = only(w.sources), only(w.placements)
        @assert w.recording && size(w.values) == size(w.fields) == (3, 1)
        @assert placement.field == "phase[1]" && placement.source_ids == (source.id,)
        (; execution=w.execution, start=w.first_turn, rows=w.rows, turns=w.turns,
           source, field=placement.field, values=vec(w.values), fields=vec(w.fields))
    end
    # Wall times are intentionally excluded. Check every numeric probe column.
    probe(kind, name) = begin
        p = read(out, kind; name)
        @assert p.path == name && p.s == 0
        (; (k => v for (k, v) in pairs(p) if v isa AbstractVector)...)
    end
    return (; start=ledger.start_turn, turns=ledger.turns, last=ledger.current_turn,
              seed=ledger.rng_seed, method=ledger.rng_method, windows,
              bpm_id=read(out, :bpm; name="b").attrs.rng_id,
              moments=probe(:moments,"m"), bpm=probe(:bpm,"b"), snapshot=probe(:snapshot,"s"))
end

function observation(task, jitter, hooks, audits...)
    noise, bpm = jitter.source.rng_id, last(hooks).observer.rng_id
    @assert _rng_id_held_by(noise, :turn_rule) && _rng_id_held_by(bpm, :bpm_observer)
    receipts = map(audits) do audit
        rs = execution_receipts(audit)
        r = only(filter(r -> r.consumer === :run_artifact_output, rs))
        a = r.values
        @assert r.backend === CPUThreadsBackend && a.artifact == task.artifact.path
        @assert a.record_turn_values && a.recording && a.append && a.capacity == 2
        readings = [r.values for r in rs if r.consumer === :bpm_reading]
        @assert all(b -> b.rng_id == bpm && !b.noise_drawn && b.occurrence === nothing, readings)
        (; storage=a.storage, continued=a.continued, execution=a.execution,
           bpm_turns=[b.turn for b in readings])
    end
    data = payload(task.artifact)
    for w in data.windows
        expected = [turn_value(jitter, n) for n in w.start:w.start+w.turns-1]
        @assert w.values == expected && w.fields == 0.1 .+ expected
    end
    return (; noise, bpm, receipts, data)
end

function prepare(start, occupied)
    reset_rng_id_counter!(start)
    for id in occupied
        claim_rng_id!(id; consumer=:beam)
    end
    @assert all(id -> _rng_id_held_by(id, :beam), occupied)
    @assert _GLOBAL_RNG_ID_COUNTER[] == start
end

function experiment(start, offsets)
    occupied = start + 1_000_000 .+ offsets
    prepare(start, occupied)
    original = Octopus._particle_tune_effectiveness(CPUThreadsBackend)
    @assert original.passed
    m = original.metrics
    prepare(start, occupied)
    traced = trials()
    @assert traced.passed && traced.ids == m[:streams] && traced.movement == m[:rng_id]
    primary = mktempdir(dir -> artifacts(dir, _unheld_rng_id))
    # A and B are deliberately different. Replay each on the opposite
    # storage with exactly its own original noise and noiseless BPM IDs.
    a, b = primary.file, primary.memory
    swapped = [b.noise, b.bpm, a.noise, a.bpm]
    mirror = mktempdir(dir -> artifacts(dir, _ -> popfirst!(swapped)))
    @assert isempty(swapped)
    return (; start, occupied, stop=_GLOBAL_RNG_ID_COUNTER[], subsets=m[:subsets_checked],
              checked=m[:receipts_checked], native_ids=m[:streams], movement=m[:rng_id],
              tolerance=m[:coordinate_tolerance], max_error=m[:max_coordinate_error],
              traced, primary, mirror)
end

function controls()
    start = typemax(UInt64) - 1_000_000
    reset_rng_id_counter!(start)
    edge = Octopus._particle_tune_effectiveness(CPUThreadsBackend)
    @assert !edge.passed && occursin("no unheld rng_id", edge.message)
    results = map((3,4)) do n
        reset_rng_id_counter!()
        r = trials(n)
        (; reused=n, passed=r.passed, movement=r.movement,
           ids=r.ids, observed=[s.id for s in r.samples[9:2:16]])
    end
    return (; edge=edge.message, results)
end

plain(x::NamedTuple) = Dict(String(k) => plain(v) for (k,v) in pairs(x))
plain(x::Union{Tuple,AbstractVector}) = [plain(v) for v in x]
plain(x::Symbol) = String(x)
plain(x::Unsigned) = Int(x)
plain(x) = x

set_global_rng!(seed=0, method=:philox)
runs = [experiment(0, Int[]), experiment(73, Int[]), experiment(2^32, Int[]),
        experiment(65535, [0,2,5])]
record = (; julia=string(VERSION), threads=Threads.nthreads(), method=global_rng_method(),
           seed=global_rng_seed(), sources=BEFORE, runs, controls=controls())
@assert hashes() == BEFORE
TOML.print(stdout, plain(record); sorted=true)
