# Run one unchanged repository driver in package mode and retain the raw
# repetitions it leaves in Main, its exact source hash, consumed size/policy
# globals, final coordinate hashes and a deterministic coordinate sample.
# Usage: julia --project=. --threads=4 validation/api_migration_existing_driver.jl
#        profiling/benchmark_track_cpu.jl result/api-existing-ws
# This wrapper reads no environment switches of its own. The included driver's
# header owns them; their string-literal read sites are recorded by derivation.
#
# API migration stage 7 (ruling 52, stage-0 review lead R2-1): the recorded symbols are DERIVED from the
# driver's text: every `const` declaration, read from the PARSED text (7D, the stage-7 review's lead U4-1:
# a tuple declaration `const A, B = ...` yields every name, a `const` inside a top-level `if` block is seen,
# a `::T` annotation is stripped), every column-0 global assignment `NAME = ...`, plus the one hand-list of
# result bindings the drivers leave in Main (API_RESULT_BINDINGS). A `const` is recorded whatever its value
# holds: plain data by value, a composite object (the resolved execution policy, for one) by its `repr`, as
# stage 0's hand list recorded `BENCH_RESOLVED`; a column-0 global is recorded when it is plain data and
# listed under `skipped_globals` otherwise. Two tripwires: the regex derivation of the `const` names (blind
# to the tuple form by construction) must be contained in the parser's, and every parsed `const` defined
# after the include must be in the record, so a dropped `const` fails instead of leaving no trace. Every
# OCTOPUS_* switch the driver reads is recorded with the value it resolved to, `default:<literal>` where the
# environment did not set it (`switches`); the former `environment` table (variables present in ENV) is
# kept for the earlier records' readers.
#
# API cleanup (plan step 2, owner decision 6, 2026-12-05): the `Beam` property `params` is removed and
# refused by name, so a beam's `params` entry is `repr(Octopus._beam_scalars(b))`, the BeamParams view the
# removed property returned (the same value, the same key). This live copy runs on the current tree; an
# archive tree's arm is regenerated with the copy recorded beside its record (the stage-0 evidence keeps
# the drivers by hash, docs/history/audit_api_migration_stage0_2026_12_01_evidence/drivers/).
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
# Derived from the text by regex: `const NAME =` anywhere at a line's start (indentation allowed; blind to the
# tuple form `const A, B = ...`, which is why it is the tripwire's lower bound and not the derivation), and
# column-0 global assignments `NAME = value` (a loop variable or a function definition `f(x) = ...` does not match).
api_driver_const_names_textual(text)=Symbol[Symbol(m.captures[1]) for m in eachmatch(r"^\s*const\s+([A-Za-z_][A-Za-z0-9_]*)\s*="m,text)]
api_driver_global_names(text)=Symbol[Symbol(m.captures[1]) for m in eachmatch(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)"m,text)]
# The derivation: the parser's `const` expressions at the top level and inside top-level `if`/`begin` blocks
# (a `const` is global by construction), every name of a tuple left-hand side, a `::T` annotation stripped.
api_driver_lhs_names!(names,lhs::Symbol)=push!(names,lhs)
function api_driver_lhs_names!(names,lhs::Expr)
    if lhs.head===:tuple
        foreach(a->api_driver_lhs_names!(names,a),lhs.args)
    elseif lhs.head===:(::)
        api_driver_lhs_names!(names,lhs.args[1])
    end
    names
end
function api_driver_collect_consts!(names,ex)
    ex isa Expr || return names
    if ex.head===:const
        inner=ex.args[1]
        inner isa Expr && inner.head===:(=) && api_driver_lhs_names!(names,inner.args[1])
    elseif ex.head in (:toplevel,:block,:if,:elseif)
        foreach(a->api_driver_collect_consts!(names,a),ex.args)
    end
    names
end
api_driver_const_names(text)=unique(api_driver_collect_consts!(Symbol[],Meta.parseall(text)))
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
# The recorded symbols: the derived `const` names (the parser's), the derived column-0 global names and the
# result bindings that are defined after the include and are not the beams recorded below (a Beam's repr is
# not its record) nor functions, modules or types.
const API_CONST_NAMES=api_driver_const_names(API_DRIVER_TEXT)
const API_GLOBAL_NAMES=setdiff(unique(vcat(api_driver_global_names(API_DRIVER_TEXT),collect(API_RESULT_BINDINGS))),API_CONST_NAMES)
# Plain data is recorded by value: numbers, strings, symbols, nothing, tuples, named tuples, vectors and dicts
# of plain data, and an execution policy (its repr is its parameters). A `const` whose value is a composite
# object (the resolved execution policy `BENCH_RESOLVED` of the collide driver, for one) is recorded by its
# `repr`, as stage 0's hand list recorded it, and listed under `repr_consts`. A column-0 GLOBAL holding a
# composite object (a task, an element spec, a line) is not recorded: its repr carries a Dict's order or the
# object's internals, which differ between two trees by construction; it is listed under `skipped_globals`
# with its type, never silently.
api_plain(x)=x===nothing || x isa Union{Number,AbstractString,Symbol} ||
    (x isa Union{Tuple,AbstractVector} && all(api_plain,x)) || (x isa NamedTuple && all(api_plain,values(x))) ||
    (x isa AbstractDict && all(api_plain,values(x))) || x isa Octopus.AbstractExecutionPolicy
api_not_data(x)=x isa Beam || x isa Function || x isa Module || x isa Type
api_recordable(x)=api_plain(x) && !(x isa Beam)
skipped_globals=String[]
repr_consts=String[]
for symbol in API_CONST_NAMES
    isdefined(Main,symbol) || continue
    value=getfield(Main,symbol)
    api_not_data(value) && continue
    api_result[String(symbol)]=api_driver_value(value)
    api_plain(value) || push!(repr_consts,String(symbol))
end
for symbol in API_GLOBAL_NAMES
    isdefined(Main,symbol) || continue
    value=getfield(Main,symbol)
    if api_recordable(value)
        api_result[String(symbol)]=api_driver_value(value)
    elseif !api_not_data(value)
        push!(skipped_globals,"$(symbol)::$(typeof(value).name.name)")
    end
end
api_result["skipped_globals"]=sort(skipped_globals)
api_result["repr_consts"]=sort(repr_consts)
for symbol in (:beam,:beam_ele,:beam_pro)
    isdefined(Main,symbol) || continue
    b=getfield(Main,symbol)
    b isa Beam || continue
    arrays=map(a->Array(a),coordinate_arrays(b))
    api_result[String(symbol)]=Dict("n_global"=>b.n_global,"local_n"=>length(b.rep),
        "coordinate_sha256"=>[bytes2hex(sha256(reinterpret(UInt8,a))) for a in arrays],
        "sample_indices"=>unique(round.(Int,range(1,length(first(arrays));length=min(64,length(first(arrays)))))),
        "reference"=>repr(b.reference),"params"=>repr(Octopus._beam_scalars(b)))
    indices=api_result[String(symbol)]["sample_indices"]
    api_result[String(symbol)]["coordinate_sample"]=[a[indices] for a in arrays]
end
# The tripwires (R2-1; 7D): the regex's `const` names are contained in the parser's (the parser sees every
# form the regex sees, and the tuple form besides), and every parsed `const` that is defined in Main and is
# data is in the record.
let parsed=API_CONST_NAMES, textual=api_driver_const_names_textual(API_DRIVER_TEXT)
    unseen=setdiff(textual,parsed)
    isempty(unseen) || error("api_migration_existing_driver: the parser's derivation misses const declarations the text shows $(unseen)")
    expected=[String(s) for s in parsed if isdefined(Main,s) && !api_not_data(getfield(Main,s))]
    missing=[s for s in expected if !haskey(api_result,s)]
    isempty(missing) || error("api_migration_existing_driver: the recorded symbols miss the driver's const declarations $(missing); the derivation dropped a name")
    api_result["recorded_consts"]=sort(expected)
    api_result["recorded_globals"]=sort([String(s) for s in api_driver_global_names(API_DRIVER_TEXT) if haskey(api_result,String(s))])
end
open(io->TOML.print(io,api_driver_value(api_result);sorted=true),joinpath(API_DRIVER_OUT,"observations.toml"),"w")
println("API-EXISTING-DRIVER COMPLETE ",relpath(API_DRIVER_PATH,API_DRIVER_ROOT))
