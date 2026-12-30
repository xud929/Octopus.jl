using Octopus
import Adapt
const O=Octopus
struct Cost
    ops::Tuple
end
function Adapt.adapt_structure(to,c::Cost)
    T=Tuple{typeof(to),typeof(c.ops)}
    m=which(Adapt.adapt_structure,T)
    return m.module===Adapt ? O._map_tuple_indexed(Adapt.adapt(to),c.ops) : Adapt.adapt(to,c.ops)
end
method(ops)=O.CUDA.cudaconvert(Cost(ops))
Base.@nospecializeinfer function testcost(f,@nospecialize(ops))
    out=Ref{Any}()
    function repeat(n)
        for _ in 1:n
            out[]=f(ops)
        end
    end
    repeat(2)
    m=minimum([(@elapsed repeat(50)) for j in 1:5])
    b=minimum([(@allocated repeat(50)) for j in 1:5])
    (m*2e4,b/50)
end
include_string(Main,replace(read(joinpath(@__DIR__,"wrapped.jl"),String),"O._convert_segment(xs)"=>"method(xs)"))
d=compile_runtime(DriftSpec(L=.02))
c=compile_runtime(ThinCrabCavitySpec{1}(394e6;strengthX=(1e-5,),phase=(.01,)))
for n in (40,130,300)
    ops=ntuple(i->isodd(i) ? d : c,n)
    println(n," ",testcost(O.CUDA.cudaconvert,ops)," ",testcost(method,ops)," ",testcost(O._convert_segment,ops))
end
