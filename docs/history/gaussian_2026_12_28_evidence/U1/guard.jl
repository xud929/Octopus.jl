# A hard guard has no exact smoothness theorem. At each proposed interface
# compare the two limiting formulas at the same argument and differentiate
# each normal to the interface by automatic differentiation. Need ForwardDiff.
# Unit mean variance, kbb=1. U is in a common gauge. For GL we integrate with
# T-rounded weights/nodes in 256-bit arithmetic to isolate the model error.
using Octopus, ForwardDiff, Printf
include("gaussian_gl.jl")
const O = Octopus

function logpotential(e,x,y)
    h = BigFloat(7)/100
    s = zero(BigFloat)
    for i in -1400:1400
        t = exp(h*i)
        a,b = 1+e+t,1-e+t
        s += t*(exp(-(x*x/a+y*y/b)/2)/sqrt(a*b)-1/(1+t))
    end
    h*s
end

function seriesU(x,y,e)
    q = (x*x+y*y)/2
    d = (x*x-y*y)/2
    @assert q>4
    m = -expm1(-q)/q
    m1,m2,m3,m4,m5 = ntuple(5) do j
        m = (j*m-exp(-q))/q
    end
    u1=d*m1
    u2=m1/2-q*m2+d*d*m3/2
    u3=3d*m3/2-d*q*m4+d^3*m5/6
    logpotential(zero(e),x,y)+e*(u1+e*(u2+e*u3))
end

function potential_gap(::Type{T},rule,e0,r0,c0,d0) where T
    # Real model at the specified e,R; no dimensional gauge changes.
    e,r,c,d = BigFloat.((e0,r0,c0,d0))
    x,y = r*c,r*d
    gauss = zero(e)
    for (node,weight) in zip(rule...)
        z,w = BigFloat(node),BigFloat(weight)
        a,b=1+e*z,1-e*z
        gauss += w*(exp(-z*(x^2/a+y^2/b)/2)/sqrt(a*b)-1)/z
    end
    lo,hi = BigFloat.(O._near_round_eta_bounds(zero(T)))
    value = logpotential(e,x,y)
    if e<hi
        t=clamp((e-lo)/(hi-lo),0,1)
        w=t^3*(10-15t+6t^2)
        value = w*value+(1-w)*seriesU(x,y,e)
    end
    Float64(abs(gauss-value))
end

function branchgaps(axis,rule,u,t,c,d)
    e,r = axis==:eta ? (u,oftype(u,t)) : (oftype(u,t),u)
    a,b,x,y = sqrt(1+e),sqrt(1-e),c*r,d*r
    ref=O._gaussian_beambeam_kick_response_principal(one(u),a,b,x,y)
    lifted = map(vals->map(z->oftype(u,z),vals),rule)
    gl = gaussian_gl(lifted...,a,b,x,y)
    [gl[i]-ref[i] for i in 1:5]
end
function guard(::Type{T},nodes,axis) where T
    rule=gaussian_rule(T,Val(nodes))
    lo,hi=O._near_round_eta_bounds(zero(T))
    grid=axis==:eta ? T[0,.2,.5,1.,2.,3.] : T[0,lo/2,lo,(lo+hi)/2,hi,.0003,.005,.1,.2]
    u = axis==:eta ? T(.2) : T(3)
    maxima=ntuple(_->0.,5)
    for t in grid, (c,d) in ((1.,0.),(0.,1.),(.8,.6),(-.28,.96))
        e,r = axis==:eta ? (u,t) : (t,u)
        v = potential_gap(T,rule,e,r,c,d)
        f(z) = branchgaps(axis,rule,z,t,T(c),T(d))
        a=f(u)
        da = u .* ForwardDiff.derivative(f,u)
        maxima = max.(maxima,(v,maximum(abs,a[1:2]),maximum(abs,a[3:5]),
                              maximum(abs,da[1:2]),maximum(abs,da[3:5])))
    end
    @assert all(isfinite,maxima)
    @printf("%s,%d,%s,%.9e,%.9e,%.9e,%.9e,%.9e\n",T,nodes,axis,maxima...)
end

println("precision,N,axis,Ugap,Kgap,P_or_Lgap,scaled_dKgap,scaled_dP_or_Lgap")
for T in (Float64,Float32), n in (16,24), a in (:eta,:radius)
    guard(T,n,a)
end
