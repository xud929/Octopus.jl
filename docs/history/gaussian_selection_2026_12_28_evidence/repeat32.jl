# Repeat the case with the largest two-turn Float32 luminosity change.
include_string(Main,first(split(read(joinpath(@__DIR__,"float32-check.jl"),String),"function main()")))
function run_repeats()
    methods = (:standard,:quadrature)
    lumi=Dict(m=>Vector{Float64}[] for m in methods)
    for i in 1:10, m in (isodd(i) ? methods : reverse(methods))
        s=sample(GaussianPICPoissonSolver,CUDAExecutionPolicy(),(;cuda_indexed_wavefront=false),m,true,1e-12)
        println((;i,m,lum=s.lum,s.hash))
        push!(lumi[m],s.lum)
        flush(stdout)
    end
    for a in methods, b in methods
        spread=maximum(maximum(abs,x./y .- 1) for x in lumi[a],y in lumi[b])
        println((;a,b,spread))
    end
end
run_repeats()
