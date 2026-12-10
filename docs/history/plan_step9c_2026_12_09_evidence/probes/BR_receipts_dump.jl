# Dump the :beam_initialization receipts (repr, type-exact) and the coordinate digests of every beam form,
# both precisions, CPU (and CUDA when ARGS[2] == "cuda"), to ARGS[1]. Run on the base tree and the BR tree; diff.
using Octopus, Random, SHA
const OUT = ARGS[1]
const CUDA_ON = length(ARGS) >= 2 && ARGS[2] == "cuda"
io = open(OUT, "w")
digest(b) = bytes2hex(sha256(reinterpret(UInt8, vcat((Array(a) for a in coordinate_arrays(b))...))))
function dump(label, f)
    set_global_rng!(seed=0x5eed, method=:philox)
    reset_rng_id_counter!(1000)
    holder = Ref{Any}()
    audit = with_execution_audit() do
        holder[] = f()
    end
    rs = filter(r -> r.consumer === :beam_initialization, execution_receipts(audit))
    println(io, label, " | backend=", [r.backend for r in rs], " | ", repr([r.values for r in rs]), " | ", digest(holder[]))
end
o = LinearOptics(; beta=(0.6, 0.4, 2.0), alpha=(0.1, -0.2, 0.0), R=(0.01, 0.02, -0.03, 0.04), eta=(0.001, 0.0, 0.002, 0.0), zeta=(0.1, 0.01, 0.0, 0.0))
backends = CUDA_ON ? (CPUThreadsBackend, Octopus.CUDABackend) : (CPUThreadsBackend,)
for B in backends, T in (Float32, Float64)
    tag = "$(nameof(B)) $(T)"
    dump("$tag gaussian default", () -> Beam(64, B, T))
    dump("$tag gaussian emit", () -> Beam(64, B, T; beta=(0.5, 2.0, 3.0), alpha=(0.1, -0.2, 0.3), emit=(1e-9, 2e-9, 3e-6)))
    dump("$tag gaussian optics", () -> Beam(64, B, T; optics=o, emit=(1e-9, 2e-9, 3e-6), initial_offset=(1e-4, 0, -2e-4, 0, 0.01, 1e-5)))
    dump("$tag gaussian maps", () -> Beam(64, B, T; coupling=(0.01, 0.02, -0.03, 0.04), mode=XY_MODEB, eta=(0.001, 0.0, 0.002, 0.0), zeta=(0.1, 0.01, 0.0, 0.0), emit=(1e-9, 2e-9, 3e-6)))
    dump("$tag gaussian R", () -> Beam(64, B, T; R=(0.01, 0.02, -0.03, 0.04)))
    dump("$tag gaussian cutoff 3.3", () -> Beam(64, B, T; cutoff=3.3))
    dump("$tag gaussian cutoff Inf", () -> Beam(64, B, T; cutoff=Inf))
    dump("$tag gaussian rng_id", () -> Beam(64, B, T; rng_id=77, reference=ReferenceParticle(charge=1, mc2=938.272e6, E0=100e9), npart=1e11))
    dump("$tag gaussian flat", () -> Beam(64, B, T; charge=-1, mc2=EMASS_EV, E0=10e9))
    B === CPUThreadsBackend && dump("$tag gaussian xoshiro", () -> Beam(64, B, T; rng=Xoshiro(3)))
    dump("$tag uniform", () -> Beam(64, B, T; distribution=:uniform, lower=(-1, -1, -1, -1, -1, -1), upper=(1, 1, 1, 1, 1, 1)))
    dump("$tag uniform rng_id", () -> Beam(64, B, T; distribution=:uniform, lower=(-1, -1, -1, -1, -1, -1), upper=(1, 2, 3, 4, 5, 6), rng_id=0x55))
    B === CPUThreadsBackend && dump("$tag uniform xoshiro", () -> Beam(64, B, T; distribution=:uniform, lower=(-1, -1, -1, -1, -1, -1), upper=(1, 1, 1, 1, 1, 1), rng=Xoshiro(4)))
    dump("$tag grid size", () -> Beam(B, T; lower=(0, 0, -1, 0, 0, 0), upper=(1, 0, 1, 0, 0, 0), grid_size=(3, 1, 4, 1, 1, 1)))
    dump("$tag grid step", () -> Beam(B, T; lower=(0.0, 0, 0, 0, 0, 0), upper=(0.3, 0, 0, 0, 0, 0), grid_step=[0.1, 0, 0, 0, 0, 0]))
    dump("$tag mp", () -> Beam(64, MultiProcessExecutionPolicy(), T; emit=(1e-9, 2e-9, 3e-6)))
    dump("$tag policy", () -> Beam(64, CPUThreadsExecutionPolicy(threads=2), T; emit=(1e-9, 2e-9, 3e-6)))
end
close(io)
println("wrote ", OUT)
