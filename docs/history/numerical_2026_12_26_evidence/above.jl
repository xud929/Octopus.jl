using Octopus
const O = Octopus
for T in (Float32, Float64)
    g = O._cross_backend_in_precision(BeamLine("G", DriftSpec(L=0.1), DriftSpec(L=0.2); x_pitch=1e-3), T)
    function inject(series)
        x = deepcopy(series)
        x[4].pz[1] += 4096 * eps(maximum(abs, x[4].pz))
        x
    end
    r = O._rounding_read("pitch", g, T; turns=4, cuda_series=inject)
    println(T, " named ",r.named)
    println(T, " violations ",r.violations)
end
