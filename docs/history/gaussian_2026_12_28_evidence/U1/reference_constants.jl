# Independent semi-infinite integral vs the production BigFloat principal
# response. Toggle the exact constants in an out-of-line diagnostic only.
# Run julia --project=. -t1 reference_constants.jl
using Octopus, Printf
include("gaussian_ref.jl")

function elliptic(s1,s2,x,y,c2,cp)
    D = s1^2-s2^2
    den = c2*sqrt(D)
    z1 = complex(x/den,y/den)
    z2 = complex(s2/s1*x/den,s1/s2*y/den)
    b = exp(-(x^2/s1^2+y^2/s2^2)/2)
    f = 2cp/den * (Octopus.faddeeva_w(z1)-b*Octopus.faddeeva_w(z2))
    kx,ky = imag(f),real(f)
    p1,p2 = Octopus._elliptic_gaussian_hessian_diagonal(one(x),s1,s2,x,y,kx,ky,b)
    kx,ky,p1,p2,(kx*y-ky*x)/D
end

function check_constants()
    println("bits,eta,actualP1,independentP1,absKmax,absPmax,widened_absPmax,onlyExactSqrtPi_absPmax,bothExact_absPmax,coarseFinePmax")
    for bits in (256,512)
        setprecision(BigFloat,bits) do
            for s in (nextfloat(1.),1+1e-12,1+1e-8,1+3e-4,1+0.005)
                a,b,x,y = BigFloat.((s,1.,0.75,0.5))
                g = loggrid(a,b)
                ex,co = logfield(g,x,y)
                std = Octopus._gaussian_beambeam_kick_response_principal(one(a),a,b,x,y)
                cw = elliptic(a,b,x,y,BigFloat(Octopus.SQRT2),BigFloat(Octopus.SQRTPI))
                cp = elliptic(a,b,x,y,BigFloat(Octopus.SQRT2),sqrt(big(pi)))
                ci = elliptic(a,b,x,y,sqrt(BigFloat(2)),sqrt(big(pi)))
                diff(z,l,r) = maximum(abs.(z[l:r].-ex[l:r]))
                @printf("%d,%.9e,%.18e,%.18e,%.9e,%.9e,%.9e,%.9e,%.9e,%.9e\n",bits,
                    (a*a-b*b)/(a*a+b*b),std[3],ex[3],diff(std,1,2),diff(std,3,4),
                    diff(cw,3,4),diff(cp,3,4),diff(ci,3,4),diff(co,3,4))
                @assert diff(ci,3,4) < 1e-32 && diff(co,3,4) < 1e-23
            end
        end
    end
end

check_constants()
