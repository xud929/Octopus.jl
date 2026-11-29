# U2 neighbour-audit reading report: saved data and Machine records

Status: source reading and first fix reread complete. This unit did not run
Julia: the parent was running checkpoints and instructed units to avoid
overlapping package loads. The parent executed the combined probe and
confirmed the original five leads (numbers below). The follow-up leads are
still predictions pending parent reproduction. No repository file was
changed by this unit.

## Region, reference and provenance

The scoped hypothesis was that selected saved data can lose numeric type or
precision, collide with codec marker names, decode ambiguously, or break the
promised Machine round trip. References were explicit Julia value types,
the existing element codec, and the machine-description composition design.

Read line by line:

| Region | Depth and provenance |
|---|---|
| `src/lattice/Machine.jl:1–309` | Entire file, U2 source read |
| `src/lattice/saved_data.jl:1–222` | Entire file, U2 source read |
| `src/lattice/toml.jl:1–230` | Format/public writer declaration, U2 source read |
| `src/lattice/toml.jl:365–422` | Document validation and data construction, U2 source read |
| `src/lattice/toml.jl:463–1042` | Bulk seam and element/value codec, U2 source read |
| `src/lattice/toml.jl:1043–1086` | Targeted continuation of element reader and object collection |
| `src/knowledge/LinearOptics.jl:110–425` | Targeted constructor/equality seam read |
| `test/suite/machine_composition.jl:95–137,193–244` | Data, bulk, ID/receipt and saved Beam tests; surrounding fixture inspected |
| `docs/public_api.md:930–995` | Current saved-data claims |
| `docs/design/machine_description_composition.md` | Design claims inspected through the inherited design and direct searches |
| `docs/comprehensive_audit.md` | Protocol read; no independent equation derivation was needed in this record-layer region |

Line numbers describe the uncommitted feature tree during this read. The
probe script is the durable identity of each lead. No CPU/CUDA/MPI tracking
kernel, timing benchmark or full gate was executed by U2; these remain parent
work. All runtime expectations below are predictions until the parent runs
the probe.

## Leads

### LEAD U2-1 [Moderate, confidence high] src/lattice/saved_data.jl:214
Claim: built-in BigFloat optics reconstruction can round saved numeric values
to the reader's ambient precision even though the scalar codec records the
original precision.
Mechanism: `_decode_saved_value_impl` restores a BigFloat with its saved
precision at line 159, then the built-in optics callbacks call keyword
constructors. `EdwardsTengTwiss{T}` and `CanonicalDispersion{T}` call
`_optics_tuple(..., T, ...)`; `LinearOptics{T}` also calls `_convert_twiss`,
`_convert_dispersion`, `_optics_tuple` and `T(s)`. For T=BigFloat these
conversions use the current precision. A saved 256-bit value read inside a
128-bit precision scope can therefore change both content and precision.
Repro: run the combined `U2_probe.jl` command below; inspect
`U2_BIGFLOAT_NARROW`. The pre-fix expectation is original_precision=256,
decoded_precision=128, numeric_fields_equal=false, and a nonzero model diff.
The regression expectations are the original precision and exact fields.

### LEAD U2-2 [Minor, confidence high] src/lattice/Machine.jl:281
Claim: a built-in BigFloat LinearOptics record can preserve every saved field
and still fail the documented whole-Machine equality round trip.
Mechanism: Machine compares `data` using `isequal`, while the three built-in
optics records define only `isapprox` and retain Julia's default equality for
their non-isbits structure. Independently decoded BigFloat fields are new
objects. The existing Float32 test cannot expose that difference because its
record is isbits; the custom fixture separately supplies its own ==/hash.
Repro: run `U2_probe.jl`; inspect `U2_BIGFLOAT_SAME`. The pre-fix expectation is
beta_fields_equal=true, machine_diff_count=0, machine_equal=false. This is a
round-trip equality gap, not a demonstrated violation of the mathematical
hash implication (unequal objects may legitimately have different hashes).

### LEAD U2-3 [Moderate, confidence high] src/lattice/saved_data.jl:98
Claim: an exact registered codec for a custom AbstractVector is accepted but
never consumed, and the custom object reloads as a plain Array.
Mechanism: `_encode_saved_value` handles every AbstractArray and AbstractDict
before consulting registered codecs in its final `else` branch. Registration
does not reject such a type. Consequently an explicitly registered concrete
container subtype bypasses its encode callback and loses its representation
on reload. The API docstring promises that encode(value) supplies a registered
T's payload and decode rebuilds T.
Repro: run `U2_probe.jl`; inspect `U2_CUSTOM_VECTOR`. The pre-fix expectation is
encode_calls=0 and restored_type=Vector{Float64}; the regression expectations
are one encode call and a restored U2AuditVector.

