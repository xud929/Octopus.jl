# Compare the old diagnostic with exact differentiation of the map on the same
# input. The widened map reuses the rounded spec data, and evaluates the
# physical formula at 256 bits. It includes the nonzero off-waist alphas.
using Octopus, ForwardDiff, LinearAlgebra
const O=Octopus
const S=kron(Matrix(I,3,3),[0. 1.;-1. 0.])
function measure(el,q)
    f(x)=collect(el(x...))
    defect(J)=norm(J'*S*J-S,Inf)
    function diff(h)
        J=hcat([begin
            d=zeros(eltype(q),6)
            d[i]=h
            (f(q.+d).-f(q.-d))./(2h)
        end for i in 1:6]...)
        defect(J)
    end
    return Float64.((defect(ForwardDiff.jacobian(f,q)),map(diff, (1e-4,1e-5,1e-6,1e-7))...))
end
function compare(e,r)
    spec(ev)=GaussianStrongBeamSpec(;ns=1, kbb=.7, beta=(1.,1.), alpha=(.5,-.5),
          sigma=(sqrt(1+e),sqrt(1-e)),field_evaluator=ev)
    a=compile_runtime(spec(:standard))
    b=compile_runtime(spec(:quadrature))
    c=compile_runtime(O._cross_backend_in_precision(spec(:standard),BigFloat))
    pts=[[r*cos(t),1e-4,r*sin(t),-1.5e-4,0.,2e-4] for t in range(0,2pi,length=65)]
    y=map(q->measure(a,q),pts)
    i=argmax(getindex.(y,3))
    z=map(q->measure(b,q),pts)
    for (label,record) in (("standard",y[i]),("quadrature",z[i]),("widened",measure(c,big.(pts[i]))))
        println(join((label,e,r,i,record...),","))
    end
    println(join(("peakAD",e,r,i,maximum(first,y),maximum(first,z)),","))
    flush(stdout)
end
println("method,eta,R,index,AD,h4,h5,h6,h7")
for e in (O._near_round_eta_bounds(0.)...,.0003,.005,.25,1/3), r in (1.,2.99,3.,3.01,3.5,4.,6.)
   compare(e,r)
end
