# Run from the checkout root with julia --project=. --threads=4 check.jl.
# Compare the public GPU entry to the original unpermuted kernel path, twice.
include_string(Main, first(split(read(joinpath(@__DIR__,"compare.jl"),String),
                                "println(\"Julia ")))
direct(s::PICPoissonSolver,a,b) = O._cuda_pic_collide!(s,a,b,O._cuda_pic_workspace(s,eltype(a.rep.x)))
direct(s::GaussianPICPoissonSolver,a,b) = O._cuda_gpic_entry!(s,a,b,nothing)
direct(s::SpectralPoissonSolver,a,b) = O._cuda_spectral_collide!(s,a,b)
direct(s::GaussianPoissonSolver,a,b) = O._cuda_gaussian_collide_wavefront!(s,a,b)
function coordinate_error(ordered, reference)
    maximum(zip(ordered,reference)) do (a,b)
        maximum(zip(coordinate_arrays(a.rep),coordinate_arrays(b.rep))) do (x,y)
            xx, yy = Float64.(Array(x)), Float64.(Array(y))
            sqrt(sum(abs2,xx .- yy) / sum(abs2,yy))
        end
    end
end
function check(solver,T,n)
    set_global_rng!(seed=123456789,method=:philox)
    a = (beam(ele,n,T,1),beam(pro,n,T,2))
    b,c = [map(x -> O._strong_strong_contract_beam(x,CUDABackend),a) for _ in 1:2]
    selected = O._order_native_collision(solver,a...,CUDABackend)
    lb = direct(solver,b...)
    lc = direct(solver,c...)
    la = if selected
        collide!(solver,a...,CUDABackend)
    else
        # Exercise the candidate even where the timings kept the direct route.
        O._collide_on_copies(nothing,solver,a...) do x,y
            direct(solver,x,y)
        end
    end
    relative = coordinate_error(a,b)
    rel_lum = abs(la/lb-1)
    @printf("%s %s N=%d selected=%s relative_L2=%.6g direct_repeat=%.6g relative_lum=%.6g direct_repeat=%.6g\n",
            nameof(typeof(solver)),T,n,selected,relative,coordinate_error(c,b),rel_lum,abs(lc/lb-1))
    flush(stdout)
    @assert isfinite(relative) && isfinite(rel_lum)
end
for T in (Float32, Float64)
    sl = LongitudinalSlicing(;method=:normal_quantile,nslices=15,center_position=:centroid)
    kw = (;slicing=sl,longitudinal_kick=true)
    for solver in (GaussianPoissonSolver{T}(;kw...),
                   PICPoissonSolver{T}(;kw...,grid=(128,128)),
                   GaussianPICPoissonSolver{T}(;kw...,grid=(64,64)),
                   SpectralPoissonSolver{T}(;kw...,grid=(64,64),domain_factor=12.0))
        check(solver,T,1_000_000)
        GC.gc()
        CUDA.reclaim()
    end
end
