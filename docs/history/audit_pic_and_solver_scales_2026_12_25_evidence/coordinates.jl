# Run this file from the project root under both revisions. The expected
# exception on the earlier tree is part of its fingerprint.
using Octopus, SHA

function beams(T)
    set_global_rng!(seed=77, method=:philox)
    beta = (0.55, 0.056, 12.7)
    emit = (106.e-6, 9.5e-6, 7.e-3).^2 ./ beta
    mk(i, r) = Beam(400, CPUThreadsBackend, T; beta, emit, rng_id=i, cutoff=5.,
                     reference=r, npart=1.e11)
    return mk(1, ReferenceParticle(; charge=-1, mc2=EMASS_EV, E0=10.e9)),
           mk(2, ReferenceParticle(:proton; E0=275.e9))
end

for gt in (:lattice, :integrated), cache in (true, false),
    (T,S) in ((Float32,Float32), (Float64,Float32), (Float64,Float64))
    b = beams(T)
    solver = PICPoissonSolver{S}(; slicing=LongitudinalSlicing(nslices=3),
        grid=(32,32), green_type=gt, green_cache=cache)
    out = try
        lum = collide!(solver, b..., CPUThreadsBackend)
        bytes = reduce(vcat, [reinterpret(UInt8, x) for q in b for x in coordinate_arrays(q)])
        (lum, bytes2hex(sha256(bytes)))
    catch err
        err isa ArgumentError && occursin("green_type=:lattice requires", err.msg) || rethrow()
        sprint(showerror, err)
    end
    println("PIC ", (gt,cache,T,S), " ", out)
end
