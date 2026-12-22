using Octopus,MPI,MPICH_jll
@assert realpath(pkgdir(Octopus))==realpath(pwd())
@show VERSION pathof(Octopus) MPICH_jll.mpiexec().exec
cmd = `$(MPICH_jll.mpiexec()) -n 2 $(Base.julia_cmd()) --project=$(dirname(Base.active_project())) --threads=2 $(joinpath(@__DIR__,"solver-mpi.jl"))`
p = run(pipeline(cmd;stdout=stdout,stderr=stderr);wait=false)
result = Octopus._wait_or_kill(p,1500)
@show result
@assert result.ok
