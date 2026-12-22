using Octopus
import CUDA
@show pathof(Octopus) CUDA.functional() CUDA.name(CUDA.device())
function stall(n)
    for i in 1:n
        CUDA.nanosleep(UInt32(1000))
    end
    return nothing
end
struct WaitOnce <: Octopus.AbstractBeamAction
    count::Int
end
function Octopus.apply_action!(a::WaitOnce,ctx::TrackingContext,rep)
    if ctx.turn == 0
        CUDA.@cuda threads=1 blocks=1 stall(a.count)
    end
    return nothing
end
p = CUDAExecutionPolicy()
v = @knob order.p = TurnProgram([1.e10,2.e10,2.e10])
r = ReferenceParticle(:proton;p0c=v)
for n in (0,0,20000,20000,20000)
    a,b = ntuple(i -> Beam(128,p,Float64;reference=r,npart=1e9,emit=(1e-8,2e-8,1e-6),rng_id=91910+i),2)
    fill!(a.rep.px,0.)
    CUDA.synchronize()
    t = StrongStrongTask((CorrectorSpec(hkick=.001),WaitOnce(n)),();policy=p,
                         reference_programs=(r,nothing),loss_report=false,record_turn_times=false)
    execute!(t,a,b;turns=2)
    CUDA.synchronize()
    @show n extrema(Array(a.rep.px))
end
