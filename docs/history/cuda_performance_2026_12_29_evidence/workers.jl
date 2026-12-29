# Evaluate the driver's own parser and decisions without starting the suite.
using Test
include(joinpath(pwd(),"test","suite_structure.jl"))
include(joinpath(pwd(),"test","parallel_driver.jl"))
src = read("test/runtests.jl",String)
include_string(Main,first(split(src,"# The driver first")))
for ex in Meta.parseall(read("test/suite/common.jl",String)).args
    ex isa Expr && ex.head == :(=) && any(k -> startswith(string(ex.args[1]),k),("_available_cpus(","_default_workers")) && Core.eval(Main,ex)
end
m = pw_read_minutes("test/suite_minutes.tsv")
files = pw_suite_files("test/suite/common.jl")
body = Meta.parse(src,first(findfirst("function _pw_parent_run()",src)))[1].args[end]
nworkers=0
@testset "driver" for cuda in (false,true)
    global CUDA_TESTS_ACTIVE=cuda; global _SELECTED_FILES=files; global _SUITE_MINUTES=m
    # Run the parent up to creation of the temporary worker directory.
    for x in body.args
        x isa LineNumberNode && continue
        x isa Expr && x.head == :(=) && x.args[1] === :run_dir && break
        Core.eval(Main,x)
    end
    t=_default_workers_terms(files,m;cuda)
    println((;cuda,cpu=Sys.CPU_THREADS,available=_available_cpus(),threads=Threads.nthreads(),option=_PARALLEL,t,nworkers))
    @test t.threads == _available_cpus() ÷ (2Threads.nthreads())
    @test nworkers == (_PARALLEL isa Int ? _PARALLEL : max(min(t.threads,t.memory,t.critical),1))
end
