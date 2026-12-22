# julia --project=. --threads=4 coherence.jl
# Cross-power and complex coherence of full periods. Six standard
# deviations on each mean power and normalized cross-power. Coherence
# additionally divides by measured powers, bounded by triangle inequality.
using Octopus, FFTW, Statistics
function trial(law)
    N = 32768
    rho(f) = f <= 1/8 ? 1.0 : f <= 1/4 ? 0.6im : f <= 3/8 ? 0.0 : -0.5
    S(f) = [1 2rho(f); 2conj(rho(f)) 4]
    t = spectral_turn_table("band"=>S,(1.,3.),(0.,.5);turns=N,seed=200,rng_id=901,
                            lanes=(5,9),amplitudes=law)
    a,b = map(j -> rfft(t.source.values[:,j]) ./ (sqrt(N)*(j==1 ? 1 : 3)),1:2)
    for g in 1:4
        bins = ((g-1)*N÷8+1):min(g*N÷8,N÷2-1)
        m = length(bins)
        x,y = map(v -> v[bins .+ 1],(a,b))
        target = rho(first(bins)/N)
        uv = mean(x .* conj.(y))
        u,v = mean(abs2,x), mean(abs2,y)
        z = uv/sqrt(u*v)
        limit = 6/sqrt(m)
        bound = (1+abs(target))*limit/(1-limit)
        println(join((law,g,m,u,v,real(uv),imag(uv),real(z),imag(z),real(target),imag(target),
                      limit,bound,t.source.digest),'\t'))
        @assert max(abs(1-u),abs(1-v),abs(uv-target)) < limit
        @assert abs(z-target) < bound
        g == 2 && @assert abs(conj(z)-target) > bound
    end
end
println("model\tband\tbins\tP1\tP2\tcross_re\tcross_im\tcoherence_re\tcoherence_im\ttarget_re\ttarget_im\tmean_bound\tcoherence_bound\tsha256")
for law in (:fixed,:rayleigh)
    trial(law)
end