### LEAD U2-4 [Minor, confidence high] src/lattice/saved_data.jl:187
Claim: unknown fields inside saved dictionary entries are silently ignored.
Mechanism: the outer Dict marker checks its field allowlist, but each entry
only reads `item["key"]` and `item["value"]` without validating that entry's
keys. A `typo` field is dropped, contrary to the format's explicit refusal
policy and the owner invariant that dropped configuration/data must be loud.
Repro: run `U2_probe.jl`; its dictionary-entry probe adds
`typo="should not disappear"` and expects ArgumentError; pre-fix it is accepted.

### LEAD U2-5 [Moderate, confidence high] src/lattice/saved_data.jl:153
Claim: a malformed saved Char tag can decode successfully to an Int64.
Mechanism: the Char branch returns `only(value["value"])` without requiring
a one-character string. `value=[7]` therefore returns integer 7 despite the
explicit Char tag, breaking the type meaning of the serialized record.
Repro: run `U2_probe.jl`; inspect `U2_BAD_CHAR`. The pre-fix expectation is
decoded_type=Int64 and decoded_value=7; a type-validating reader must refuse
this malformed payload.

Combined reproduction command, run by the parent after the checkpoint:

```bash
JULIA_DEPOT_PATH=/tmp/octopus-machine-description-20261129:/cfs/ad/dxu/.julia: \
  julia --project=. --threads=4 /tmp/octopus_mdc_audit/U2_probe.jl
```

The outer testset deliberately continues through all subgroups, so a single
run exposes all leads. The script writes no files and changes only process
local temporary objects and codec registration.

## Source-supported clean results and bounded limitations

- Machine's public keyword constructor normalizes Symbol/String keys,
  rejects duplicate normalized names, copies the outer map, and retains
  values intentionally. Existing lattice/root admission is unchanged.
- Empty data remains optional. Format 1 refuses a `[data]` table; format 2
  construction delegates to the independent data codec. No data enters an
  element parameter or particle kernel in this region.
- Ordinary data dictionary keys such as `type`, `kind`, `sha256`, `expr`
  are encoded as entry keys inside a tagged Dict, so they cannot be mistaken
  for outer codec markers. The old element codec's restrictions remain
  separate and unchanged.
- Scalar fixed-width integer types and oversized unsigned integers are
  tagged strings, avoiding TOML's signed Int64 limit. Float16/32 scalars are
  similarly tagged; BigFloat scalar payloads explicitly store precision.
  Actual per-type execution is in the parent's tests, not an U2 measurement.
- Container sizes are recorded and the decoded number of items is checked;
  the corrected use of `vec` gives column-major array iteration rather than
  accidentally preserving a shaped comprehension. Float bulk tables retain
  element type/shape metadata and verify the existing digest seam.
- Registration resolves stable names from a local registry and never uses
  eval. Unknown names refuse; duplicate names/types and built-in marker
  names refuse. Decoder callback output is checked against the registered T.
- Encoder recursion uses an active-object map with removal in `finally`,
  so reference cycles refuse while repeated noncyclic values can be saved.
- The public docs explicitly delegate equality/hash for user-defined custom
  types to ordinary Julia definitions. Failure to define a custom type's ==
  is therefore not itself a separate defect lead.
- Container element/key/value types must be in the numeric/name allowlist or
  have an exact registered codec name. A concrete parameterization beneath a
  UnionAll codec may need an Any container or an exact registration; the
  refusal states that remedy. This is a bounded coverage limitation, not a
  silent decode or a separately confirmed defect in this pass.

## Not verified

No actual Julia probe, CPU/CUDA/MPI execution, performance measurement,
contract execution or full gate was run by U2. The parent must record their
own commands and observed outcomes, and decide each lead before applying any
fix. No physics validity or stale-optics comparison is proposed: those remain
explicitly outside saved-data persistence.

## Parent reproduction and first fix reread

The parent executed the combined probe in
`result/machine_description_composition_2026_11_29/audit_probes_red.log`.
U2 read that log after the parent's message; provenance remains parent
execution, U2 log inspection. It recorded **4 passed and 9 failed**:

- U2-1: original BigFloat precision 256, decoded precision 128, numeric
  fields unequal, and 32 saved-model differences.
- U2-2: same-precision beta fields equal and model diff count zero, while
  Machine equality was false.
