# registers / spills of the fused track kernel: args lattice model precision outdir
using Octopus
const O = Octopus
CUDA = O.CUDA
lat, model, prec, outdir = ARGS
ARGS2 = [lat, model, "cuda", "1024", "1", "1", prec]
empty!(ARGS); append!(ARGS, ARGS2)
src = read("/tmp/claude-octopus-s9b/R1/probes/cost.jl", String)
cut = findfirst("if backend == \"cpu\"", src)
include_string(Main, src[1:first(cut)-1])
mkpath(outdir)
dev = O._contract_rep_for_backend(beam(1024), CUDABackend)
CUDA.@device_code dir=outdir track!(dev, op, 1; policy=CUDAExecutionPolicy())
CUDA.synchronize()

ptxas = "/home/cfsd/dxu/.julia/artifacts/fa3b958ead91add96f0c6d67193b25bff9d59643/bin/ptxas"
cap = CUDA.capability(CUDA.device()); arch = "sm_$(cap.major)$(cap.minor)"
for f in readdir(outdir; join=true)
    endswith(f, ".asm") || continue
    occursin("cuda_track", read(f, String)) || continue
    out = read(pipeline(`$ptxas -v -O3 --gpu-name $arch $f -o $f.cubin`; stderr=stdout), String)
    regs = match(r"Used (\d+) registers", out); sp = collect(eachmatch(r"(\d+) bytes spill stores, (\d+) bytes spill loads", out))
    stk = match(r"(\d+) bytes stack frame", out)
    println("REGS ", lat, " ", model, " ", prec, " ", basename(f), " registers ", regs === nothing ? -1 : regs.captures[1],
            " spill stores/loads ", join([(m.captures[1], m.captures[2]) for m in sp], ";"), " stack ", stk === nothing ? -1 : stk.captures[1])
end
