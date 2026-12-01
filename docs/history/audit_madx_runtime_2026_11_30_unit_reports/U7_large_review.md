# U7 — large-lattice runtime neighbour review

Frozen 2026-11-30. Auditor: `/root/integration_audit`.
Design record: [`large_lattice_execution.md`](../../design/large_lattice_execution.md).

This is the narrow final source review requested after the public full-machine
compiler failure. It does not replace the runtime owner's U5 report or the
root's final combined gate. No Julia process, precompile, numerical test,
benchmark or CUDA job was executed by U7. All execution numbers below come
from explicitly identified owner receipts read by U7.

## Scope and source boundary

U7 reviewed the complete runtime diff in `src/track/phase6d_track.jl`,
`src/track/Track.jl`, `src/elements/turn_modulated.jl`,
`src/tasks/Tasks.jl` and `src/analysis/one_turn_matrix.jl`, plus the final
narrow `src/elements/beam_line.jl` and `src/elements/aperture.jl` changes.
The runtime owner confirmed this boundary after the long-only admission,
constructor and common-type walker corrections. No further runtime changes
were planned unless the fresh-source checks failed.

Close neighbours inspected directly were the existing fused kernels,
CompositeLine, MisalignedElement and RefTilted call methods, Phase6DRep
construction/indexing, task admission/preparation/finalization and segment
updates, logical worker/shard forwarding, and linearization input handling.
The new design note and `test/suite/large_lattice_execution.jl` were read in
full. Every `src/` use of the changed bookkeeping walkers was searched; the
new erased walkers are reached through host bookkeeping. Julia 1.12.4's
tuple iteration/any and return-type-query implementations were inspected to
check the proposed mechanisms. This was not a whole task, solver, CUDA or
repository audit. No frozen Nov29 report was changed.

## Leads and dispositions

| Lead | Observed problem and independent owner reproduction | Final source disposition |
|---|---|---|
| U7-1 | A short outer optics tuple whose sibling was a large CompositeLine flattened a raw nested tuple, silently accepting input that formerly raised MethodError. The long-tuple route already preserved that rejection. Owner's red control raised no exception. | Both large routes now use `_linearizable_host_tuple` at `one_turn_matrix.jl:238`, preserving raw top-level tuple members so their original MethodError remains. |
| U7-2 | Type-stable arbitrary callables can share state. With one worker, 129 copies of a shared counter map and two zero particles produced `[16641,16770]` instead of the particle-major `[8385,25026]`. | Registered native eligibility is required before elementwise batching. Arbitrary callables retain the scalar host fold, including behind physical wrappers. |
| U7-3 | Wrapper eligibility depends on actual inner values, while the first draft cached it by outer type. A finite-Union RefTilted pair sharing an outer type produced `[16384,16512]` instead of `[8256,24640]`. | `_host_batches_preserve_type` at `phase6d_track.jl:280` checks eligibility for every value; only the conservative coordinate return-type proof is cached by type. |
| U7-4 | Stores between native operations changed accepted aliased-storage behavior. A shared x/px array gave `0` instead of `.01`. Pairwise alias checks alone also miss repeated gather indices inside one coordinate array; that arm failed both its coordinate and strategy controls. | `_host_coordinate_arrays_independent` at `phase6d_track.jl:250` requires injective strided vectors, nonzero stride for length greater than one, and pairwise `Base.mightalias` exclusion. Unknown/gather/aliased storage uses the scalar fold; no constructor refusal was added. |
| U7-5 | Any, abstract or finite-Union fields could hide a large physical body while the type-size predicate counted one leaf. The owner observed four failed routing assertions in a five-assertion opaque-wrapper control. No coordinate error was claimed. | `_host_line_type_weight` at `phase6d_track.jl:116` conservatively exceeds the bound for nonconcrete field types; value-based planning then handles their actual contents. |
| U7-6 | Successful pre-final public execution still allocated gigabytes. Owner localization identified quadratic heterogeneous-isbits tuple scans in task-only admission, CompositeLine construction and common numeric-type discovery. | Long-only indexed erased paths were added at `Track.jl:11`/`:82`, `beam_line.jl:784`/`:834`, and the contextless requirement twin in `aperture.jl:439`. Short routes and wrapper type/zero decisions remain in place. |

