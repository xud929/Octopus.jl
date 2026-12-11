# Plan step 9d, the coordinator (review lead R2-10): does tracking or a recompile advance the world counter, which a
# memo keyed on the world would read as "a formation may have been redefined"?
using Octopus
const O = Octopus
w() = Base.get_world_counter()
B = SBendSpec(L = 1.0, angle = 0.2, k1 = 0.1, nst = 4, integrator_order = 4)
Q = QuadrupoleSpec(L = 0.3, k1 = 1.2, nst = 4, integrator_order = 4)
line = BeamLine("C", Q, DriftSpec(L = 0.5), B, DriftSpec(L = 0.5))
op = compile_runtime(line)
b = O._contract_default_initial_rep(1000, Float64)
track!(b, (op,), 2; policy = CPUThreadsExecutionPolicy())
w0 = w(); track!(b, (op,), 2; policy = CPUThreadsExecutionPolicy()); println("CPU track: world advanced by ", w() - w0)
w0 = w(); op2 = compile_runtime(line); println("recompile: world advanced by ", w() - w0)
if O.CUDA.functional()
    pol = CUDAExecutionPolicy()
    d = O._contract_rep_for_backend(O._contract_default_initial_rep(1000, Float64), CUDABackend)
    track!(d, op, 2; policy = pol)
    w0 = w(); track!(d, op, 2; policy = pol); println("CUDA track (warm): world advanced by ", w() - w0)
    w0 = w(); track!(d, compile_runtime(line), 2; policy = pol); println("CUDA track after recompile: world advanced by ", w() - w0)
end
