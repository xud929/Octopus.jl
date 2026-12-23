# U3 report: generators, turn-value buffer, plan, commit and rollback

Independent audit of turn values, 2026-12-22, frozen tree 57fedefe.

## Region and provenance

Read in full: `src/knobs/turn_generators.jl`, `src/tasks/turn_buffer.jl`, `src/tasks/turn_plan.jl`,
`src/knobs/turn_values.jl` (for `delay`, the row and the fill). Read by function: in `src/tasks/Tasks.jl` the
public `execute!`, `_execute_tracking_with_cleanup!`, `_tracking_inputs`, `_execute_tracking_window!`,
`_execute_tracking_task!` (to the end of its turn loop and finalizers), the fast and large loops, `_runtime_entries`,
`_window_exit_reference`; in `src/tasks/strongstrong/interface.jl` the admission, `_run_strong_strong_window!`,
`_execute_strong_strong_task!`, `_refresh_collision_turn!`, `_rebind_collision_lines!` and the turn loop; in
`src/tasks/ExecutionMeasurement.jl` the copy rules and `_measure_task_copy`; `src/tasks/turn_record.jl` from line 90;
decisions D1, D2, D9, D13, section 4 and tests T1 to T17 of `docs/design/turn_values.md`; the generator, buffer,
delay and MPI paragraphs of `docs/public_api.md`. The stage audits were searched only after the leads below existed:
none of the leads is recorded there (the `:auto` refusal of U3-2 is recorded as intended behaviour).

Executed: probes p1 to p13 in `result/tva/probes/U3/`, outputs beside them. Oracles: per-turn replay with
plain static tasks built from numbers computed in the probe from `octopus_normal` keys, and a 256-bit recurrence.

## Leads

### LEAD U3-1 [Minor, confidence high] src/tasks/turn_buffer.jl:109-112, 133-137
Claim: The refusal "generator ... cannot restart after a gap" holds for one call only. It releases the ownership
claim, so the identical second call is accepted, and so is another task that was refused a moment before.
Mechanism: When a generator leaves the line for a completed window, `_commit_turn_streams!` drops its sequence while
`owner[]` keeps the task's token. When it returns with `start_turn=0`, `_reserve_generators!` throws because the token
is this task's and `committed` lacks the key. The cleanup `_discard_turn_streams!` then meets exactly its own release
condition (`key[] === streams.token && !haskey(streams.committed,key)`), written for a claim made by the failed window,
and sets `key[] = nothing`. The two cases cannot be told apart there. The message has no test (`grep "after a gap"
test` finds none).
Repro: `OCTO_UNIT=U3 /dev/shm/octo-tva/jl --project=. --threads=4 result/tva/probes/U3/p4_own.jl`, sections A, B and C
(p11 repeats it for `StrongStrongTask`, K 0 and `:auto`). Measured: 1st call refused, owner released `true`, 2nd call
`accepted`; other task before the refusal "already belongs to another task", after it `accepted`. Correct: both calls
answer alike, and a refused call leaves the claim as it found it. The numbers of the accepted run are those of a fresh
generator from turn zero, so no wrong value was seen; what fails is the one-owner rule of D2.

### LEAD U3-2 [Minor, confidence high] src/tasks/turn_buffer.jl:173-180
Claim: A single long `turn_value_buffer=:auto` window reserves the whole 64 MiB, and every other `:auto` window in the
process is then refused until it ends, whatever its size.
Mechanism: The width is `clamp(div(remaining,bytes),1,turns)`: the first window takes all that remains, leaving less
than one row. The second call has `remaining < bytes` with a nonzero reservation and throws. The public text says
"Concurrent automatic windows share this process budget" and does state the refusal; D9 promises "a minimum of one
row". In effect the option decides by start order which of two independent tasks can run at all.
Repro: `p4_own.jl` section G: with an 8-byte row and a window of 8,388,613 turns, a concurrent 10-turn `:auto` task
fails with "insufficient space for one row". `p12_autolock.jl`: 20 registers lock others out from 419,430 turns, 200
registers from 41,943. Expected from "share": the second window gets one row (or falls back to 0).