The U7-4 gather witness used matching SubArrays:
`x=view(zeros(1),[1,1])`, `px=view(fill(.001,2),[1,2])`, and four further
`view(zeros(2),[1,2])` coordinates. A drift followed by a thin quadrupole
let the second particle overwrite the first particle's x before its kick
under batching. The scalar fold preserves the original load/final-store
order. This demonstrated why pairwise array alias checks were insufficient.

## Checked-sound final seams

- Large misaligned assemblies retain exactly their entrance frame, ordered
  body and exit frame. RefTilted retains the existing `(c,s)` entrance and
  `(c,-s)` exit pair. Existing frame/rotation functions are reused; children
  are not independently misaligned in place of a physical assembly.
- Each native batch joins the logical workers before the next operation.
  The same context and `ctx.index_offset + index` are forwarded, and turn
  advancement is unchanged. Shard resolution remains inside the original
  policy/shard scope. No new RNG stream or draw lifecycle was introduced.
- Elementwise stores require native value eligibility, suitable independent
  storage and a six-coordinate return type preserving beam precision.
  Otherwise a complete per-particle host fold stores only at line exit.
- Tasks still admit and prepare before tracking, update once before each
  turn, preserve recording-sink order and retain existing finalizers/error
  paths. General fused segments still store the updated tuple in their Ref.
  Bare tracking still uses the current inner map without realizing rules.
- Large tuple captures are erased before entering policy/shard closures;
  normal small tuple specialization is retained. The new indexed update and
  foreach loops visit entries in increasing order and retain their sinks.
- Host optics uses the same physics operations and existing complex-step,
  finite-difference and optional ForwardDiff algorithms. Expansion points,
  uncertainty formulas and tolerances were not changed by these patches.
  Empty/small paths retain their existing order; no runtime execution of
  those cases is claimed by this review.

## Receipts read and corrections

The runtime owner executed these, not U7:

- `/tmp/octopus-large-line-neighbour-red-green.log` contains the U7-1 and
  U7-2 red controls with the exact deviations above. Its same-process arm
  labelled GREEN still failed the counter check; that label is not a pass.
- `/tmp/octopus-large-line-union-alias-red2.log` records eight passes,
  three failures and zero errors: the RefTilted value-cache failure, shared
  coordinate failure and overlapping-view strategy failure.
- `/tmp/octopus-large-line-storage-red-and-perf.log` records the gather
  view's two expected failures and a separate small-line comparison against
  HEAD. Both measured zero admitted-call bytes and 240 keyword-track bytes;
  public execute bytes per call were equal at 18399.92128. This is a bounded
  recorded comparison, not a claim that all small workloads are unchanged.
- `/tmp/octopus-large-line-localize.log` records heterogeneous n=1024
  allocations of 94,449,600 bytes for task-only admission, 94,449,600 for
  required type, 94,449,440 for constructor, and 285,302,448 for compile.
  The constructor plus the two wrapper type lookups explain the three
  compile walks even when alignment/roll are zero. The new allocation
  regression was red on the old constructor.

The initial CompositeLine finite-Union cache witness did **not** expose
wrong coordinates on this Julia build: return-type inference selected the
scalar fallback. The separately executed RefTilted sibling did expose it.
Hook/action any-scans were static allocation suspects but measured zero
bytes, so they were rejected as campaign defects. Reset/tune/CUDA admission
walks were inventoried but not established as allocation defects. Ordinary
`Tuple(Vector{Any})` reconstruction was not the localized quadratic cause.

## Remaining verification

At U7 closure, the owner had launched
`/tmp/octopus-large-line-final-source-check.log` for the final focused suite,
Core.Box sweep and post-fix 256/512/1024 scaling. This review does not claim
that still-running check passed. Final public ESR/HSR timing and numerical
comparisons, final warm allocation totals, CUDA/backend checks and the full
combined gate belong to U5/root and must use their final receipts.

U7 found no further confirmed correctness issue in the inspected final
source boundary. It does not certify arbitrary user-function compilation
cost, unbounded nesting, all possible storage implementations or full-machine
CUDA execution. No new element physics or independent Hamiltonian derivation
was introduced; this review checked composition and execution semantics.
