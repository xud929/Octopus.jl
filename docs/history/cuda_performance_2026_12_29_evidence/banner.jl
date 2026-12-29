# Run the real parent banner and report writer with synthetic zero-minute
# jobs and the diagnostic flag. Do not launch workers.
using Test
include(joinpath(pwd(),"test","suite_structure.jl"))
include(joinpath(pwd(),"test","parallel_driver.jl"))
src=read("test/runtests.jl",String)
append!(ARGS,["keep_going=true","shard=1/2","shard_report="*tempname()])
include_string(Main,first(split(src,"# The driver first")))
for ex in Meta.parseall(read("test/suite/common.jl",String)).args
    ex isa Expr && ex.head==:(=) && any(k->startswith(string(ex.args[1]),k),("_available_cpus(","_default_workers")) && Core.eval(Main,ex)
end
const CUDA_TESTS_ACTIVE=false
const _SELECTED_FILES=["a.jl","b.jl"]
const _SUITE_MINUTES=Dict(f=>(cuda=0.,cpu=0.) for f in _SELECTED_FILES)
const _SUITE_FILES=_SELECTED_FILES
# Replace I/O dependencies only. Read actual control flow for the two sites.
let body=Meta.parse(src,first(findfirst("function _pw_parent_run()",src)))[1].args[end]
    for x in body.args
        x isa LineNumberNode && continue
        if x isa Expr && x.head==:(=) && x.args[1] in (:t,:nworkers)
            Core.eval(Main,x)
        elseif x isa Expr && x.head===:if && x.args[1]==:(_PARALLEL_ARG === nothing)
            Core.eval(Main,x)
        elseif x isa Expr && x.head===:if && x.args[1]==:(_SHARD_REPORT !== nothing)
            # Replace digest and worker data in the call for this synthetic pair.
            call=only(filter(y->y isa Expr && y.head===:call && y.args[1]===:pw_write_shard_report,x.args[2].args))
            call.args[end-2:end]=Any["D",:(Pair{String,String}[]),:(PWResult[])]
            Core.eval(Main,call)
        end
    end
end
lane=pw_read_shard_report(_SHARD_REPORT).lane
rm(_SHARD_REPORT)
@show lane
@test lane!="full"
