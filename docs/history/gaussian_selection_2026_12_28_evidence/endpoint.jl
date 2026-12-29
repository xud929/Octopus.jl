# Evaluate both extrapolated traces and AD derivatives around the radial
# and anisotropy seams. Relative steps on q and t=eta/(1-eta) distinguish
# mathematical continuity from finite grid curvature.
using Octopus, ForwardDiff
const O=Octopus
function field(u,v,angle,radial,rule)
    q,t=radial ? (u,v) : (v,u)
    e=t/(1+t)
    x,y=sqrt(2q)*cos(angle),sqrt(2q)*sin(angle)
    collect(O._quadrature_response(one(u),sqrt(1+e),sqrt(1-e),x,y,rule))
end
function study(T,rule,radial,level)
    inner=radial ? T(4.5) : T(.25)
    outer=radial ? T(8.) : T(.5)
    for hbase in (T===Float64 ? (1e-4,1e-5,1e-6) : (1e-2,1e-3,1e-4))
        gaps=zeros(4)
        for edge in (inner,outer), c in (radial ? (0.,.001,.25,.35,.5,1.,49.) : (.00005,.5,4.5,6.,8.,17.,32.)), angle in range(0,pi/2,length=13)
            a=edge*2^level
            h=T(hbase)*a
            f(s)=field(s,oftype(s,c),oftype(s,angle),radial,rule)
            deriv(s)=ForwardDiff.derivative(f,s)
            # Linear extrapolations of both traces at the edge.
            diff(g)=abs.((2 .* g(a+h).-g(a+2h)).-(2 .* g(a-h).-g(a-2h)))
            z=diff(f)
            d=a.*diff(deriv)
            gaps=max.(gaps,[maximum(z[1:2]),maximum(z[3:5]),maximum(d[1:2]),maximum(d[3:5])])
        end
        println(join((T,length(rule),radial ? "q" : "ratio",level,hbase,gaps...),","))
        @assert all(isfinite,gaps)
        flush(stdout)
    end
end
println("T,N,axis,level,h_relative,Kgap,H_Lgap,dKgap,dH_Lgap")
for T in (Float64,Float32), rule in (O._GAUSSIAN_GL,O._gaussian_legendre_rule(24)), radial in (false,true), level in (0,1,3,6)
    study(T,rule,radial,level)
end
