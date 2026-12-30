# Dispatch, inference and allocation

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0889 -->
## A type inner code dispatches on is a bad thing to wrap

- The multi-process policy was designed as a wrapper around
  `ResolvedCPUExecutionPolicy` and an unwrap at "the task drivers"; an
  adversarial read of the draft found the public keyword `track!` entry
  resolves and passes the resolved object positionally into a method typed on
  the concrete CPU type, so the published entry point would have thrown a
  `MethodError` (2026-09-04, step 2). Eight methods and the worker-count
  accessor dispatch on that type and four call sites pass it on. A SLOT on the
  existing type instead of a wrapper around it made "at one rank nothing
  changes" true by construction rather than by an argument that had to be
  right at every site.
- Resolution must stay pure. `configuration_report` resolves a policy only to
  describe it and the strong-strong task resolves once per beam, so a side
  effect at resolution (initialising MPI) fires when someone asks a question.
  Side effects belong at activation, which happens once, where the run
  actually begins.
- A package extension must ADD a method, never redefine one its parent
  already defined for the same signature -- that fails to precompile. Core
  declares the fallback on `::Any` (or on `::Nothing` for the communicator
  argument) and the extension the specific method; the dispatch, not a
  mutable hook, is what selects it.
- The docstring-detachment trap fired twice more in one session (2026-09-04,
  a third and fourth time overall): a new documented method inserted ABOVE an
  existing `function` line lands between that function and ITS docstring, and
  the module refuses to load with "cannot document the following expression".
  The rule that survives both: insert a documented method after its
  neighbour's `end`, or before its neighbour's DOCSTRING -- never between a
  docstring and the signature it belongs to.
- An accessor that reads the policy in force reports the single-process answer
  outside an execution scope, which is correct and is also how a multi-rank
  instrument came to label every line rank 0. An instrument that identifies
  ranks should read the communicator, not the policy, and should read it after
  the run has initialised MPI rather than at load time.

<!-- L1208 -->
## A cache keyed by a quantity that changes every turn is a leak with a long fuse

The multi-process migration kept its send and receive matrices in a dictionary
keyed by shape, "because between the turns of a run their shapes repeat"
(`history/multi_process_exchange_leak_2026_11_23.md`). The plane and record
buffers beside it do repeat; the migration's column count is the number of
particles changing slice that turn, which never does, so every turn added a
matrix that nothing released. Every test the project runs is a few turns long,
and every one was green. The owner's 64-rank, 512 GB Perlmutter job was killed
between turns 4000 and 4999, after 2.5 hours, 1296 times over had the queue
not been cancelled.

Three habits follow. A process-lifetime cache is bounded BY CONSTRUCTION — a
fixed key set, a high-water mark that grows in place, or an eviction rule —
and its key never includes a per-turn quantity; the review question for every
`get!` on a global `Dict` is "what varies in this key, and how often". A code
path meant to run for 10^5 turns is measured for 10^2 to 10^3 of them with the
resident memory of every rank sampled over time before a production campaign;
a flat line is the receipt, a slope is a defect whatever the suite says. And
a memory diagnosis is a short decision tree, not a reading exercise: the slope
per turn per rank; a heap-hint A/B (the same peak means retention, not
garbage); a one-rank control (flat means the multi-process path); the live
heap after full collections (rising means Julia objects, not a C library);
then every process-lifetime cache reported at exit, which names the object.
The reading done first attributed the growth to the GC and to the Green cache,
both wrong; the five measurements took an evening.

<!-- L1794 -->
## A per-index type that rests on constant propagation is a type stability nobody promised

