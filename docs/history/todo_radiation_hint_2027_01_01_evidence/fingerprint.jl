using Octopus
println((VERSION, Threads.nthreads(), Sys.CPU_NAME))
function probe(f)
    err = try f(); nothing catch e; e end
    @assert err isa ArgumentError
    println(sprint(showerror,err))
end
d = (4.,8.,16.)
s = (1e160,1e-200,3.)
b = (0.25,2.,3.)
t = (1e-3,2e-3,3e-3)
for (sigma,beta) in ((s,s), (t,b), ((-1.,-2.,-3.),b), (nothing,b), (collect(s),collect(s)),
                     ((1e160,1e-200,0.),(1e100,1e-300,2.)))
    probe(() -> ElementSpec{:lumped_radiation}(; damping_turns=d, beta, sigma, is_excitation=true))
end
probe(() -> LumpedRadSpec(; damping_turns=d, beta=s, sigma=s))
probe(() -> ElementSpec{:thin_rf_cavity}(; beta0=0.8))
probe(() -> ElementSpec{:gaussian_strong_beam}(; mean=(1.,2.,3.,4.,5.,6.)))
for emit in (nothing, (4e-6,2e-6,3e-6))
    op=compile_runtime(LumpedRadSpec(; damping_turns=d, beta=b, emit, rng_id=4242))
    println((op.is_excitation, op.damping, op.excitation, op.rng_id))
end
