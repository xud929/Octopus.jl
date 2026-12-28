# CPU analytical audit. Run in the Octopus project with the test dependency
# ForwardDiff on LOAD_PATH. One thread, no GPU. Full grid is the default.
# e.g. JULIA_LOAD_PATH="@:/path/to/ForwardDiff/project:@stdlib" julia --project=. -t1 gaussian_accuracy.jl
# Columns reported per regime, precision and evaluator are maxima. Krel is a
# vector relative error for nonzero force (exact zero checked separately).
# Kabs scales ‖ΔK‖₂ by √v. P, L, H scale max error by v, including the two
# mixed entries of H. chain is absolute error for a principal-axis test
# (λ'1,λ'2,A'12)=(.06,-.04,.03)*v with unit beam strength.
using Octopus, Printf, ForwardDiff
include("gaussian_ref.jl")
include("gaussian_gl.jl")
const O = Octopus

function standard(s1,s2,x,y)
    r = O._gaussian_beambeam_kick_response_principal(one(x),s1,s2,x,y)
    @assert r[1:2] == O.gaussian_beambeam_kick(s1,s2,x,y)
    j = ForwardDiff.jacobian(u->collect(O.gaussian_beambeam_kick(s1,s2,u...)),[x,y])
    return r...,-j[1,1],-j[2,2],-j[1,2],-j[2,1]
end

chain(r,v) = (6*r[3]-4*r[4]-6*r[5])*v/400
function metrics(out,ex,v)
    y = BigFloat.(out)
    k = hypot(y[1]-ex[1],y[2]-ex[2])
    denom = hypot(ex[1],ex[2])
    iszero(denom) && @assert iszero(k)
    errP = max(abs(y[3]-ex[3]),abs(y[4]-ex[4]))
    errL = abs(y[5]-ex[5])
    errH = max(abs(y[6]-ex[3]),abs(y[7]-ex[4]),abs(y[8]+ex[5]),abs(y[end]+ex[5]))
    Float64.((iszero(denom) ? k : k/denom, sqrt(v)*k, v*errP, v*errL,
              v*errH, abs(chain(y,v)-chain(ex,v))))
end
function gap(x,y,v)
    maximum((sqrt(v),sqrt(v),v,v,v) .* abs.(x.-y))
end

function beams(::Type{T}) where T
    i,o = Float64.(O._near_round_eta_bounds(zero(T)))
    cases = Tuple{String,T,T}[]
    add(tag,s1,s2) = push!(cases,(tag,T(s1),T(s2)))
    add("round",1.,1.)
    add("adjacent",nextfloat(one(T)),1.)
    for e in (i/2, .99i, i, 1.01i, (i+o)/2,.99o, o,1.01o,2o)
        add("blend",sqrt(1+e),sqrt(1-e))
    end
    for e in (.0003,.0005,.001,.005,.01,.05,.1,.15)
        add("near",sqrt(1+e),sqrt(1-e))
    end
    for e in (.19999,.2,.20001,.5,.8)
        add("edge",sqrt(1+e),sqrt(1-e))
    end
    for (name,s,es) in (("1mm",.001,(.01,.1,.2,.3,.5)),("2mm",.002,(.005,)))
        for e in es
            add(name,s*sqrt((1+e)/(1-e)),s)
        end
    end
    add("flat9",110e-6,12e-6)
    add("flat100",1.,.01)
    cases
end

function points(s1::T,s2::T) where T
    a,b = Float64(s1),Float64(s2)
    s = sqrt((a*a+b*b)/2)
    eta = (a*a-b*b)/(a*a+b*b)
    xy = Tuple{T,T}[(0,0)]
    for (c,d) in ((1,0),(0,1),(.8,.6),(.28,-.96),(-.6,.8))
        for R in (1e-6,.003,.01,.03,.1,.5,.99999,1.,1.00001,2.,2.99999,3.,3.00001,4.,8.,16.)
            push!(xy,(s*R*c,s*R*d))
        end
        if eta > 0
            edge = (eps(T)/sqrt(eta))^(1/7)
            for r in (.9999,1.0001)
                push!(xy,(a*c*r*edge,b*d*r*edge))
            end
        end
        for r in (.02,.5,1.,3.)
            push!(xy,(a*c*r,b*d*r))
        end
    end
    if a < .01
        push!(xy,(100e-6,80e-6))
    end
    unique!(xy)
end
function trial(::Type{T}) where T
    g16,g24 = gaussian_rule(T,Val(16)),gaussian_rule(T,Val(24))
    stats = Dict{Tuple{String,String},Tuple{Int,NTuple{6,Float64}}}()
    function add(key,x)
        n,m = get(stats,key,(0,ntuple(_->0.,6)))
        @assert all(isfinite,x) (T,key,x)
        stats[key] = (n+1,max.(m,x))
    end
    maxgap=maxcontrol=zero(BigFloat)
    nc=n0=0
    fixtures=beams(T)
    for (tag,s1,s2) in fixtures
        g = loggrid(s1,s2)
        v = (s1*s1+s2*s2)/2
        eta = (s1*s1-s2*s2)/(2v)
        for (x,y) in points(s1,s2)
            nc += 1
            ex,co = logfield(g,x,y)
            maxgap=max(maxgap,gap(ex,co,g.v))
            a=analytic(s1,s2,x,y)
            if !isnothing(a)
                n0 += 1
                maxcontrol=max(maxcontrol,gap(ex,a,g.v))
            end
            @assert maxgap<1e-22 && maxcontrol<1e-32 (T,s1,s2,x,y,maxgap,maxcontrol)
            r2 = (x*x+y*y)/v
            use = eta<=T(.2) && r2<=T(9)
            group = use ? "inside" : "outside"
            st = standard(s1,s2,x,y)
            q16 = gaussian_gl(g16...,s1,s2,x,y)
            q24 = gaussian_gl(g24...,s1,s2,x,y)
            for (m,r) in (("std",st),("gl16",q16),("gl24",q24),("guard24",use ? q24 : st))
                ms = metrics(r,ex,g.v)
                add((tag,m),ms)
                add((group,m),ms)
                r2>T(9) && add(("tail",m),ms)
                r2<=T(9) && T(.1999)<=eta<=T(.2001) && add(("eta02",m),ms)
                r2<T(.01) && use && add(("core",m),ms)
            end
        end
    end
    @printf("# %s beams=%d points=%d analytical=%d max_refinement=%.5e max_analytic=%.5e\n",
            T,length(fixtures),nc,n0,maxgap,maxcontrol)
    for ((tag,m),(n,mx)) in sort!(collect(stats);by=first)
        @printf("%s,%s,%s,%d,%.7e,%.7e,%.7e,%.7e,%.7e,%.7e\n",T,tag,m,n,mx...)
    end
    flush(stdout)
end

setprecision(BigFloat,256) do
    println("# Julia ", VERSION, " ForwardDiff ", Base.pkgversion(ForwardDiff), " BigFloat bits ", precision(BigFloat))
    println("precision,regime,method,n,Krel,Kabs,P,L,H,chain")
    for T in (Float64,Float32)
        trial(T)
    end
end