### LEAD U3-3 [Minor, confidence high] src/knobs/turn_generators.jl:59-64
Claim: The guard against an iterator that keeps its position in itself is one level deep; a wrapped `Stateful` or
`Channel` is accepted, and a retry after a failed window silently continues with skipped values.
Mechanism: The type test names `Base.Iterators.Stateful` and `AbstractChannel` themselves. A generator expression,
`Iterators.take`, `map` or `zip` over one passes `applicable(iterate, g)`. The rollback restores the returned state,
which does not hold the position. The documentation forbids it ("The iterator itself must stay unchanged"), so this is
an unguarded misuse of the same class the constructor refuses by name. `measure_execution`, which
promises not to advance the caller's position, consumes the caller's iterator as well.
Repro: `p5_math.jl`, "iterator protocol": `TurnValue((x for x in Iterators.Stateful(1e-3 .* (1:20))); ...)`, two turns,
a failed 3-turn window, retry. Measured rows `[0.005, 0.006, 0.007]`, correct `[0.003, 0.004, 0.005]`. The same for
`Iterators.take(Stateful)` and for a generator over a `Channel`. `p13_measure_stateful.jl`: after two turns the next
rows are `[0.003, 0.004]` without a measurement and `[0.015, 0.016]` after one that reported all variants matching.

### LEAD U3-4 [Minor, confidence high] src/knobs/turn_generators.jl:92-106; docs/public_api.md:1151-1155
Claim: `OrnsteinUhlenbeck` is described by its "stationary rms" with no word that the default start is not stationary,
so for a long correlation time the run never reaches `sigma`.
Mechanism: From `initial=0` the variance on turn n is `sigma^2 (1 - exp(-2(n+1)/tau))`. The recurrence is right; the
statement is incomplete. The neighbouring `PinkNoise` docstring does warn that its finite-run rms can differ.
Repro: `p10_misc.jl`: with the design note's own example value `tau=2e4`, the rms over the first 1000 turns is
0.218 sigma (formula 0.220). `p5_math.jl`, tau = 10, 20,000 streams: variance 0.179, 0.875, 1.013 at n = 0, 9, 59
(formula 0.181, 0.865, 1.000).

### LEAD U3-5 [Minor, confidence high] docs/design/turn_values.md:780
Claim: D13 (amended) promises `v.x` for named outputs; it does not exist.
Mechanism: `_turn_defaults` accepts only a tuple, `_fill_turn_source!` treats a `NamedTuple` result as one value, and
`TurnSource` defines no property access, so `v.x` reaches the struct's fields.
Repro: `p10_misc.jl`: `TurnValue(n -> (x=..,y=..); nominal=(x=0.,y=0.))` refused ("needs finite real values");
`v.x` gives `FieldError: type Octopus.TurnSource has no field x`. The public documentation promises only `v[i]`.

### LEAD U3-6 [Minor, confidence med] src/tasks/turn_buffer.jl:6-15 (outside the hypotheses)
Claim: `deepcopy(task)` of an executed task escapes the one-owner rule while its cached line is valid, then fails at
the next recompile.
Mechanism: `TurnSource` copies as itself, but the cached plan holds the bare source objects, which are copied together
with their owner refs, the task token and the committed table. The clone is therefore its own consistent owner. After
a recompile the clone's line supplies the original source, whose owner is unknown to the clone.
Repro: `p11_more.jl`, "a deep-copied task": clone and original both accepted and equal over two turns; after
`set_knob!` the clone is refused with "expected start_turn=0, got 5" while the original runs. Copying a task is not
documented, and the values seen were right.

### LEAD U3-7 [Minor, confidence high] src/tasks/RunArtifact.jl:2803-2804
Claim: An artifact written with a generator delay of 2^62 turns or more cannot be read or continued and is called
"torn or incompatible".
Mechanism: The check needs `s.delay isa Int`; the stored integer came back as `Int128`. `delay` and tracking accept
the lag. Delays up to 2^53+1 were read correctly; the exact threshold was not sought.
Repro: `p5_math.jl`, last section: `delay(RandomWalk(...), 2^62)`, windows 2 and 4, gives "invalid generator delay";
the same delay on a function source is read. Only an absurd lag reaches it.

## Clean, with the evidence

