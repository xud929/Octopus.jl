# Launch using the same binary and flags as the parent and the test dependencies.
using Octopus, MPICH_jll
@assert pkgdir(Octopus) == pwd()
out = only(ARGS)
@assert all(r-> !isfile(joinpath(out,"mpi$r.tsv")),0:1)
cmd = `$(MPICH_jll.mpiexec()) -n 2 $(Base.julia_cmd()) --project=$(dirname(Base.active_project())) --threads=2 $(joinpath(@__DIR__,"mpi_cost.jl")) $out`
p = run(pipeline(cmd;stdout=stdout,stderr=stderr);wait=false)
r = Octopus._wait_or_kill(p,600)
@show pathof(Octopus) VERSION r
@assert r.ok
