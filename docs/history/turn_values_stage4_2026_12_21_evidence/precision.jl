# Same-device replay. Report maximum distance per coordinate in units
# eps(T)*max(abs(reference)). The bound is the unamplified G constant.
# Require exact numeric frame fields before comparing any trajectory.
# Run from the root with --check-bounds=yes.
using Octopus, Test
import CUDA
const O=Octopus
function numeric(x)
    x isa TurnModulated && return numeric(x.inner)
    x isa O.CompositeLine && return map(numeric,x.ops)
    if x isa O.RefTilted
        op = numeric(x.inner)
        return x.active === false ? op : (op,x.c,x.s)
    end
    if x isa O.MisalignedElement
        op = numeric(x.inner)
        return x.active === false ? op : (op,x.qin,x.oin,x.qout,x.oout)
    end
    return O._turn_numeric(x)
end
function compare(T)
    p=CUDAExecutionPolicy(turn_value_buffer=7)
    function frame(q)
        inner = ThinQuadrupoleSpec{T}(k1l=.15,x_offset=q*1e-3,ref_tilt=q)
        BeamLine("outer",BeamLine("inner",inner;tilt=q);y_offset=.001*q)
    end
    fresh()=Phase6DRep(ntuple(i -> CUDA.CuArray(T[1e-5*sin(j*.7+i) for j in 1:17]),6)...)
    a,b,c=fresh(),fresh(),fresh()
    source=TurnValue([.02,0.,-.01];name="swing",nominal=.005)
    t=TrackingTask((frame(source),);policy=p,loss_report=false)
    function diff(x,y,phase)
        actual,ref=map(Array,coordinate_arrays(x)),map(Array,coordinate_arrays(y))
        d=map((u,v)->maximum(abs,u.-v)/(eps(T)*maximum(abs,v)),actual,ref)
        println((;T,phase,scaled=d,peak=maximum(d),exact=isequal(actual,ref)))
        maximum(d)
    end
    nominal=compile_runtime(frame(source))
    plain=compile_runtime(frame(.005))
    @test isequal(numeric(CUDA.cudaconvert(nominal)),numeric(CUDA.cudaconvert(plain)))
    track!(a,(nominal,),1;policy=p)
    track!(b,(plain,),1;policy=p)
    track!(c,(plain,),1;policy=p)
    @test diff(a,b,:nominal) <= O._ROUNDING_G
    execute!(t,a;turns=3)
    op=only(O._physics_line(O._runtime_entries(t,a)))
    plan=O._turn_plan(t)
    O._turn_window!(plan,0,3)
    for n in 0:2
        q=turn_value(source,n)
        O._refresh_plan!(plan,nothing,n)
        entry = O._device_entry(O._update(op,TrackingContext(turn=n)))
        @test isbits(entry)
        @test isequal(numeric(entry),numeric(CUDA.cudaconvert(compile_runtime(frame(q)))))
        execute!(TrackingTask((frame(q),);policy=p,loss_report=false),b;start_turn=n)
        execute!(TrackingTask((frame(0.),);policy=p,loss_report=false),c;start_turn=n)
    end
    O._restore_plan!(plan)
    @test diff(a,b,:moving) <= O._ROUNDING_G
    @test diff(c,b,:removed) > O._ROUNDING_G
end
println("GPU ",CUDA.name(CUDA.device())," Julia ",VERSION," G ",O._ROUNDING_G)
@testset "Moving frame device data and trajectories" begin
    compare(Float32)
    compare(Float64)
end
