# Working-type and consumption check on all live solver schedules, Float32.
# Report numerical differences rather than applying the Float64 study screen.
using Octopus, SHA
const O=Octopus
O.CUDA.functional() || error("requires CUDA")
function sample(family, policy, options, method, longitudinal,strength)
    set_global_rng!(seed=54321, method=:philox)
    beams = ntuple(2) do i
        Beam(512,policy,Float32; rng_id=i,beta=(1.,1.,1.),emit=(1.01e-8,1.e-8,1.e-6),npart=2e9)
    end
    extra=family===GaussianPICPoissonSolver ? (;grid=(16,16)) : (;)
    solver=family{Float32}(;kbb1=strength,kbb2=strength,luminosity_scale=1.,
        slicing=LongitudinalSlicing(nslices=2,method=:normal_quantile),field_evaluator=method,
        longitudinal_kick=longitudinal,extra...,options...)
    ip=StrongStrongCollision(:test;poisson_solver=solver)
    art=RunArtifact(;storage=:memory)
    task=StrongStrongTask((ip,),(ip,); policy,artifact=art)
    a=with_execution_audit(() -> execute!(task,beams...;turns=2))
    rec(c)=[r.values for r in execution_receipts(a) if r.consumer===c]
    hits=rec(:strong_strong_collision)
    @assert length(hits)==2 && all(r->r.numeric_type===Float32,hits)
    selected=rec(:gaussian_field)
    @assert length(selected)==2 && all(r->r.requested===r.field_evaluator===method,selected)
    @assert read(TaskOutput(art),:gaussian_fields).actual==fill(String(method),2)
    coords=map(beam->map(Array,coordinate_arrays(beam)),beams)
    @assert all(b->all(x->eltype(x)===Float32 && all(isfinite,x),b),coords)
    lum=read(TaskOutput(art),:luminosity;name="test").value
    @assert length(lum)==2 && all(x->x>0 && isfinite(x),lum)
    hash=bytes2hex(sha256(reduce(vcat,[reinterpret(UInt8,v) for b in coords for v in b])))
    (coords=coords,lum=lum,hash=hash)
end
function main()
    for family in (GaussianPoissonSolver,GaussianPICPoissonSolver)
        for gpu in (false,true)
            policy=gpu ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy()
            routes=gpu ? map(r -> r.options, O._cuda_interaction_routes(family)) : ((;), (;batch_mode=:sequential))
            for route in routes, longitudinal in (false,true), strength in (1.e-12,1.e-10)
                a=sample(family,policy,route,:standard,longitudinal,strength)
                b=sample(family,policy,route,:quadrature,longitudinal,strength)
                change=map(a.coords,b.coords) do beam1,beam2
                    map((x,y)->maximum(abs.(x.-y))/maximum(abs,x),beam1,beam2)
                end

                println((;family,gpu,route,longitudinal,strength,moved=a.hash!=b.hash,method=:quadrature,precision=Float32,
                    change,lum=maximum(abs.(a.lum./b.lum.-1)),standard=a.hash,selected=b.hash))
                flush(stdout)
            end
        end
    end
end
main()
