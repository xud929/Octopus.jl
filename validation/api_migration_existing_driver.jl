# Run one unchanged repository driver in package mode and retain the raw
# repetitions it leaves in Main, its exact source hash, consumed size/policy
# globals, final coordinate hashes and a deterministic coordinate sample.
# Usage: julia --project=. --threads=4 validation/api_migration_existing_driver.jl
#        profiling/benchmark_track_cpu.jl result/api-existing-ws
# This wrapper reads no environment switches of its own. The included driver's
# header owns them; their string-literal read sites are recorded by derivation.
#
# API migration stage 7 (ruling 52, stage-0 review lead R2-1): the recorded symbols are DERIVED from the
# driver's text, every `const NAME = ...` and every column-0 global assignment `NAME = ...` it holds, plus
# the one hand-list of result bindings the drivers leave in Main (API_RESULT_BINDINGS); a tripwire
# re-derives the `const` names through the parser and refuses a recorded set that misses one, so a dropped
# `const` fails instead of leaving no trace. Every OCTOPUS_* switch the driver reads is recorded with the
# value it resolved to, `default:<literal>` where the environment did not set it (`switches`); the former
# `environment` table (variables present in ENV) is kept for the earlier records' readers.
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
# The result bindings a driver leaves in Main without `const` (the one hand-list; everything else is derived).
const API_RESULT_BINDINGS=(:times,:seconds,:allocated,:digests,:lums,:gcs,:cpus,:allocs,:series)
# Derived from the text: `const NAME =` anywhere at a line's start (indentation allowed), and column-0
# global assignments `NAME = value` (a loop variable or a function definition `f(x) = ...` does not match).
api_driver_const_names(text)=Symbol[Symbol(m.captures[1]) for m in eachmatch(r"^\s*const\s+([A-Za-z_][A-Za-z0-9_]*)\s*="m,text)]
api_driver_global_names(text)=Symbol[Symbol(m.captures[1]) for m in eachmatch(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)"m,text)]
# The tripwire's independent derivation: the parser's top-level `const` expressions.
function api_driver_parsed_const_names(text)
    names=Symbol[]
    ex=Meta.parseall(text)
    for e in ex.args
        e isa Expr && e.head===:const || continue
        inner=e.args[1]
        if inner isa Expr && inner.head===:(=) && inner.args[1] isa Symbol
            push!(names,inner.args[1])
        end
    end
    names
end
# Every switch read site with its default text: get(ENV, "OCTOPUS_X", <default>) and env_int/env_bool("OCTOPUS_X", <default>).
function api_driver_switches(text)
    found=Dict{String,String}()
    for m in eachmatch(r"\"(OCTOPUS_[A-Z0-9_]+)\"\s*,\s*([^()]*?(?:\([^()]*\))?[^()]*?)\)",text)
        found[m.captures[1]]=get(found,m.captures[1],strip(m.captures[2]))
    end
    for name in API_DRIVER_ENV_NAMES
        haskey(found,name) || (found[name]="<no default literal at the read site>")
    end
    Dict(name=>haskey(ENV,name) ? ENV[name] : "default:"*default for (name,default) in found)
end
const API_DRIVER_INPUT=Dict("driver"=>relpath(API_DRIVER_PATH,API_DRIVER_ROOT),
    "driver_sha256"=>bytes2hex(sha256(API_DRIVER_TEXT)),"wrapper_sha256"=>bytes2hex(sha256(read(@__FILE__))),
    "source"=>pathof(Octopus),"julia"=>string(VERSION),"default_threads"=>Threads.nthreads(:default),
    "interactive_threads"=>Threads.nthreads(:interactive),
    "environment"=>Dict(k=>ENV[k] for k in API_DRIVER_ENV_NAMES if haskey(ENV,k)),
    "switches"=>api_driver_switches(API_DRIVER_TEXT))
open(io->TOML.print(io,API_DRIVER_INPUT;sorted=true),joinpath(API_DRIVER_OUT,"input.toml"),"w")
include(API_DRIVER_PATH)
api_result=Dict{String,Any}()
# The recorded symbols: the derived `const` and global names that are defined after the include and are not
# the beams recorded below (a Beam's repr is not its record) nor functions or modules, plus the result bindings.
const API_DERIVED_NAMES=unique(vcat(api_driver_const_names(API_DRIVER_TEXT),api_driver_global_names(API_DRIVER_TEXT)))
# Plain data is recorded: numbers, strings, symbols, nothing, tuples, named tuples, vectors and dicts of
# plain data, and an execution policy (its repr is its parameters). A composite object (a task, an element
# spec, a line) is not: its repr carries a Dict's order or the object's internals, which differ between two
# trees by construction; such a global is listed under `skipped_globals` with its type, never silently.
api_plain(x)=x===nothing || x isa Union{Number,AbstractString,Symbol} ||
    (x isa Union{Tuple,AbstractVector} && all(api_plain,x)) || (x isa NamedTuple && all(api_plain,values(x))) ||
    (x isa AbstractDict && all(api_plain,values(x))) || x isa Octopus.AbstractExecutionPolicy
api_recordable(x)=api_plain(x) && !(x isa Beam)
skipped_globals=String[]
for symbol in unique(vcat(API_DERIVED_NAMES,collect(API_RESULT_BINDINGS)))
    isdefined(Main,symbol) || continue
    value=getfield(Main,symbol)
    if api_recordable(value)
        api_result[String(symbol)]=api_driver_value(value)
    elseif !(value isa Beam || value isa Function || value isa Module || value isa Type)
        push!(skipped_globals,"$(symbol)::$(typeof(value).name.name)")
    end
end
api_result["skipped_globals"]=sort(skipped_globals)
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
# The tripwire (R2-1): every `const` the parser finds that is defined in Main and recordable is recorded.
let parsed=api_driver_parsed_const_names(API_DRIVER_TEXT)
    expected=[String(s) for s in parsed if isdefined(Main,s) && api_recordable(getfield(Main,s))]
    missing=[s for s in expected if !haskey(api_result,s)]
    isempty(missing) || error("api_migration_existing_driver: the recorded symbols miss the driver's const declarations $(missing); the derivation dropped a switch")
    api_result["recorded_consts"]=sort(expected)
    api_result["recorded_globals"]=sort([String(s) for s in api_driver_global_names(API_DRIVER_TEXT) if haskey(api_result,String(s))])
end
open(io->TOML.print(io,api_driver_value(api_result);sorted=true),joinpath(API_DRIVER_OUT,"observations.toml"),"w")
println("API-EXISTING-DRIVER COMPLETE ",relpath(API_DRIVER_PATH,API_DRIVER_ROOT))