1. **Buffer (hypothesis 1).** K in {0, 1, 2, 3, 7, 8, 15, 16, 1e9, :auto} on 17 expressions over a table, two-output
   function, program, white, pink, OU (two labels), random walk, two-output iterator, TURN, delays 1, 3, 10 and
   nested, windows 1, 2, 5, 0, 7: coordinates bitwise equal to the static replay, recorded `hkick` equal to the
   independent numbers, all rows equal to K = 0 (p1). The same for `StrongStrongTask` with shared generators first
   read through a delay on beam 2, recording on and off (p2). Six repositions of a stateless line (p2). Float32 and
   Float64, CPU and CUDA, K in {0, 2, 7, :auto} (p9). Fast loop, 40 and 130 entries without artifact (p8). The first
   version of p1 tracked NaN and its negative control caught it; the repaired one and the others pass theirs.
2. **Receipts (7).** `turn_value_buffer`, `fills = cld(turns,K)`, `rows`, `bytes = rows*row_bytes` equal the hand count
   for each K and window, including the empty one. Reservation zero after every run and failure.
3. **Rollback (2).** Failures by a function, iterator, exhaustion, realiser, observer, action, observer prepare and
   finalize, line observer, line action, with `ErrorException` and `InterruptException`, at turns 0, 4, 9, from turn 0
   and turn 3, K in {0, 3, :auto} (p3). Checked after each: cursor, reference object, committed state, history, claims,
   reservation, guard, storage admission, plan row and cells, strong-beam fields (`last_luminosity` excepted, kept by
   design), artifact closed. The retry equals the uninterrupted run bitwise and records complete rows. Also: two beams
   with and without programs (p6), a failing output tail, an unwritable file, a ramp (p7), a recompile that throws
   inside a window (p8). Removing the copy at window entry turns p3 red (p3_control).
4. **Retunes.** Five knob moves in one buffered window, with a tape that grows, both task kinds, K in
   {0, 1, 2, 3, 7, 13, :auto}: fields equal the independent numbers, the iterator called once per turn (p8). One
   programmed and one plain beam sharing a generator, either side, or a beam without a plan (p11).
5. **Ownership and order (3, 4).** Second task, dead first task, nested task, `turns=0` first (no claim), start at a
   nonzero turn, generator added after static windows: refused or accepted as documented. `measure_execution` before and
   in the middle changes neither state nor claim, and the later run equals an unmeasured one (p4). Concurrent tasks on
   two threads equal their serial runs (p4). Starting again from turn zero with the same task needs a new generator put
   on the spec; with the same `rng_id` it reproduces the first run bitwise (p8). Neither the refusal nor the
   documentation names that remedy.
6. **Mathematics (5).** OU against 256 bits for tau from 5e-324 to floatmax: worst relative error 8e-14, relative to
   small values of x. Underflow at tau = 1e-3 with sigma = 0 is `exp(-1000)`. Lag-4 correlation 0.672 against 0.670.
   Walk variance (n+1) sigma^2. A seed changed between windows survives a failed window and is recorded (p10).
7. **Delay (6).** Every source kind, spectral and correlated included, nominal before the lag, exact at the last covered
   row and refused one past it; one output of a pair, nested, relabelled views, lag 0, negative, Bool, overflow (p5, p11).
8. **Iterators (8).** End at the window end with read-ahead, state mutated in place or aliasing the iterator's buffer,
   changing value types, exhaustion, `repeated`, `cycle`, `accumulate`, `drop`: right values. A reused array as the
   value, a changing state type and a Bool are refused by name (p5).
9. **Tests T3, T5, T8.** The T3 testset asserts finiteness, an independent recurrence and the calls, not only equality
   between buffers. T5 has generators in `test/mpi_program_check.jl` and `test/mpi_seam_check.jl` (located, not run).
   T8's cases for this region exist, except the gap refusal of U3-1 and the "source identity changed" refusal of
   `turn_buffer.jl:373`, which no test names.

## Unchecked

- More than one MPI rank: the votes in `_agree_turn_window!` and `_agree_turn!` were read, not run (another region).
- Rollback on CUDA; only the value sweep ran there.
- A real write failure inside an open HDF5 file; an injected exception in the last writer stood in for it.
- An interrupt between `_commit_turn_streams!` and `task.next_turn[] = next_turn` (two adjacent statements, by reading).
- The suite's testsets were read, not executed.
