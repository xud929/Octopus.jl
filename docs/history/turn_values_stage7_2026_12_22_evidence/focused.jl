using Octopus,MPI,MPICH_jll
@assert realpath(pkgdir(Octopus))==realpath(pwd())
@show VERSION pathof(Octopus) MPICH_jll.mpiexec().exec
for arg in ARGS
    n = parse(Int,first(split(arg,":")))
    shard = last(split(arg,":"))
    dir = joinpath(ENV["OUT"],arg)
    mkdir(dir)
    child = """f = abspath("test/mpi_seam_check.jl")
    include_string(Main,first(split(read(f,String),"rep = Phase6DRep(")),f)
    try
        g = abspath("test/mpi_program_check.jl")
        script = read(g,String)
        include_string(Main,first(split(script,"let rank = child_rank()"))*"let rank=child_rank(),"*last(split(script,"let rank=child_rank()," )),g)
    catch err
        println(sprint(showerror, err))
        flush(stdout)
        rethrow()
    end
    flush(stdout)"""
    cmd = addenv(`$(MPICH_jll.mpiexec()) -n $n $(Base.julia_cmd()) --project=$(dirname(Base.active_project())) --threads=2 -e $child`,
        "OCTOPUS_MPI_RECEIPT_DIR"=>dir,"OCTOPUS_MPI_CHECK_SHARD"=>shard)
    proc = run(pipeline(cmd;stdout=stdout,stderr=stderr);wait=false)
    result = Octopus._wait_or_kill(proc,600)
    @show arg result
    @assert result.ok
end
