# Julia --project=. -t4 device.jl. Same seeded arguments as RV4 and H,
# evaluated in the production upper-half-plane broadcast.
using Octopus, Random, Printf
const O = Octopus
const CU = O.CUDA
const RV = joinpath(pwd(),"docs/history/faces_offset_horner_2026_12_13_evidence/RV4/probes")
let src = read(joinpath(RV, "rv4_w_bitwise.jl"),String)
    include_string(Main,src[first(findfirst("ulpstep(v,",src)):first(findfirst("function compare(",src))-1])
end
function wref(x,y,p)
    setprecision(BigFloat, p) do
        O.faddeeva_w(Complex{BigFloat}(x,y))
    end
end
function inspect(label,pts)
    host = [O.faddeeva_w_upper_reim(p...) for p in pts]
    dev = Array(O.faddeeva_w_upper_reim.(CU.CuArray(first.(pts)), CU.CuArray(last.(pts))))
    distance = [abs(complex(a...)-complex(b...))/abs(complex(a...))/eps() for (a,b) in zip(host,dev)]
    k = argmax(distance)
    rows = unique([k; 1:max(1,length(pts)÷1000):length(pts)])
    he=de=verify=0.
    for j in rows
        ref = wref(pts[j]...,256)
        err(v) = Float64(abs(Complex{BigFloat}(v...)-ref)/abs(ref)/eps())
        h, d = err(host[j]), err(dev[j])
        he, de = max(h, he), max(d, de)
        if j == k
            verify = Float64(abs(ref-wref(pts[j]...,512))/abs(ref))
            @assert verify < 1e-60
            println(label," n=",length(pts)," arg=",pts[j]," host=",host[j]," device=",dev[j],
              " worst_gap_eps=",distance[j]," at_worst_eps=",(h,d)," refine=",verify)
        end
    end
    println(label," sampled=",length(rows)," host_device_maxeps=",(he,de))
end
println("device ",CU.name(CU.device())," Julia ",VERSION)
g = grids()
inspect("beam",g["beam"])
inspect("ring",g["ring"])
inspect("decimal",[(1.19732,0.0264068)])
inspect("H8",[(r*cos(t),r*sin(t)) for r in (prevfloat(1.,2),prevfloat(1.),1.,nextfloat(1.),nextfloat(1.,2)) for t in range(0,pi;length=4000)])
