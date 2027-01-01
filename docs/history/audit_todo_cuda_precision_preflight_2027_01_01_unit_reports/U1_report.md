# U1 · Bare CUDA dispatch and precision admission

fd18126c7efa457b88603b09bf49f4df

Base `59c5f2f72a376f662d0cea48421b5bb5d8bdd0df`. Unix start `1798814280`, end `1798814396`. `date +%s`, `git rev-parse HEAD` and `git status -sb` confirmed the times, revision and clean detached checkout.

Read all of `src/track/phase6d_track.jl` with `nl -ba` and `sed`, including both host entry forms, draw checks, segment planning and launches. Used `src/policies/Policies.jl:644–655`, `test/suite/beam_core.jl:135–180` and `test/suite/turn_modulation.jl:1753–1775` for probe construction. Compared the historical lead in `docs/history/plan_step9c_2026_12_09_evidence/reports/AP_report.md:130–136`.

### LEAD U1-1 [Moderate, confidence high] src/track/phase6d_track.jl:1327

Claim: A Float16 representation and a Float64 noisy RF cavity reach CUDA segment planning without a precision refusal in all four tested line shapes.

Mechanism: The keyword route supplies a context at line 36. The draw guard at lines 541–555 sees no draw through the wrapper's nominal inner cavity. The resolved context-taking entry calls `_track_admitted!`, then `_cuda_preflight!`, then the planner at 1006. The fused thread check can compile a kernel at lines 961–963. The resolved contextless path at 1291–1293 also reaches planning. Neither path invokes the task precision check.

Repro: Run the probe below. All eight mixed cavity calls reach the planner sentinel. Replacing `track!(Probe{T}(),op,1,p,contexts...)` with `O._check_beam_eltype(op,T)` yields `ArgumentError` naming `ThinRFCavity`, `Float16` and `Float64` for all four shapes. The same task helper refuses `Float32` against `c` and accepts `Float64`.

### LEAD U1-2 [Moderate, confidence high] src/track/phase6d_track.jl:1293

Claim: The internal contextless resolved CUDA route also reaches planning for a Float16 representation and exciting Float64 radiation.

Mechanism: The contextless route checks the task requirement and aperture context, then calls the preflight directly. The elementwise walk builds a context at 992 and checks fused pieces at 1021 before the later `track!` reentry at 1249 can check their draw types. The public keyword route already checks draws at line 30.

Repro: The two contextless radiation inputs below reach the sentinel. Both context-taking controls give `ArgumentError` naming the counter RNG, Float16 and LumpedRad before planning. `_first_undrawable(r, Float16)` returns `(r, Float16)` and `_first_undrawable(c, Float16)` returns `nothing`.

## CPU probe and controls

Julia 1.12.4 with one thread, CUDA hidden and a private first depot. The process reported `Threads.nthreads() == 1` and `Octopus._HAS_CUDA == true`. Run with `CUDA_VISIBLE_DEVICES='' OPENBLAS_NUM_THREADS=1 julia --threads=1 --startup-file=no --project=. -e '<code>'`. The method on `Probe` stops at the first segment plan. No existing method is replaced.

```julia
using Octopus
const O = Octopus
struct Probe{T} end
Base.length(::Probe) = 1
O.coordinate_arrays(::Probe{T}) where {T} = ntuple(_ -> zeros(T,1), 6)
O._cuda_segment_plan(p::O.ResolvedCUDAExecutionPolicy, rep::Probe, elems, ctx) =
    error("reached planner")
c = compile_runtime(ThinRFCavitySpec{Float64}(197.0e6; strength=1.0e-4,
    phase=WhiteNoise(0.01;rng_id=21), gamma0=100.0))
d = compile_runtime(DriftSpec{Float16}(;L=0.5))
r = compile_runtime(LumpedRadSpec{Float64}(; damping_turns=(4000.0,4000.0,2000.0),
    beta=(0.8,0.072,90.0), alpha=(0.0,0.0,0.0),
    emit=(95.0e-6,8.5e-6,6.0e-2).^2 ./ (0.8,0.072,90.0)))
p = O.ResolvedCUDAExecutionPolicy(0,256,:auto)
@show Threads.nthreads() O._HAS_CUDA typeof(c) O._first_undrawable(c,Float16) O._first_undrawable(r,Float16)
for contexts in ((TrackingContext(),),()), (key,T,op) in (
    (:cavity,Float16,c), (:long,Float16,(ntuple(_ -> d,130)...,c)),
    (:nested,Float16,(d,(c,))), (:composite,Float16,O.CompositeLine((d,c))),
    (:matched,Float64,c), (:radiation,Float16,r),
    (:longrad,Float16,(ntuple(_ -> d,130)...,r)))
    print(key," context=",!isempty(contexts)," ")
    try
        track!(Probe{T}(),op,1,p,contexts...)
        println("success")
    catch e
        println(typeof(e)," ",first(sprint(showerror,e),125))
    end
end
```

Both matched Float64 controls reached the planner. The compiled cavity was a `TurnModulated` holding `ThinRFCavity{Symplectic6DMap, Float64}`. The probe tests host admission only. GPU hardware, actual device compilation, launch receipts, beam mutation and the suite were reserved for coordinator verification. No repository files changed.
