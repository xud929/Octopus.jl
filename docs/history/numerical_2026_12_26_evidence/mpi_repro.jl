# Launch the actual two-rank case on the pushed source under the runner's
# four-CPU layout. Reproduce the recorded prior consumption separately.
using Octopus, MPICH_jll
root=realpath(pkgdir(Octopus))
@assert root == realpath(pwd())
@assert Int(ccall(:uv_available_parallelism,Cuint,())) == 4
@assert Threads.nthreads() == 4 && !Octopus.CUDA.functional()
println("Julia=",VERSION," CPUs=4 threads=",Threads.nthreads()," CUDA=",Octopus.CUDA.functional(),
        " source=",pathof(Octopus)," bounds=",Base.JLOptions().check_bounds)
dir = abspath(only(ARGS))
mkdir(dir)
cmd=addenv(`$(MPICH_jll.mpiexec()) -n 2 $(Base.julia_cmd()) --startup-file=no --threads=2 $(joinpath(root,"test","mpi_seam_check.jl"))`,
           "JULIA_LOAD_PATH"=>join(Base.LOAD_PATH,":"),"JULIA_PROJECT"=>Base.active_project(),
           "OCTOPUS_MPI_CHECK_SHARD"=>"balanced","OCTOPUS_MPI_RECEIPT_DIR"=>dir)
println("case=2 ranks balanced threads=2")
flush(stdout)
p=run(cmd;wait=false)
w=Octopus._wait_or_kill(p,1800)
println("seconds=",w.seconds," ok=",w.ok," timed_out=",w.timed_out)
for i=0:1
    f=joinpath(dir,"rank_$i.txt")
    isfile(f) && println("rank=",i," lines=",countlines(f))
end
@assert w.ok && all(i->isfile(joinpath(dir,"rank_$i.txt")),0:1)
