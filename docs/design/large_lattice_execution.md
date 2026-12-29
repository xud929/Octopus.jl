# Bounded compilation for full-machine lattices

The translated ESR contains 5,446 runtime placements. The public
`TrackingTask(lattice)` probe translated it in 11.107 s and constructed its
task in 2.693 s, then did not return from first-turn execution during the
initial multi-minute observation. Compiling an entire machine as one
generated `fusedTrack` expression makes compilation grow with the machine,
even for one tracked particle. A validator's explicit runtime-element loop
does not demonstrate that these public APIs work.

## Decision

Keep specs, physical assemblies, task ownership and public options intact.
For CPU lines exceeding an internal bounded fusion size, construct a private
ordered host plan. The host dispatches once per element to a concrete batch
kernel, which applies that element to the particles using the requested
logical workers. Compiler specialization therefore depends on an element's
type rather than on every placement in a facility. Small lines retain their
existing fused implementation.

Large host admission and plan-walking boundaries suppress specialization on
the full tuple type, including inference specialization. A runtime branch
inside a function already specialized on a 5,446-member tuple is insufficient
if inference still visits its fused branch. Dispatch must select the bounded
route before a generated walker is invoked; returning a host call from a
generated method still instantiates that method on its giant tuple type.

The shared private bound is 128 operations, with boundary tests at 128 and
129. This is a conservative compiler-work cap, not a claimed throughput
optimum. Ordinary small routes use an inference-time structural size test;
they do not box their tuples or count operations at every tracking call.
An initial draft erased all CPU admissions and caused a measured small-line
allocation regression, so erasure is confined to large routes. Large task
closures carry read-only `Ref{Any}` values; the task entry unwraps those
values inside its inference boundary. Small task captures remain concrete.
The entry capture follows the already-selected physics capture: a short
entries tuple holding one large owned line also becomes a `Ref{Any}` when
its physics line does. Counting the `PhysicsEntry` wrapper as one entry
alone would leave a machine-sized type in the enclosing closure.

The upstream generated bookkeeping walkers must obey the same bound:
`_foreach_unrolled` and `_update_line_unrolled` otherwise emit thousands of
literal calls before tracking is reached. Above the shared limit they use
inference-erased indexed host loops. Large updates rebuild the same tuple
type through a temporary vector, retaining update and sink order; the
existing small-line zero-allocation implementation is unchanged.

Admission and composite construction need the same bound. Ordinary tuple
iteration on a heterogeneous isbits tuple copies the entire tuple at each
step. The measured eight-runtime ladder grew approximately fourfold on
doubling the line for the task-only admission guard, composite flatness
check and common numeric-type derivation. Large forms now use indexed,
inference-erased host walks with the same short-circuit decisions. The
shared predicate walker is explicitly non-inlineable: inlining it into the
concrete composite constructor reintroduces whole-tuple boxing despite the
inference annotation, as the allocation-ratio regression demonstrated. The
numeric-type checks still run at both physical-wrapper boundaries, including
zero alignment and roll; moving those checks would change mixed precision
and automatic differentiation semantics. The contextless requirement scan
uses the corresponding bounded walk.

The same issue affected the binding maps on every compile-cache miss:
survey binding must visit even a line without a thin RF cavity so it can
refuse runtime-only cavities, and aperture binding must retain its count
check. A shared non-inline indexed tuple map bounds these walks, including
the owned `CompositeLine` twins. Callbacks still run serially in line order,
with the same ID references and refusal checks. A `nothing` loss record keeps
its original identity path. This also bounds rebinding after knob retuning;
it is not limited to the first task execution. The spec-side survey collector
also uses an indexed long-tuple walk, preserving its serial arc accumulator;
otherwise its two source traversals remain quadratic after the runtime-side
map is bounded.

Large composite lines retain their entrance/body/exit operations. A
misaligned assembly contributes the same `_frame_change` before and after
its body; a rolled assembly contributes the same `_s_rotate` pair. The plan
does not replace a curved assembly by independently misaligned children.
Small wrappers remain ordinary atomic runtime elements. Turn modulation
continues to be realized by the task before execution; its current `inner`
is used without inventing another update lifecycle.

Before batched in-place execution, infer each distinct operation type's
coordinate return type and verify that it is a native registered map, checking
through physical wrappers and composite lines. Registry-derived native
membership avoids a second hand-maintained runtime list. Arbitrary user
callables retain the per-particle fold: type stability alone does not prove
that they lack shared mutable state, and a serial policy must preserve their
particle-major side effects. If an operation can widen the coordinate type
(or the type cannot be proved), also use the per-particle fold and store only
after the entire line. This retains intermediate precision for bare tracking
of mixed numeric types. The fast batched path is therefore an execution
choice, not an implicit rounding rule or a purity assumption about user code.

Wrapper eligibility is checked on every actual operation; only the
coordinate return-type proof is cached by type. A wrapper with a finite-union
or abstract field can share a type with another wrapper that holds a different
inner callable. Coordinate arrays must also be injective strided vectors
(nonzero stride when their length exceeds one), and pairwise disjoint
according to `Base.mightalias`, before batching. Pairwise checks alone miss
repeated gather indices within one array. The existing `Phase6DRep` API
accepts aliased arrays and views, whose final stores can affect the next
particle. The bounded host plan uses one worker for its scalar fold when
independent storage cannot be established, including gather views. Its
`:cpu_tracking_plan` receipt records the requested and actual worker counts.
Prepared segments retain a positive return-type proof for their coordinate
type and Julia method world when the live slots have concrete nested types.
They check storage again on each turn, including after a beam replacement.

For host linearization, a large compiled map becomes a private callable
holding the ordered plan in a vector. Each map evaluation dispatches through
those same physics operations. Complex-step, finite-difference and optional
ForwardDiff differentiation remain the existing algorithms, with unchanged
expansion points, uncertainty and provenance. This avoids inferring the
entire machine inside every differentiated map invocation.

## Semantics and verification

Particle indices, shard offsets and turn contexts are passed unchanged.
Stochastic elements keep their own stream identifiers. Aperture records and
task-owned particle state continue through context-aware calls. Every batch
completes before the next operation begins. Per-particle arithmetic order is
unchanged; cross-particle interleaving remains the execution policy's concern.
Inline task hooks retain their existing task-level boundaries.

Focused checks compare bounded and fused execution, including nested and
physically wrapped lines, seeded stochastic maps, aperture records, numeric
types, thread counts and map derivatives. A Core.Box check covers the new
worker closure. The full translated ESR must complete through public
`execute!`, `one_turn_matrix` and `analyze`, with its result checked against
the independent PTC reference. The final full gate remains required.

The private long-tuple dispatch alias is a structural type with an indefinite
field count. Test discovery over every module binding must distinguish such
Tuple and NamedTuple aliases from nominal hook-entry structs before querying
their named fields. The scheduled-hook coverage check uses `hasfield` on
nominal structs and retains parametric entry declarations; a concreteness
filter would silently remove the real `LineObserverEntry` and `LineActionEntry`
families. Direct structural-alias controls and table-derived parametric
positives pin that distinction without changing hook scheduling or runtime
behavior.

The initial scope is CPU host execution and linearization. A full-machine
CUDA route must also bound launch argument size and kernel compilation; a
CPU success is not evidence that the GPU full-machine route ran.
