# Independently integrate a deliberately coarse core and an accurate
# exterior. The common constant -log(v) contributes to both variances.
using Octopus, ForwardDiff
const O = Octopus
const rule = O._gaussian_legendre_rule(2)
const ref = O._gaussian_legendre_rule(32)
function scalar(p)
    x, y, l, m = p
    v, d = (l+m)/2, (l-m)/2
    q, e = (x*x+y*y)/(2v), d/v
    integral(nodes) = sum(nodes) do (t,w)
        a,b = v+d*t,v-d*t
        w*(v*exp(-t*(x*x/a+y*y/b)/2)/sqrt(a*b)-1)/t
    end
    S(t) = (t=clamp(t,0,1); t^3*(10-15t+6t^2))
    w = 1-(1-S(10*(e-.2)))*(1-S((q-6)/2))
    -log(v)+(1-w)*integral(rule)+w*integral(ref)
end
function measure(eta,q)
    p=[sqrt(2q)*.8,-sqrt(2q)*.6,1+eta,1-eta]
    expected=ForwardDiff.gradient(scalar,p).*[-1,-1,2,2]
    x,y,l,m=p
    k=O._standard_core(1.,sqrt(l),sqrt(m),x,y,1.,eta,O._elliptic_gaussian_kick_principal,rule)
    err=maximum(abs,collect(k[1:4]).-expected)
    println((;eta,q,err))
    err
end
for (e,q) in ((.25,1.),(.005,7.),(.25,7.),(.24,6.7))
    @assert measure(e,q)<2e-13
end
s=read("src/elements/gaussian_quadrature.jl",String)
body=s[first(findfirst("@inline function _standard_core",s)):end]
for marker in ("(1-a)*dr/2","(1-r)*da*10")
    @assert count(marker,body)==1
    Base.include_string(O,replace(body,marker=>"0.0"))
    @assert Base.invokelatest(measure,.24,6.7)>1.e-4
    println("caught omission of ",marker)
end
