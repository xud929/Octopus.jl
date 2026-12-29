# Deliberately degrade the panels to two nodes so that omitting either chain
# derivative is visible. The potential is accumulated independently, including
# the common -log(v) gauge. The first split has no active child overlaps here.
using Octopus, ForwardDiff, LinearAlgebra
const O=Octopus
const coarse=O._gaussian_legendre_rule(2)
function U(p)
    x,y,l,m=p
    v=(l+m)/2
    eta=(l-m)/(l+m)
    q=(x*x+y*y)/(l+m)
    function panel(a,h)
        sum(coarse) do (u,w)
            z=a+h*u
            A=v+(l-m)*z/2
            B=v-(l-m)*z/2
            w*h*(v*exp(-z*(x*x/A+y*y/B)/2)/sqrt(A*B)-1)/z
        end
    end
    smooth(t) = (t=clamp(t,0,1); t^3*(10-15t+6t^2))
    r=smooth((q-4.5)/3.5)
    s=smooth(4eta/(1-eta)-1)
    w=1-(1-r)*(1-s)
    -log(v)+(1-w)*panel(0.,1.)+w*(panel(0.,.5)+panel(.5,.5))
end
for (eta,q) in ((.25,6.),(.005,6.),(.25,1.))
    p=[sqrt(2q)*.8,sqrt(2q)*.6,1+eta,1-eta]
    exact=ForwardDiff.gradient(U,p).*[-1,-1,2,2]
    x,y,l,m=p
    out=O._quadrature_response(1.,sqrt(l),sqrt(m),x,y,coarse)
    err=maximum(abs,collect(out[1:4]).-exact)
    println("injected-rule eta=",eta," q=",q," max=",err," expected=",exact," measured=",out)
    @assert err<2e-13
end
