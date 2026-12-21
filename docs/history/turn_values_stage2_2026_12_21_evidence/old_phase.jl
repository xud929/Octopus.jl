# Isolate D8. Reuse the preservation driver's exact fixture and policies
# with only the phase columns replaced by the original Float32 arithmetic.
# Run from the project root. First argument is the verified stage 0 archive.
# Remaining arguments: backend=cpu|cuda precision=32 out=<unused directory>.
const BASELINE = abspath(popfirst!(ARGS))
const driver = joinpath(pwd(),"validation","api_migration_preservation.jl")
include_string(Main,first(split(read(driver,String),"\nfunction main()")),driver)
@assert CONFIG["precision"] == "32" && CONFIG["turns"] == "3" && CONFIG["n"] == "1025"
@assert isempty(readdir(OUT))
function old_phase(phase, expr)
    source = only(knob_dependencies(expr;turn_sources=true).sources).source
    @assert source.lane == 1 && source.sigma == Float32(1e-4)
    values = [Float32(phase) + Float32(source.sigma) * Octopus.octopus_normal(
        UInt64(SEED),RNG_PHILOX,Int64(n),source.rng_id,0,1025,Float32) for n in 0:2]
    return TurnValue(values;name=source.name,nominal=Float32(phase))
end
function control(backend)
    folder = joinpath(BASELINE,"baseline",backend,"api")
    files = sort(filter(x->endswith(x,"_rank0.toml") && occursin("_Float32_",x),readdir(folder)))
    @assert length(files)==20
    println("module ",pathof(Octopus)," threads ",Threads.nthreads()," device ",GPU ? CUDA.name(CUDA.device()) : "inactive")
    println("case\tbeam\tunchanged_initial\tunchanged_final\tmax_abs")
    for file in files
        record = TOML.parsefile(joinpath(folder,file))
        task,beams = fixture(Float32,record["case"],record["output"],file)
        lines = task isa TrackingTask ? (task.elements,) : (task.line1,task.line2)
        for line in lines
            crab,rf = line[2],line[3]
            crab.phase = (old_phase(0.1,crab.phase[1]),crab.phase[2])
            rf.phase = old_phase(0.02,rf.phase)
        end
        initial = map(b->digest_arrays(host_arrays(b)),beams)
        @assert collect(initial)==record["initial_hashes"]
        receipts = observed_run(task,beams;turns=3)
        for (i,b) in enumerate(beams)
            actual = host_arrays(b)
            old = open(joinpath(folder,first(splitext(file))*"_final_$(i).bin")) do io
                arrays = ntuple(_ -> read!(io,Vector{Float32}(undef,read(io,Int64))),6)
                @assert eof(io)
                arrays
            end
            @assert digest_arrays(old) == record["final_hashes"][i]
            equal = digest_arrays(actual)==record["final_hashes"][i]
            @assert GPU && !(startswith(file,"ws_") || startswith(file,"GaussianPoissonSolver")) || equal
            distance = maximum_difference(actual,old)
            @assert isfinite(distance)
            println(join((file,i,true,equal,distance),'\t'))
        end
        flush(stdout)
    end
end
allow_lost_particles() do
    control(CONFIG["backend"])
end
