# Registers, stack and spills of the fused track kernel(s) of a lattice (plan step 9d unit SD), after
# profiling/gpu_element_survey.jl's method: the PTX of every kernel compiled for one pass
# (`@device_code_ptx dump_module=true`), the `cuda_track_*kernel*` modules assembled by CUDA.jl's own
# ptxas (CUDA_Compiler_jll) with `-v -O3 --gpu-name sm_XY`.
# args: lattice (dba|cell|esr) model (exact|dk) precision (f64|f32) outdir
using Octopus
const O = Octopus
CUDA = O.CUDA
lat, model, prec, outdir = ARGS
ARGS2 = [lat, model, "cuda", "1024", "1", "1", prec]
empty!(ARGS); append!(ARGS, ARGS2)
src = read("/tmp/claude-octopus-s9d/SD/probes/cost.jl", String)
cut = findfirst("if backend == \"cpu\"", src)
include_string(Main, src[1:first(cut)-1])
mkpath(outdir)
dev = O._contract_rep_for_backend(beam(1024), CUDABackend)
io = IOBuffer()
CUDA.@device_code_ptx io=io dump_module=true track!(dev, op, 1; policy=CUDAExecutionPolicy())
CUDA.synchronize()
ptx = String(take!(io))
parts = split(ptx, r"(?m)^(?=// PTX CompilerJob of MethodInstance for )")
mods = [String(p) for p in parts if startswith(p, "// PTX CompilerJob") && occursin(r"cuda_track_\w*kernel", first(split(p, '\n'; limit=2)))]
jll = only(m for m in Base.loaded_modules_array() if nameof(m) === :CUDA_Compiler_jll)
ptxas = Base.invokelatest(getfield(jll, :get_ptxas_path))
cap = CUDA.capability(CUDA.device()); arch = "sm_$(cap.major)$(cap.minor)"
for (i, m) in enumerate(mods)
    path = joinpath(outdir, "$(lat)_$(model)_$(prec)_$(i)")
    write(path * ".ptx", m)
    log = IOBuffer()
    run(pipeline(`$ptxas -v -O3 --gpu-name $arch $(path).ptx -o $(path).cubin`; stdout=log, stderr=log))
    v = String(take!(log))
    write(path * ".ptxas_v.log", v)
    grab(re) = (mm = match(re, v); mm === nothing ? -1 : parse(Int, mm.captures[1]))
    total_of(re) = sum((parse(Int, mm.captures[1]) for mm in eachmatch(re, v)); init=0)
    println("REGS ", lat, " ", model, " ", prec, " kernel ", i, " of ", length(mods), " registers ", grab(r"Used (\d+) registers"),
            " stack ", grab(r"(\d+) bytes cumulative stack size"), " frame ", grab(r"(\d+) bytes stack frame"),
            " spill stores ", total_of(r"(\d+) bytes spill stores"), " spill loads ", total_of(r"(\d+) bytes spill loads"))
end
