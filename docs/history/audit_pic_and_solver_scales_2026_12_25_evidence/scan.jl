using Octopus, Random
const O = Octopus
function sweep(T, n)
    rng = Xoshiro(7711)
    count = old = new = 0
    worst = ratio = relative = 0.
    for q in (0, 0.125)
        s = PICPoissonSolver{T}(;grid=(n,n),green_type=:lattice,grid_quantize=q)
        for _ in 1:2000
            # Independently positioned intervals spanning zero, with widths
            # between 0.5 and 2.5 times the nominal beam width.
            x = T(10.0^rand(rng,-12:8))
            y = T(x / (1 + 20rand(rng)))
            interval(d) = (lo=d*(rand(rng,T)-1), hi=d*(T(0.5)+rand(rng,T)))
            a,b,c,d = interval(x),interval(y),interval(x),interval(y)
            grids = O._pic_interaction_grids(s, a..., b..., c..., d...)
            for (u,v) in (grids,O._pic_green_cache_grids(s,T,grids...))
                for (s0,f0,h) in ((u.x0,v.x0,u.width/(n-1)), (u.y0,v.y0,u.height/(n-1)))
                    f = (f0-s0)/h
                    delta = abs(f-round(f))
                    tol = O._pic_lattice_alignment_tol(f0,s0,h,f)
                    count += 1
                    old += delta > 1.e-6
                    new += delta > tol
                    worst = max(worst,Float64(delta))
                    ratio = max(ratio,Float64(delta/tol))
                    relative = max(relative,Float64(delta/(eps(T)*max(1,abs(s0/h),abs(f0/h),abs(f)))))
                end
            end
        end
    end
    println((;T,n,count,old,new,worst,ratio,relative))
end
for T in (Float32,Float64), n in (16,32,64,128,256,512,1024,2048)
    sweep(T,n)
end
