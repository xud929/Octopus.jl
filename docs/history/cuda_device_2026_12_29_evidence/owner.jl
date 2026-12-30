# Turn inputs, ownership and invalidation on the newly adapted CUDA route.
using Octopus,Test,SHA
const O=Octopus
const C=O.CUDA
function test_case(dev)
    policy=dev ? CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=MaxSegment(elements=40))) :
        CPUThreadsExecutionPolicy(threads=1)
    v=@knob setup_guard.h = 0.0009765625
    line=(HKickerSpec(hkick=v),ntuple(_->MarkerSpec(),38)...,
          ApertureSpec(x_limit=1.,name="guard"),VKickerSpec(vkick=TurnProgram([2.0^-16,-2.0^-16,2.0^-16,-2.0^-16,2.0^-16])),
          ntuple(_->MarkerSpec(),39)...)
    task=TrackingTask(line;policy,loss_report=false)
    function fresh(i)
        a=ntuple(_->zeros(16),6)
        i>0 && (first(a)[i]=2.)
        Phase6DRep(map(x->dev ? C.CuArray(x) : x,a)...)
    end
    function window(b,i,px,py,lost)
        rs=execution_receipts(with_execution_audit(()->execute!(task,b;turns=1)))
        row=only(r.values for r in rs if r.consumer===:turn_values)
        @test row.first_turn==i && row.sources==1 && row.fills==1
        if dev
            launches=[r.values for r in rs if r.consumer===:cuda_fused_launch]
            @test length(launches)==1
            @test first(launches).segment_starts==(1,41)
            println("launch ",first(launches))
        end
        @test count_dead(b)==lost
        @test Array(b.px)[end]==px && Array(b.py)[end]==py
        @test task.loss_owner[].value===b.x
        @test sum(O.loss_counts(task.loss_record[]))==lost
        println("window ",i," ",px," ",py," ",lost," ",bytes2hex(sha256(reinterpret(UInt8,vcat(map(Array,coordinate_arrays(b))...)))))
    end
    a,b=fresh(1),fresh(0)
    window(a,0,2.0^-10,2.0^-16,1)
    first_record=task.loss_record[]
    first_compile=task.runtime_entries_cache[]
    window(a,1,2.0^-9,0.,1)
    @test first_record===task.loss_record[] && first_compile===task.runtime_entries_cache[]
    window(b,2,2.0^-10,2.0^-16,0)
    second_record=task.loss_record[]
    second_compile=task.runtime_entries_cache[]
    @test first_record!==second_record && first_compile!==second_compile
    set_knob!("setup_guard.h",2.0^-9)
    window(b,3,3*2.0^-10,0.,0)
    @test task.runtime_entries_cache[]!==second_compile && task.loss_record[]===second_record
    @test sum(O.loss_counts(first_record))==1
    window(fresh(3),4,2.0^-9,2.0^-16,1)
    @test sum(O.loss_counts(second_record))==0
end
println(pathof(O)," ",VERSION," ",Threads.nthreads())
@testset "Live arguments after a swap or retune" test_case(only(ARGS)=="cuda")
