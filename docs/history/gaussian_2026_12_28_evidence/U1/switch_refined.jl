# Dense switching comparison. julia --project=. -t1 switch_refined.jl
# Screen with compensated summation and Newton-refined GL96. The validation
# script's original Float64 rule is tested in the same sweep to expose its
# floor when enlarged to R=16. Confirm the compensated screen's winners
# against independent log(t/v) curves before comparing alternatives.
# The candidates and references are fed identical rounded (s1,s2,x,y).
using Octopus, Printf
include(joinpath(pkgdir(Octopus),"validation","near_round_gaussian_transition.jl"))
include("gaussian_ref.jl")
include("gaussian_gl.jl")
include("screen.jl")
const O = Octopus

function arms(s1::T,s2::T,x::T,y::T) where T
    v = (s1*s1+s2*s2)/2
    e = (s1*s1-s2*s2)/(2v)
    ss = O._near_round_series_response(one(T),v,e,x,y)
    kx,ky = O._elliptic_gaussian_kick_principal(s1,s2,x,y)
    h1,h2 = if O._use_elliptic_near_axis(s1,s2,x,y,e)
        O._elliptic_gaussian_near_axis_response(one(T),s1,s2,x,y)[3:4]
    else
        expterm = exp(-(x*x/(s1*s1)+y*y/(s2*s2))/2)
        O._elliptic_gaussian_hessian_diagonal(one(T),s1,s2,x,y,kx,ky,expterm)
    end
    standard = O._gaussian_beambeam_kick_response(one(T),s1,s2,x,y)
    ss[1:4], (kx,ky,h1,h2), standard
end

function screen!(data,s1,s2,x,y,v)
    ref = screen_reference(s1,s2,x,y)
    scale = hypot(ref[1],ref[2])
    legacy = _transition_reference(s1,s2,x,y)
    for (j,a) in enumerate(arms(s1,s2,x,y))
        dk = hypot(a[1]-ref[1],a[2]-ref[2])
        dp = hypot(a[3]-ref[3],a[4]-ref[4])
        old = hypot(legacy[1]-a[1],legacy[2]-a[2])/scale
        for (k,d) in enumerate((dk/scale,dk*sqrt(v),dp*v,old))
            if d>data[k,j][1]
                data[k,j] = (d,x,y)
            end
        end
    end
end

function scan(::Type{T}) where T
    lo,hi = O._near_round_eta_bounds(zero(T))
    etas = T[lo/2,lo, (lo+hi)/2, .85hi,.95hi,hi,1.05hi,1.1hi,1.2hi,
             1.5hi,2hi,2.5hi,3hi,4hi,.0003,.00035,.0004,.0005,.0007,.00075,.001,.0011,.0012,.0013,.0014,.0015,.002,.005,
             .01,.05,.06,.07,.08,.09,.1,.19999,.2,.20001,.5,.8]
    radii = unique!(vcat(T[1e-6,1e-4,.01,.99999,1,1.00001,2.99999,3,3.00001,6,8,12,16],
                        sqrt.(2 .* collect(range(T(1/64),T(8),length=513))),
                        T.(10 .^ range(-3.,-.5,length=129))))
    angles = range(zero(T),T(pi/2),length=65)
    directions = [(cos(t),sin(t)) for t in angles]
    push!(directions,(zero(T),one(T)))
    count = 0
    legacygap = 0.
    worst = worsttrue = maxdiff = 0.
    for e in sort!(unique!(etas))
        s1,s2 = sqrt(one(T)+e),sqrt(one(T)-e)
        v = (Float64(s1)^2+Float64(s2)^2)/2
        data = fill((-1.,zero(T),zero(T)),4,3)
        for (c,s) in directions
            for r in radii
                screen!(data,s1,s2,r*c,r*s,v)
                count += 1
            end
            # Elliptic radial switch and both arguments of w on |z|=1.
            edge = (eps(T)/sqrt(e))^(T(1)/7)
            z = sqrt(T(2)*(s1*s1-s2*s2))
            for r in T[edge/hypot(c/s1,s/s2),z,z/hypot(c*s2/s1,s*s1/s2)]
                for R in (prevfloat(r),r,nextfloat(r))
                    screen!(data,s1,s2,R*c,R*s,v)
                    count += 1
                end
            end
        end
        g = loggrid(s1,s2)
        for (j,tag) in enumerate(("series","elliptic","standard"))
            winners = ntuple(3) do k
                _,x,y = data[k,j]
                ref,co = logfield(g,x,y)
                @assert maximum(abs.(ref.-co)) < 1e-22
                a=arms(s1,s2,x,y)[j]
                dK = hypot(a[1]-ref[1],a[2]-ref[2])
                Float64(k==1 ? dK/hypot(ref[1],ref[2]) :
                        k==2 ? dK*sqrt(g.v) : g.v*hypot(a[3]-ref[3],a[4]-ref[4]))
            end
            screenmax = ntuple(k->data[k,j][1],3)
            if j==3
                worst=max(worst,screenmax[1])
                worsttrue=max(worsttrue,winners[1])
                maxdiff=max(maxdiff,maximum(abs.(winners.-screenmax)))
                legacygap=max(legacygap,abs(data[4,j][1]-winners[1]))
            end
            @printf("%s,%.9e,%s,%.8e,%.8e,%.8e,%.8e,%.8e,%.8e,%.8e,%.8e,%.8e\n",T,e,tag,
                    screenmax...,winners...,data[1,j][2],data[1,j][3],data[4,j][1])
        end
        flush(stdout)
    end
    @printf("# %s n=%d worst_relforce_96=%.9e at_96_winners_refined=%.9e max_metric_discrepancy=%.9e legacy_maxKrel_discrepancy=%.9e\n",
            T,count,worst,worsttrue,maxdiff,legacygap)
    if T===Float64
        @assert max(worst,worsttrue) < 2e-11
    end
end

println("precision,eta,method,screen_Krel,screen_Kabs,screen_Pabs,Krel,Kabs,Pabs,x_Krel,y_Krel,legacy_Krel")
setprecision(BigFloat,256) do
    foreach(scan,(Float64,Float32))
end
