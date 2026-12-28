# Compare the finite difference used in the transition validation (h=1e-5)
# with larger and smaller steps at both new boundaries. Unit mean variance,
# ns=1, alpha=(0.5,-0.5). Perturbing z moves the covariance, perturbing x
# or y moves the radius. The same points are used for each method.
using Octopus, LinearAlgebra
const O=Octopus
const S=kron(Matrix(I,3,3),[0. 1.;-1. 0.])
function inspect(e,r,c,s)
    el=compile_runtime(GaussianStrongBeamSpec(;kbb=.7,beta=(1.,1.),alpha=(.5,-.5),
               sigma=(sqrt(1+e),sqrt(1-e)),ns=1))
    q=[r*c,1e-4,r*s,-1.5e-4,0.,2e-4]
    f(x)=collect(el(x...))
    function check(h)
        J=hcat([begin
            p=zeros(6)
            p[i]=h
            (f(q.+p).-f(q.-p))./(2h)
        end for i in 1:6]...)
        norm(transpose(J)*S*J-S,Inf)
    end
    map(check,(1e-4,1e-5,1e-6,1e-7))
end
function scan(label)
    lo,hi=O._near_round_eta_bounds(0.)
    for r in (1.,2.99,3.,3.01), e in (0.,lo,(lo+hi)/2,hi,.0003,.005,.1,.2)
        z=[inspect(e,r,cos(t),sin(t)) for t in range(0,2pi,length=65)]
        m=reduce((x,y)->max.(x,y),z)
        println(join((label,r,e,m...),","))
    end
    flush(stdout)
end
println("method,R,eta,h1e-4,h1e-5,h1e-6,h1e-7")
scan("standard")
Base.include(O,joinpath(@__DIR__,"candidate.jl"))
Base.include(O,joinpath(@__DIR__,"live","response_variant.jl"))
Base.invokelatest(scan,"gl24")
