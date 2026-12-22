using Octopus,Test
import CUDA
struct _FrameKick <: Octopus.AbstractBeamAction end
Octopus.apply_action!(::_FrameKick,ctx::TrackingContext,rep)=(rep.px .+= 1e-6;nothing)
@testset "CUDA admission after an empty beam" begin
   @assert CUDA.functional()
   g = GaussianStrongBeamSpec(kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1,x_offset=1e-5*TURN)
   t=TrackingTask((g,);policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=1024)),
                  loss_report=false,hooks=(_FrameKick(),))
   rep(n)=Phase6DRep(ntuple(_ -> CUDA.zeros(Float64,n),6)...)
   execute!(t,rep(0))
   b=rep(1)
   message=try execute!(t,b); "accepted" catch e; sprint(showerror,e) end
   @show message
   @test occursin("wrapped strong beam",message)
   @test Array(b.px)==[0.]
end
