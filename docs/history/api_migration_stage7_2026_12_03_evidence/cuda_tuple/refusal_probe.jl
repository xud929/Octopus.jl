#=
API migration stage 7, matrix row 22 (coordinator ruling 53; plan D7-9): the 1024-operation heterogeneous CUDA
fixture of the stage-0 performance arm, rebuilt exactly as `validation/api_migration_preservation.jl` builds it
(`perf_task`: `make_beam(T, 1, n)` with the instrument's optics point and sizes, the eight-type cycle
Drift/ThinQuadrupole/ThinSextupole/Marker/XYCoupling/MomentumDispersion/CrabDispersion/ChromaticityKick repeated
to 1024 entries, `TrackingTask(elems; policy, loss_report=false)` under `CUDAExecutionPolicy(launch=CUDALaunchConfig(
threads=128))`, the stage-0 arm's n = 4097, seed 123456789 Philox), compiled and bound, then executed once per
precision. The refusal's text and its two payload numbers are recorded beside the stage-0 numbers (Float32 35.242 KiB,
Float64 66.242 KiB, against the 31.996 KiB limit of sm_89 / PTX 9.0), with the coordinates and `next_turn`
checked unchanged as the stage-0 instrument checked them. Reported, not judged: the neighbour question is stage 6's
fourth `TurnModulated` field (none of the eight kinds is wrapped, so the payload should be the stage-0 one).
Run: julia --project=. --threads=4 result/api_migration_2026_12_01/stage7/cuda_tuple/refusal_probe.jl <out-dir>
=#
using Octopus, CUDA, SHA, TOML
CUDA.functional() || error("CUDA requested but unavailable")
const OUT = abspath(isempty(ARGS) ? "result/api_migration_2026_12_01/stage7/cuda_tuple/out" : only(ARGS)); mkpath(OUT)
const POLICY = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128))
const SEED = 123456789
const N = 4097
const COUNT = 1024
const STAGE0 = Dict("Float32" => (payload_kib = 35.242, limit_kib = 31.996), "Float64" => (payload_kib = 66.242, limit_kib = 31.996))
optics(T, which) = LinearOptics{T}(; beta=(2,4,8),alpha=(0.125,-0.25,0.0625),R=(0.03125,0.015625,-0.0078125,0.0625),
        zeta=(0.001,-0.002,0.0005,-0.00025),eta=(0.003,-0.001,0.002,0.0005),mu=(0,0,0),frame=:fixture)
function make_beam(T,which,n;policy=POLICY)
    ref=which==1 ? ReferenceParticle(:proton;E0=275e9) : ReferenceParticle(:electron;E0=10.123e9)
    sig=which==1 ? (2.0^-10,2.0^-11,2.0^-6) : (2.0^-11,2.0^-12,2.0^-7)
    Beam(n,policy,T; reference=ref,npart=which==1 ? 6.881e10 : 1.7203e11,
         optics=optics(T,which),sigma=sig,rng_id=UInt64(81000+which))
end
host_arrays(beam) = map(a -> Array(a), coordinate_arrays(beam))
# The instrument's own helper (validation/api_migration_preservation.jl, `compile_bind!`): compile and bind a task's
# runtime under the beam's strong-beam factors, as the stage-0 arm did before its first execute.
function compile_bind!(task, beams)
    Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS => Octopus._strong_beam_factors(only(beams))) do
        Octopus._runtime_entries(task, only(beams).rep)
    end
end
digest(arrays) = (io = IOBuffer(); foreach(a -> write(io, reinterpret(UInt8, a)), arrays); bytes2hex(sha256(take!(io))))
function perf_task(T; policy=POLICY)
    set_global_rng!(seed=SEED, method=:philox)
    b = make_beam(T, 1, N; policy)
    cycle = (DriftSpec{T}(L=0.01), ThinQuadrupoleSpec{T}(k1l=1e-5),
             ThinSextupoleSpec{T}(k2l=1e-5), MarkerSpec(numeric_type=T),
             XYCouplingSpec{T}(r1=1e-5), MomentumDispersionSpec{T}(eta1=1e-4),
             CrabDispersionSpec{T}(zeta1=1e-4), ChromaticityKickSpec{T}(xi=(1e-4,2e-4),beta=(2,4,8)))
    elems = ntuple(i -> cycle[mod1(i, length(cycle))], COUNT)
    TrackingTask(elems; policy, loss_report=false), (b,)
end
results = Dict{String,Any}()
for T in (Float32, Float64)
    task, beams = perf_task(T)
    compile_bind!(task, beams)
    initial = map(host_arrays, beams)
    outcome = try
        execute!(task, beams...; turns=1, start_turn=0); CUDA.synchronize()
        (; status = "executed", error = "none", payload_kib = NaN, limit_kib = NaN)
    catch err
        message = sprint(showerror, err)
        m = match(r"([0-9.]+) KiB exceeds the ([0-9.]+) KiB limit", message)
        refused = occursin("Kernel invocation uses too much parameter memory", message)
        (; status = refused ? "refused_cuda_parameter_limit" : "other_error", error = join(first(split(message, '\n'), 2), '\n'),
           payload_kib = m === nothing ? NaN : parse(Float64, m.captures[1]), limit_kib = m === nothing ? NaN : parse(Float64, m.captures[2]))
    end
    after = map(host_arrays, beams)
    unchanged = all(all(isequal(a, b) for (a, b) in zip(x, y)) for (x, y) in zip(initial, after))
    s0 = STAGE0[string(T)]
    row = Dict("precision" => string(T), "n" => N, "operations" => COUNT, "status" => outcome.status, "error" => outcome.error,
               "payload_kib" => outcome.payload_kib, "limit_kib" => outcome.limit_kib,
               "stage0_payload_kib" => s0.payload_kib, "stage0_limit_kib" => s0.limit_kib,
               "payload_equals_stage0" => outcome.payload_kib == s0.payload_kib, "limit_equals_stage0" => outcome.limit_kib == s0.limit_kib,
               "next_turn" => task.next_turn[], "coordinates_unchanged" => unchanged,
               "initial_digest" => digest(initial[1]), "after_digest" => digest(after[1]),
               "device" => CUDA.name(CUDA.device()), "driver" => string(CUDA.driver_version()), "runtime" => string(CUDA.runtime_version()),
               "source" => pathof(Octopus))
    results[string(T)] = row
    println("CUDA-TUPLE-PROBE precision=$(T) status=$(outcome.status) payload_kib=$(outcome.payload_kib) limit_kib=$(outcome.limit_kib) stage0_payload_kib=$(s0.payload_kib) stage0_limit_kib=$(s0.limit_kib) payload_equals_stage0=$(row["payload_equals_stage0"]) next_turn=$(task.next_turn[]) coordinates_unchanged=$(unchanged)")
    flush(stdout)
end
open(io -> TOML.print(io, results; sorted=true), joinpath(OUT, "refusal_probe.toml"), "w")
println("CUDA-TUPLE-PROBE COMPLETE ", joinpath(OUT, "refusal_probe.toml"))
