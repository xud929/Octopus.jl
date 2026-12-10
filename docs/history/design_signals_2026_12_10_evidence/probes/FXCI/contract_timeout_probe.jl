# The contract's timeout against a launcher that ignores SIGTERM, at its consumer (`_mpi_pic_contract_launch`, the
# leg's launch): on the base tree (SIGTERM watchdog) it should not return; on FXCI's tree it fails at the bound.
using Octopus
stubborn = `sh -c "trap '' TERM; sleep 600"`
c = StrongStrongPICMultiProcessConsistencyContract(n_particles=256, turns=1, ranks=(1,), mpiexec=stubborn, timeout=3.0, cuda=false)
println("tree: ", pkgdir(Octopus)); flush(stdout)
t = time()
@async while true
    sleep(5)
    kids = [l for l in readlines(`ps -eo pid=,ppid=,stat=,args=`) if (f = split(l); length(f) >= 3 && (f[2] == string(getpid()) || occursin("sleep 600", l)) && !occursin("zsh", l))]
    println("  ", round(time() - t; digits=1), " s: this process's children and any sleep 600: ", [first(k, 160) for k in kids])
    flush(stdout)
end
ok, output = Octopus._mpi_pic_contract_launch(c, 1, joinpath(mktempdir(), "out.h5"))
println("the leg's launch returned after ", round(time() - t; digits=1), " s: ok = ", ok, "; output tail: ", last(output, 200))
