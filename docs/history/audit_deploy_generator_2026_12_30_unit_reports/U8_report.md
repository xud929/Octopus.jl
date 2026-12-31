02f4e4e68a8d40799baa4a581b8bb7cf

## U8 · Task 71.8

Unix start 1798678076, end 1798678125. Clean `43fc9b6b0dcd58b15ee12134a524c61d09d6af65` at both checks. Read `src/tasks/turn_buffer.jl` lines 1–442 in full against `docs/design/turn_values.md` D2, `docs/public_api.md` lines 1296–1367 and the December 22 U3-6 report. Static review only. All predictions below await execution.

### LEAD U8-1 [Minor, confidence med] src/tasks/turn_buffer.jl:75
Claim: An executed task’s deepcopy may accept a cached continuation but refuse the same continuation after recompilation.
Mechanism: `_bind_generator!` looks up `s.owner` by identity. If the cached source, owner ref, token and committed key copy together, the clone satisfies both checks at lines 117–122. A recompile restoring the original declaration supplies a different key, so lines 78–82 expect turn zero before checking ownership. The source-copy behavior is a cross-file premise from U3-6.
Repro: Run `julia --project=. -e 'using Octopus; p=CPUThreadsExecutionPolicy(turn_value_buffer=7); b=Beam(64,p,Float64;rng_id=43); g=TurnValue((i*1e-6 for i in 1:20);name="u8",nominal=0.0); l=BeamLine("u8",CorrectorSpec(hkick=g),DriftSpec(L=0.2)); t=TrackingTask(l;policy=p); step(q,n)=execute!(q,b;turns=n); step(t,3); c,lc=deepcopy((t,l)); h(q)=only(values(q.turn_streams.committed)); step(c,2); @show h(c).next h(t).next h(c).source.owner===h(t).source.owner; step(t,2); @show h(c).history h(t).history; lc[2].x_offset=1e-5; step(c,1)'`. Predict `(5,3,false)`, both last samples `5e-6` to floating-point rounding, then `expected start_turn=0, got 5` if the placement edit invalidates the cache. Confirm the rebuild or use U3-6’s `set_knob!` trigger. Repeat original-first and with buffer 0.

## Controls and clean paths by inspection

- Lines 44–71 copy history and iterator state before advancing. Multiple readers at one turn reuse one sample. Check delayed outputs for lag 2 after three initial rows. The next two delayed values should be `2e-6, 3e-6`.
- Lines 113–165 check all pending owners before claiming and release only newly claimed keys. After two failed clone continuations, verify the original key still holds its token, both committed positions are unchanged, and the original produces `6e-6` next. Retry the clone at `start_turn=0` to exercise the foreign-owner refusal separately.
- Lines 204–222 rebuild bindings at each window. Lines 420–432 carry the existing sequence across an in-window retune after checking source identity. The coordinator should distinguish those paths from a between-window cache miss.

No Julia, GPU, MPI, suites or cross-file implementation checks ran under this unit’s read-only scope. No alias, reset or foreign-owner release was established.
