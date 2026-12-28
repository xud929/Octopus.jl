# Experiment only. Differentiate one finite potential, including the variance
# dependence of the change of variable. Standard covers tails and flat beams.
function campaign_gl(n)
    setprecision(BigFloat, 256) do
        ntuple(n) do i
            u = cospi(BigFloat(4i - 1)/(4n + 2))
            d = zero(u)
            for _ in 1:12
                p, q = one(u), u
                for k in 2:n
                    p, q = q, ((2k-1)*u*q - (k-1)*p)/k
                end
                d = n*(p-u*q)/(1-u*u)
                abs(q) < 128eps(one(u)) && break
                u -= q/d
            end
            (Float64((1-u)/2), Float64(inv((1-u*u)*d*d)))
        end
    end
end
const CAMPAIGN_RULE = campaign_gl(24)
@inline function campaign_inside(v, eta, x, y)
    return abs(eta) <= oftype(v, 0.2) && x*x+y*y <= 9v
end
@inline function campaign_response(kbb, sig1, sig2, x, y, standard)
    v = (sig1*sig1 + sig2*sig2)/2
    eta = (sig1*sig1 - sig2*sig2)/(2v)
    if !campaign_inside(v,eta,x,y)
        return standard(kbb,sig1,sig2,x,y)
    end
    return campaign_direct(kbb,v,eta,x,y,CAMPAIGN_RULE)
end
@inline function campaign_direct(kbb,v,eta,x,y,rule)
    X2, Y2 = x*x/v, y*y/v
    ix = iy = rot = de = zero(v)
    for (node,weight) in rule
        t = oftype(v,node)
        a, b = 1+eta*t, 1-eta*t
        ia, ib = inv(a), inv(b)
        p = oftype(v,weight)*exp(-t*(X2*ia+Y2*ib)/2)/sqrt(a*b)
        ix += p*ia
        iy += p*ib
        rot += p*t*ia*ib
        de += p*t*(2eta*ia*ib+X2*ia*ia-Y2*ib*ib)
    end
    dv = (X2*ix + Y2*iy)/2 - 1
    return (x/v*ix, y/v*iy, kbb/v*(dv+(1-eta)*de/2),
            kbb/v*(dv-(1+eta)*de/2), -(x/v)*(y/v)*rot)
end