The crab cavity's realisation built its per-slot draws with `ntuple(i ->
_turn_offset(rules.phase[i], ctx, i, T), Val(N))`. On a homogeneous
container (every slot a `WhiteNoise`) `rules.phase[i]` has one concrete type
for any `i`, and the suite's zero-allocation pin, measured on exactly that
fixture, stayed green from stage 1 through the recorder batch. On a MIXED
container (`nothing` beside a rule, or a `PinkNoise`, whose loop keeps the
closure from being inlineable) the index-typed `getindex` infers a `Union`,
and the one thing that could have resolved it -- constant propagation of the
literal index into the closure -- is a heuristic Julia skips when the
closure's inferred body is not inlineable. The draws tuple and the successor
container inferred as `Union`s, and every `realize`, `update` and
`update_line` on such an element allocated: 336 / 640 B per `realize` /
`update` on the main checkout, 688 / 720 B with the recording hook, 14400 B
per turn on a 40-element line (review F1 of the recorder batch, 2026-10-15;
the numbers in `design/turn_modulation.md`, section 7). The reviewer found
it by running the mixed shapes; the pin could not, because its fixture never
exercised per-index inference -- the "A check must be able to fail" family,
in the costume of a fixture where the defect has nothing to act on.

Rules adopted: when a tuple's per-index type matters, unroll with LITERAL
indices (a `@generated` body, the `fusedTrack` precedent; `_slot_draws` in
`src/elements/turn_modulated.jl`) rather than through an `ntuple` closure,
and say in the docstring that inference alone, not constprop, makes it
stable; `Base.map` over tuples is type-stable the same way but takes a
`Vector{Any}` path from 32 entries on (592 B at exactly 32, 0 at 31 --
"longer than 32" in the design note was off by one); an allocation pin on a
container type covers the MIXED shapes, since the homogeneous one is the
shape that cannot fail.

<!-- L1864 -->
## A runtime walk over a heterogeneous isbits tuple copies the tuple per step

The compiled line is an isbits tuple whose elements have different types.
Two innocent-looking idioms on it allocate a copy of the WHOLE tuple at every
step: `for entry in entries` (the iterator's `getindex` with a runtime index
boxes the element, and for a tuple of mixed isbits types the boxed value is
the tuple itself) and `blocks[j]` with a runtime `j` on a tuple of mixed
blocks (a copy of the block, its own entries tuple inline). The 2026-10-16
crab-noise neighbour audit measured the general turn loop's plan key at about
200 kB per turn on a 40-element line of eight types, quadratic in the line
length, and the strong-strong loop at 713 kB per turn against 226 kB for a
one-type pair; `get!(dict, key) do ... end` added a copy of the captured
tuple per turn. The fixes are structural, not clever: resolve what the turn
loop needs from the tuple ONCE (the hook entries, per `execute!` or per block
compilation), index with literal positions through a `@generated` unroll
(`_update_line_unrolled`), store per-block runtime data in a `Vector` so a
turn reads a pointer, and probe caches with `get` / `setindex!`. The pin that
catches a regression is the slope of `@allocated execute!` between two turn
counts on a heterogeneous line against the same line's fast path, which
cancels the once-per-call walks and the per-element thread overhead; a pin on
a one-element line, or one that compares an option on against off on the same
loop, cancels the defect with the noise.

<!-- L1951 -->
## A new case in an accessor's return is a rename for its callers

The shard option's core commit (5e91b99, 2026-11-23) taught `_mp_first_chunk`
and `_mp_local_chunks` a third case: under a balanced shard that is not
chunk-aligned they return `1` and `64`, meaning "no global position, chunk
the local range". Their only three callers, the weak-strong luminosity loops
of `_track_thin_strong_beam!`, `_track_gaussian_strong_beam!` and
`_track_fused_luminous!`, read those two numbers as a position on the GLOBAL
grid and subtracted the shard offset, exactly what the comment above each
loop argued for ("the local partition IS the global one"). At three balanced
ranks every rank walked all 64 global chunks minus its own offset:
`BoundsError ... at index [-84]`, found by the batch's tests unit in the MPI
child, not by the core commit's own checks, which exercised the strong-strong
path (it chunks the local range everywhere and never read the accessors).
The invariant says to grep `src/` when a symbol, arity or launch site
changes; here the symbol and arity did not change, its MEANING did, for one
case the callers could not know about. Treat a new case in a return value as
a rename: walk every caller before committing, and prefer a helper that
returns what the callers need (local bounds) over two numbers they must
interpret. The fix (`_mp_chunk_grid`, `_mp_chunk_local_bounds`; d11c25b)
made the local-bounds rule one function and left the callers nothing to
interpret.

<!-- L2610 -->
## A new input type at an entry point is a method on every helper that dispatches on the old ones

The machine description's stage 2 (2026-11-25, record
[`history/machine_description_stage2_2026_11_25.md`](../history/machine_description_stage2_2026_11_25.md))
let `analyze` and `one_turn_matrix` take a `Lattice` by forwarding ONE method,
`_linearizable(::Lattice)`, to the line. The matrix came out bitwise the
line's and the example's one-turn-matrix fingerprint still moved: the
`LinearizedMap` provenance read `source_kind = :callable`, `source =
"Lattice"`, because the two describers beside the forward, `_describe_map`
and `_source_kind`, kept their generic fallbacks. Nothing failed; a label was
wrong, and only a fingerprint that hashed the provenance beside the numbers
saw it. The same shape sat in the stage's own tripwire: the numeric-type
check re-derived `numeric_type(spec)`'s fold with the lattice's type as the
floor where the compile uses `Float64`, so a Float32 lattice accepted an
untyped marker that compiled in Float64 and refused the Float32 beam at
`execute!` (found by the review, not by the tests, which pinned the
re-derivation as correct).

Rules adopted: when an entry point learns a new input type, grep every
helper that dispatches on the old input types (describe, classify, source,
validate) and give each the forwarding method, then pin the new input's
receipt or provenance equal to the old input's, not only its numbers; and a
tripwire that mirrors a rule the code already has calls that code (here
`numeric_type` and `_wrap_numeric_type`) rather than restating it with its
own constants, because the restatement is a hand-copy of the rule.

<!-- L3906 -->
## A table built lazily inherits the scope of its first caller

Fix unit FXE keyed every measured line with the misalignment frames around it (a `ScopedValue`), and the table
of measured lines was built on first use. The first reader in the table's own order was a row INSIDE a
misalignment frame, so the build ran under that frame and keyed every row with it; from then on no line
matched and every measured line in the process read NOT JUDGED (review lead R1-9: a testset run on its own
failed 12 of 195; green in the order the fix unit ran it). **How to apply:** a cache built lazily under scoped
state resets every scoped value its build reads (`with(_LINE_FRAME => ()) do ... end`), and its regression test
empties the cache and reaches it first from inside the scope.

<!-- L4461 -->
## Threaded BigFloat code can deadlock in MPFR's constant cache

Unit U2 of the rounding simplification batch's first session (2026-12-11) ran the triage's 256-bit references on 16
threads; the process went to sleep at 0 % CPU inside the strong beam's 512-bit check and stayed there for hours. MPFR
keeps process-wide caches of its constants (pi, log 2, ...) that grow under MPFR's own lock when a higher precision first
asks for them, and the growth reallocates through Julia's allocator, which can start a garbage collection; a thread
blocked on MPFR's lock never reaches a safepoint, so the collection waits for it and it waits for the lock. The cure is
to fill the caches at the largest precision the run will use (max(4096, 4p) bits) on one thread before any worker
starts (`_with_exact_reference`). **How to apply:** any threaded BigFloat computation raises the precision only after
warming MPFR's constants at that precision on the main thread; a BigFloat run that sleeps at 0 % CPU is this first.

<!-- L5020 -->
## A fixed cell type can hide an allocating dispatch

The [placement measurements](../history/turn_values_stage4_2026_12_21.md#moving-placements)
found a mixed vector whose frame and cell types were known but whose
realiser type was abstract. Inlining the cell store around a dynamic
call boxed each result. Dispatching the whole binding brought 100 warm
nested refreshes from 184,000 bytes in Float32 and 321,600 in Float64
to zero. Include a heterogeneous assembly in the allocation test and
check the numeric map before and after the representation change.

<!-- L5163 -->
## `map` over a long tuple builds an array

A repair in the [turn-value audit](../history/audit_turn_values_2026_12_22.md)
converted a 36-entry matrix tuple with `map(T, matrix)`. From 32 entries on,
Base collects the result in a vector. The refresh went from 0 to 1.3 kB per
turn and to twice its time. Use `ntuple(k -> T(matrix[k]), Val(36))`. Pin the
allocation of every per-turn path a repair touches, not only its values.

<!-- L5580 -->
## A type proof and a storage check have different lifetimes (2026-12-29)

The [host review](../history/audit_cuda_host_2026_12_29.md) used two
representations of identical length and type. Only one shared storage.
A prepared line can reuse the proof that its maps preserve the
coordinate type while the Julia methods and slot types stay fixed.
The next beam still needs its own independence check. A particle-major
loop also needs an ordering between workers if their final stores can
reach the same array entry. Check short fused lines and the long
fallback with a repeated index and a sum of exact binary kicks.

<!-- L5591 -->
## Measure a realiser with both a single input and the full set (2026-12-29)

Reading optics through an indexed closure removed the 1,792 bytes
allocated with every input live. The same change introduced up to
12,480 bytes with one phase live. Literal field indices kept both at
zero. A separate cavity measurement gave 80 or 96 bytes with a mutable
global module alias and zero with a constant one on the very same plan.
Keep the call inside a function and its callee binding constant.
