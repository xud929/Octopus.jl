using Octopus,Test
import Adapt
const O=Octopus
struct LocalOp <: O.AbstractTrackOp
    i::Int
end
(o::LocalOp)(x,px,y,py,z,pz)=(x+o.i,px,y,py,z,pz)
(o::LocalOp)(ctx::TrackingContext,id,x,px,y,py,z,pz)=o(x,px,y,py,z,pz)
const W=typeof(O.CompositeLine((LocalOp(0),)))
Adapt.adapt_structure(to,xs::NTuple{32,W})=reverse(xs)
xs=ntuple(i->O.CompositeLine((LocalOp(i),)),32)
a,b=O.CUDA.cudaconvert(xs),O._convert_segment(xs)
@show a[1].ops[1].i b[1].ops[1].i
@test a===b && first(a).ops[1].i==32
