# Device bytes one slicing of a beam leaves behind while the collector is off, per particle. Base and repaired tree.
using Octopus; import CUDA
const N, NS = 100_000, 15
println("# ", pathof(Octopus))
beam = Beam(N, CUDAExecutionPolicy(), Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7),
            cutoff=5.0, rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
for method in (:normal_quantile, :equal_area, :equal_width, :equal_count), T in (Float32, Float64)
    rep = T === Float64 ? beam.rep : Phase6DRep(map(a -> T.(a), coordinate_arrays(beam))...)
    sl = LongitudinalSlicing(nslices=NS, method=method)
    Octopus._cuda_longitudinal_slices(rep, sl); CUDA.synchronize(); GC.gc(); CUDA.reclaim()
    GC.enable(false)
    a = CUDA.used_memory(); s = Octopus._cuda_longitudinal_slices(rep, sl); CUDA.synchronize(); b = CUDA.used_memory()
    GC.enable(true)
    println("scratch\t", method, "\t", T, "\tbytes per particle left ", (b - a) / N, "\tof which the lists ", sum(sizeof, s.indices) / N)
end