- U2-3: custom-vector encode calls zero; restored type Vector{Float64}.
- U2-4: the extra dictionary entry key was accepted (expected refusal failed).
- U2-5: decoded Char-tagged payload had type Int64 and value 7.

The parent applied fixes; U2 reread all of `saved_data.jl` (now 231 lines),
the Machine diff, the existing structural-comparison helper in
`Lattice.jl:717–776`, and the new BigFloat/container regression testset.
The exact stored-field optics constructors avoid BigFloat reconversion;
Char now requires a one-character string; dictionary entries now require
exactly key and value. Those changes address the original mechanisms by
source inspection. Codec selection now precedes generic container handling,
and Machine's data comparison locally compares built-in optics by fields.
The following omissions in those two fixes require parent disposition.

### LEAD U2-6 [Minor, confidence high] src/lattice/saved_data.jl:37
Claim: the guard against ineffective primitive-codec registrations does not
cover every early primitive branch.
Mechanism: checking `B <: T` for the scalar allowlist rejects its members and
supertypes, but Nothing, Type/DataType/Type{T}, Complex{Float16}, custom
AbstractString subtypes and unions containing some of those still pass.
Their instances are handled before registry lookup, so the accepted codec
remains ineffective. Registration should reject overlapping early intrinsic
handling (type-intersection reasoning also covers mixed unions).
Repro: `/tmp/octopus_mdc_audit/U2_primitive_registration_probe.jl` expects
refusal for six representative types; the current source predicts acceptance.

### LEAD U2-7 [Minor, confidence high] src/lattice/Machine.jl:293
Claim: the localized recursive data comparison can ignore the ordinary
Julia equality of a custom registered container.
Mechanism: the AbstractArray/AbstractDict overloads always compare items,
so a custom container's own `isequal` that includes an additional saved label
never runs. Two differently labeled registered vectors can have a nonempty
machine_diff while the Machines compare equal, contrary to the fix's comment
that other user types retain ordinary equality.
Repro: `/tmp/octopus_mdc_audit/U2_equality_followup_probe.jl` registers a vector
whose own equality includes a label, checks its own inequality and nonempty
saved diff, then expects Machine inequality.

### LEAD U2-8 [Minor, confidence high] src/lattice/Machine.jl:291
Claim: the localized recursive comparison loses reflexivity on a Machine
containing a self-referencing dictionary that is rejected only at persistence.
Mechanism: generic data construction intentionally accepts user objects;
only the writer rejects reference cycles. Recursive comparison lacks an
identity short-circuit. Even `m == m`, or two shallow outer-map copies sharing
that cyclic value, recurses indefinitely instead of accepting identical
objects. An identity check at recursive boundaries would preserve the
ordinary equal-object case without promising equality of distinct cycles.
Repro: the identity subgroup of
`/tmp/octopus_mdc_audit/U2_equality_followup_probe.jl` expects reflexive equality,
shared-value equality and the existing writer refusal. The current source
predicts StackOverflowError in the two equality assertions.

No follow-up probe has been executed by U2. The parent must independently
reproduce and judge these leads. No change to general optics equality,
tracking equality or particle kernels is proposed by this unit.

For a green rerun of the original probe after fixes, U2 wrapped the Char
print-only diagnostic in try/catch. Its malformed-data refusal assertion is
unchanged; previously the now-correct refusal would abort that subgroup
before the assertion. The historical red log remains the executed record.

Second guard reread: the parent changed primitive registration to use
`typeintersect` with intrinsic classes plus allowlisted numeric types. U2
read the new guard and it now covers the U2-6 subtype/union mechanism by
construction. Execution remains parent-owned. The parent plans to restrict
recursive equality to built-in Dict/Array and short-circuit identity after
executing the U2-7/U2-8 probe.

### LEAD U2-9 [Minor, confidence high] src/lattice/saved_data.jl:170
Claim: several tagged-container fields accept a non-array empty string and
silently treat it as an empty sequence or shape.
Mechanism: Tuple/NamedTuple `values`, Dict `entries`, and Array `size` are
iterated or passed to Tuple without first requiring an AbstractVector TOML
array. In particular, setting a one-element saved Array's `size` to `""`
yields `dims=()` with one item, so it can decode as a zero-dimensional array
rather than refuse the malformed field. Empty Tuple values and Dict entries
similarly accept `""` as an empty sequence. This is adjacent to the strict
Char payload validation, and concerns invalid input only; writer-produced
normal payloads remain valid.
Repro: `/tmp/octopus_mdc_audit/U2_container_shape_probe.jl` expects three
ArgumentError refusals. The unit has not executed this probe; source predicts
three accepted malformed payloads. Parent disposition remains required.
