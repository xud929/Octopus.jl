# Float64 screening rule on Newton-refined nodes. Compensated accumulation
# suppresses cancellation and sorting effects. Recheck all screening maxima
# using the separate log integral before quoting scientific conclusions.
const z96,w96 = map(collect,gaussian_rule(Float64,Val(96)))
function screen_reference(s1,s2,x,y)
    a,b,u,r=Float64.((s1,s2,x,y))
    v=(a*a+b*b)/2
    e=(a*a-b*b)/(2v)
    p,q=u*u/v,r*r/v
    sums=err=(0.,0.,0.,0.)
    @inbounds for j in eachindex(z96)
        z=z96[j]
        a1,b1=1/(1+z*e),1/(1-z*e)
        px,py=p*a1,q*b1
        rho=w96[j]*exp(-z*(px+py)/2)*sqrt(a1*b1)
        term=(rho*a1,rho*b1,rho*a1*(z*px-1),rho*b1*(z*py-1))
        add=term.-err
        t=sums.+add
        err=(t.-sums).-add
        sums=t
    end
    return sums .* (u/v,r/v,1/v,1/v)
end
