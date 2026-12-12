# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_cuda_arm.jl <Float64|Float32> (reviewer RV, 2026-12-12):
# does the reader's CUDA arm run on the device for every instance of the set? The reader compares CPU against CUDA (G)
# without asserting what the CUDA arm's run recorded. Per instance (`arms = :both` rows), the CUDA arm's one-turn run
# as the reader makes it (`_rounding_series` with the CUDA policy, 16 particles) inside an execution audit: the counts
# of the device launch receipts (`:cuda_fused_launch`, `:cuda_weak_strong_launch`, and any other consumer recorded
# with the CUDA backend) and of the CPU plan receipt (`:cpu_tracking_plan`). An instance with no device launch, or with
# a CPU plan under the CUDA policy, is printed FLAG.
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), $(T), threads $(Threads.nthreads())")
O._contract_backends_available(CUDABackend)[1] || error("CUDA not functional")
cuda = O._contract_policy(CUDABackend)
inst = with_logger(() -> O._rounding_instances(T), NullLogger())
base = O._contract_default_initial_rep(16, T)
nflag = 0; nrun = 0
t0 = time()
for r in inst
    r.arms === :both || continue
    audit = O.ExecutionAudit()
    err = nothing
    with_logger(NullLogger()) do
        O.with_execution_audit(audit) do
            try
                O._rounding_series(r.element, cuda, base, 1)
            catch e
                err = e
            end
        end
    end
    global nrun += 1
    counts = Dict{Symbol,Int}()
    cudakinds = Set{Symbol}()
    for rc in O.execution_receipts(audit)
        counts[rc.consumer] = get(counts, rc.consumer, 0) + 1
        rc.backend === CUDABackend && push!(cudakinds, rc.consumer)
    end
    launches = sum(get(counts, c, 0) for c in (:cuda_fused_launch, :cuda_weak_strong_launch); init=0)
    cpuplan = get(counts, :cpu_tracking_plan, 0)
    flag = err !== nothing || launches == 0 || cpuplan > 0
    global nflag += flag
    if flag
        @printf("FLAG %-80s launches %d, cpu plans %d, CUDA receipts %s%s\n", r.label, launches, cpuplan,
                join(sort!(string.(collect(cudakinds))), ","), err === nothing ? "" : " THREW " * first(sprint(showerror, err), 200))
    end
    flush(stdout)
end
@printf("# %s: %d instances on both arms run, %d flagged, %.1f min\n", T, nrun, nflag, (time() - t0) / 60)
