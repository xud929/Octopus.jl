# U1 · Prepared CPU segments

Read every line of `src/tasks/turn_segments.jl:1–65,230–255`, `src/track/phase6d_track.jl:96–451` and `test/suite/large_lattice_execution.jl:1–532`. Compared those regions with `git diff b85044ca`. Source review only. No Julia commands, benchmarks or tests ran in this unit.

### LEAD U1-1 [Unconfirmed, confidence med] src/track/phase6d_track.jl:291
Claim: A prepared line held across a Julia method-world change could retain a positive proof after a native map acquires a widening overload.
Mechanism: `T !== proven_type && !_host_batches_preserve_type(ops, T, ctx)` skips fresh inference for the same coordinate type. The previous implementation inferred again. The example extends a native callable and reuses an internal prepared line. Whether a supported task can encounter this situation remains unchecked.
Repro: `julia --project=. -e 'using Octopus; O=Octopus; p=O.ResolvedCPUExecutionPolicy(1); c=TrackingContext(); m=compile_runtime(MarkerSpec()); n=O._HOST_FUSION_LIMIT+1; ops=ntuple(_->m,n); mk()=Phase6DRep([1.],ntuple(_->zeros(1),5)...); a,b=mk(),mk(); l=O._prepare_segment(a,ops,p,c); @assert l.proven_type===Float64; @eval (m::$(typeof(m)))(::TrackingContext,id::Int64,x::Float64,px::Float64,y::Float64,py::Float64,z::Float64,pz::Float64)=(BigFloat(x)+big(2.)^(-55),px,y,py,z,pz); O._track_prepared!(a,l,p,c,nothing); track!(b,ops,1,p,c); @show a.x b.x O._host_batches_preserve_type(l.ops,Float64,c)'` predicts `a.x[1] == 1.0`, `b.x[1] == Float64(1+n*big(2.)^(-55)) > 1.0` and a false fresh proof.

### LEAD U1-2 [Moderate, confidence med] src/track/phase6d_track.jl:425
Claim: Outside the change, pre-existing scalar fallback for repeated-index gathers can still race between logical workers.
Mechanism: `_host_coordinate_arrays_independent` rejects nonstrided gathers. `_track_cpu_host_scalar!` retains the worker count, so multiple indices can update the same physical `px` concurrently through `_track_cpu_one_batch!`. The gather test at `test/suite/large_lattice_execution.jl:306–321` uses one worker. Public support for parallel aliased storage remains unchecked.
Repro: `julia --project=. --threads=4 -e 'using Octopus; n=8192; ids=collect(1:n); fresh()=view(zeros(n),ids); m=compile_runtime(MarkerSpec()); ops=(compile_runtime(HKickerSpec(hkick=2.0^-20)),ntuple(_->m,Octopus._HOST_FUSION_LIMIT)...); for workers in (1,4,4); shared=zeros(1); rep=Phase6DRep(fresh(),view(shared,ones(Int,n)),ntuple(_->fresh(),4)...); track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=workers),context=TrackingContext()); @show workers shared[1] 2.0^-7; end'` predicts 0.0078125 serially and potentially less with four workers.

## Clean by inspection

- The per-call alias guard precedes proof reuse at `phase6d_track.jl:286–293`. Changed coordinate types, missing proofs and contextless execution still take the original checks. The new fixture checks independent → aliased → independent storage and final shared values for both static and programmed fields.
- `_host_batches_preserve_type` checks the actual map before consulting its per-type inference dictionary at `phase6d_track.jl:404–418`. `_long_turn_line` excludes opaque or oversized dynamic slots from caching at `turn_segments.jl:37–45`. The recursive type walk at `phase6d_track.jl:169–195` examines the supported physical wrappers. Slot refresh writes a typed `element` field.
- The luminous path stores `nothing` for the proof and retains its separate refresh and traversal at `turn_segments.jl:230–251`.

The new fixture refreshes at turn zero only. It does not exercise the second programmed kick, a changed coordinate type or a method-world transition. CUDA, external task lifecycle, public storage contracts and runtime measurements were outside this unit.

## Follow-up

U1 read `turn_segments.jl:1–68,233–258`, `phase6d_track.jl:96–458` and `large_lattice_execution.jl:496–570`. No execution or edits.

The world guard now drops the proof on a task-world mismatch. A retained line then repeats inference every turn until rebuilt. The suite fixture covers same-world reuse only. Both short-line paths and the scalar long-line path now serialize gathers, while independent scalar maps retain the requested workers. The new test checks all four length/context combinations and the exact sum. Injective gathers also serialize conservatively.

### LEAD U1-3 [Unconfirmed, confidence low] src/track/phase6d_track.jl:379
Claim: A representation whose `coordinate_arrays` method returns `nothing` could lose the previous scalar fallback.
Mechanism: `_track_cpu_host_plan!` still handles `arrays === nothing`, but `_host_particle_storage_independent` now passes that value into a loop. Preparation also calls `first(coordinate_arrays(rep))` at `turn_segments.jl:42`. Support for this representation is unverified.
Repro: `julia --project=. -e 'using Octopus; struct UnknownStorage end; Octopus.coordinate_arrays(::UnknownStorage)=nothing; @show Octopus._host_particle_workers(UnknownStorage(),Octopus.ResolvedCPUExecutionPolicy(4))'` predicts `MethodError` from iterating `nothing` instead of one worker.
