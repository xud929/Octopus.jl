# Run one unchanged repository driver in package mode and retain the raw
# repetitions it leaves in Main, its exact source hash, consumed size/policy
# globals, final coordinate hashes and a deterministic coordinate sample.
# Usage: julia --project=. --threads=4 validation/api_migration_existing_driver.jl
#        profiling/benchmark_track_cpu.jl result/api-existing-ws
# This wrapper reads no environment switches of its own. The included driver's
# header owns them; their string-literal read sites are recorded by derivation.
using Octopus, TOML, SHA
length(ARGS)==2 || error("give repository-relative driver path and evidence directory")
const API_DRIVER_ROOT=dirname(dirname(pathof(Octopus)))
const API_DRIVER_PATH=normpath(joinpath(API_DRIVER_ROOT,ARGS[1]))
startswith(API_DRIVER_PATH,API_DRIVER_ROOT*"/") && isfile(API_DRIVER_PATH) || error("driver must be a file inside the loaded Octopus source tree")
const API_DRIVER_OUT=abspath(ARGS[2])
mkpath(API_DRIVER_OUT)
function api_driver_value(x)
    x===nothing && return "nothing"
    x isa Float32 && return Float64(x)
    x isa Union{Number,AbstractString} && return x
    x isa Symbol && return String(x)
    x isa NamedTuple && return Dict(string(k)=>api_driver_value(v) for (k,v) in pairs(x))
    x isa AbstractDict && return Dict(string(k)=>api_driver_value(v) for (k,v) in x)
    x isa Union{Tuple,AbstractVector} && return [api_driver_value(v) for v in x]
    repr(x;context=:limit=>false)
end
const API_DRIVER_TEXT=read(API_DRIVER_PATH,String)
const API_DRIVER_ENV_NAMES=Set(m.captures[1] for m in eachmatch(r"\"(OCTOPUS_[A-Z0-9_]+)\"",API_DRIVER_TEXT))
const API_DRIVER_INPUT=Dict("driver"=>relpath(API_DRIVER_PATH,API_DRIVER_ROOT),
    "driver_sha256"=>bytes2hex(sha256(API_DRIVER_TEXT)),"wrapper_sha256"=>bytes2hex(sha256(read(@__FILE__))),
    "source"=>pathof(Octopus),"julia"=>string(VERSION),"default_threads"=>Threads.nthreads(:default),
    "interactive_threads"=>Threads.nthreads(:interactive),
    "environment"=>Dict(k=>ENV[k] for k in API_DRIVER_ENV_NAMES if haskey(ENV,k)))
open(io->TOML.print(io,API_DRIVER_INPUT;sorted=true),joinpath(API_DRIVER_OUT,"input.toml"),"w")
include(API_DRIVER_PATH)
api_result=Dict{String,Any}()
for symbol in (:times,:seconds,:allocated,:digests,:lums,:gcs,:cpus,:allocs,:series,
               :N_MACRO,:N_ELE,:N_PRO,:TURNS,:WINDOWS,:REPEATS,:NSLICES,:GRID,:CASE,:BACKEND,
               :BENCH_RANK,:BENCH_RANKS,:BENCH_RESOLVED,:policy,:SS,:WS,:wb,:opt,:cc,:strong,:rad,:ELE,:PRO)
    isdefined(Main,symbol) && (api_result[String(symbol)]=api_driver_value(getfield(Main,symbol)))
end
for symbol in (:beam,:beam_ele,:beam_pro)
    isdefined(Main,symbol) || continue
    b=getfield(Main,symbol)
    b isa Beam || continue
    arrays=map(a->Array(a),coordinate_arrays(b))
    api_result[String(symbol)]=Dict("n_global"=>b.n_global,"local_n"=>length(b.rep),
        "coordinate_sha256"=>[bytes2hex(sha256(reinterpret(UInt8,a))) for a in arrays],
        "sample_indices"=>unique(round.(Int,range(1,length(first(arrays));length=min(64,length(first(arrays)))))),
        "reference"=>repr(b.reference),"params"=>repr(b.params))
    indices=api_result[String(symbol)]["sample_indices"]
    api_result[String(symbol)]["coordinate_sample"]=[a[indices] for a in arrays]
end
open(io->TOML.print(io,api_driver_value(api_result);sorted=true),joinpath(API_DRIVER_OUT,"observations.toml"),"w")
println("API-EXISTING-DRIVER COMPLETE ",relpath(API_DRIVER_PATH,API_DRIVER_ROOT))
