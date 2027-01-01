# Reuse the archived draw recorder and both storage readers. Adapt only the
# observation points moved by grouping the constructors. Run from the root.
using Octopus, SHA, TOML
using Octopus: _TUNE_FIXTURE_NOMINAL, _tune_fixture_phase, _fixture_streams,
               _ARTIFACT_STREAM_BUILDERS
probe = abspath("docs/history/deploy_streams_2026_12_30_evidence/probe.jl")
witness = read("validation/reference/fixture_streams.toml")
@assert bytes2hex(sha256(witness)) == "8549aa996cd8cfb7e8f7838c34dacd89d08971c5364f2d53c48ea59c1375fdc2"
reference = TOML.parse(String(witness))
@assert bytes2hex(sha256(read(probe))) == reference["sources"][relpath(probe)]
source = read("src/contracts/Contracts.jl", String)
trial = only(eachmatch(r"(?ms)^function _tune_trial_builders\(\).*?^end$", source))
Base.include_string(Main, replace(trial.match, "_tune_trial_builders()" => "metered(TuneHistogram)"))

# The old recorder supplies a local histogram adapter and an optional
# four-id permutation for the opposite-storage control.
code = replace(read(probe, String),
    "    spec_transform = identity" => """
    spec_transform = identity
    trials = nothing
    _tune_trial_builders = () -> metered(TuneHistogram)""",
    "function artifacts(dir, _unheld_rng_id)" => """
function artifacts(dir, _unheld_rng_id)
    jitter, bpm, mem_jitter, mem_bpm = if _unheld_rng_id === Octopus._unheld_rng_id
        _fixture_streams(_ARTIFACT_STREAM_BUILDERS)
    else
        map(build -> build(_unheld_rng_id(nothing)), _ARTIFACT_STREAM_BUILDERS)
    end""",
    "occursin(\"no unheld rng_id\", edge.message)" => "occursin(\"exceeds typemax(UInt64)\", edge.message)",
    "TOML.print(stdout, plain(record); sorted=true)" => "nothing")
Base.include_string(Main, code, probe)
current = plain(record)
@assert Set(keys(current)) == Set(keys(reference))
for key in ("julia", "threads", "method", "seed", "runs")
    @assert isequal(current[key], reference[key])
end
@assert current["controls"]["results"] == reference["controls"]["results"]
@assert Set(keys(current["sources"])) == Set(keys(reference["sources"]))
changed = filter(k -> current["sources"][k] != reference["sources"][k], collect(keys(reference["sources"])))
@assert changed == ["src/contracts/Contracts.jl"]
println("Exact runs: ", length(runs), ", reuse controls: ", length(record.controls.results))
println("Changed source: ", only(changed), " ", BEFORE[only(changed)])
println("Boundary refusal: ", record.controls.edge)

# Reach UInt64 maximum through the real file, memory and save paths. Keep
# the UInt64 values in memory as the old TOML writer narrows ids to Int.
M = typemax(UInt64)
top = experiment(M - 1_000_008, [0, 2, 7])
@assert top.start == top.stop == M - 1_000_008
@assert top.native_ids === (M-7, M-5)
for (direct, memory, saved, noise, bpm) in
        ((top.primary.file, top.mirror.memory, top.mirror.saved, M-4, M-3),
         (top.mirror.file, top.primary.memory, top.primary.saved, M-2, M))
    @assert (direct.noise, direct.bpm) === (memory.noise, memory.bpm) === (noise, bpm)
    @assert direct.data == memory.data == saved
    @assert all(w -> w.source.rng_id === noise, saved.windows)
    @assert saved.bpm_id === bpm
    println("Recorded noise ", noise, ", BPM ", bpm, ", windows ", length(saved.windows))
end
println("Recorded trials ", string.(top.native_ids), ", receipts ", top.checked)
