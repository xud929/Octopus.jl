# Isolate the CPU cached wavefront case from the existing scheduling driver.
# Start at the project root. Use --project=<tree> --threads=4 on the same cores.
# Record 2-turn windows including file output, excluding cloning and checks.
using Octopus, SHA
import CUDA
driver = abspath("profiling/benchmark_strong_strong_pic.jl")
text = read(driver, String)
a = first(findfirst("const PROJECT_ROOT =",text))
b = first(findfirst("function coordinate_error",text))
include_string(Main,text[a:b-1],driver)
function trial(path)
    @assert (N_MACRO,NSLICES,GRID_SIZE,TURNS,Threads.nthreads()) == (20000,15,128,2,4)
    point = only(filter(x -> x.batch_mode == :wavefront && x.green_cache, CPU_CONFIGS))
    base = make_base_beams()
    task = make_task(point,path)
    audit = with_execution_audit() do
        execute!(task, map(clone_cpu,base)...; turns=1)
    end
    schedule = only(r.values for r in execution_receipts(audit) if r.consumer == :pic_pair_schedule)
    @assert schedule.pair_workers==4 && schedule.batch_mode==:wavefront && schedule.pairs==225
    println("source\t",pathof(Octopus),"\t",VERSION,"\t", schedule)
    for j=0:11
        beams = map(clone_cpu,base)
        timed = @timed execute!(task, beams...; turns=TURNS)
        rows = read(TaskOutput(path),:pic_mesh_cells)
        @assert rows.solves == rows.cached_solves == [450,450]
        digests = [bytes2hex(sha256(reinterpret(UInt8,reduce(vcat,coordinate_arrays(b.rep))))) for b in beams]
        println(join(("sample", j, timed.time, timed.bytes, read_last_luminosity(path), digests...), '\t'))
    end
end
mktempdir() do dir
    trial(joinpath(dir,"task.h5"))
end
