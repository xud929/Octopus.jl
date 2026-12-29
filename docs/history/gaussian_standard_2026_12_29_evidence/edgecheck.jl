# Compare extrapolated traces on both sides, with AD normal derivatives.
using Octopus, ForwardDiff
const O=Octopus
function field(u,c,angle,radial)
    q,e=radial ? (u,c) : (c,u)
    x,y=sqrt(2q)*cos(angle),sqrt(2q)*sin(angle)
    collect(O._gaussian_beambeam_kick_response_principal(1.,sqrt(1+e),sqrt(1-e),x,y))
end
function study()
    println("axis,edge,h_relative,Kgap,H_Lgap,dKgap,dH_Lgap")
    for radial in (false,true), a in (radial ? (6.,8.) : (O._near_round_eta_bounds(0.)...,.025,.2,.3))
        for hrel in (1.e-4,1.e-5,1.e-6)
            gaps=zeros(4)
            for c in (radial ? (.0003,.005,.0249,.0251,.15,.2,.22,.25,.3,.98) :
                              (5.e-9,.5,4.5,6.,7.,8.,17.,32.,5000.)), theta in range(0.,pi/2,length=17)
                h=hrel*a
                f(t)=field(t,c,theta,radial)
                derivative(t)=ForwardDiff.derivative(f,t)
                gap(g)=abs.((2g(a+h).-g(a+2h)).-(2g(a-h).-g(a-2h)))
                z=gap(f)
                d=a.*gap(derivative)
                gaps=max.(gaps,[maximum(z[1:2]),maximum(z[3:5]),maximum(d[1:2]),maximum(d[3:5])])
            end
            println(join((radial ? "q" : "eta",a,hrel,gaps...),","))
            @assert all(isfinite,gaps)
            flush(stdout)
        end
    end
end
study()
