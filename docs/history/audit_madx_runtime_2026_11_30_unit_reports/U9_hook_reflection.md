# U9 — nominal hook-entry reflection

## Scope and executing red control

This follow-up changes only the scheduled-hook test reflection and its
existing large-lattice design note. No runtime source, numerical tolerance,
warning criterion or scheduling behavior changes. Frozen U2/U5/U7/U8 reports
and earlier gate evidence are untouched.

Gate_03 stopped at `A scheduled hook that cannot fire warns, for every hook
kind at every placement`, after the legacy suite and its CUDA script arm.
Its broad module-binding scan unwrapped every `UnionAll`, accepted all
struct `DataType`s and called `fieldnames`. The private `_LongHostTuple`
dispatch alias is a valid variable-length structural Tuple type; its field
count is indefinite. Julia 1.12.4 `fieldnames` therefore throws
`ArgumentError: type does not have a definite number of fields`. A tuple
dispatch alias is not an in-line hook-entry declaration.

Before the edit, root reran that exact extracted block unchanged. It exited
1 with **one pass and one error**, reproducing the `fieldcount`/`fieldnames`
stack for `_LongHostTuple` in 1.2 seconds. The executing red transcript is
[`observer_reflection_red_04.txt`](../audit_madx_translation_2026_11_29_evidence/observer_reflection_red_04.txt).

## Correction and discriminating controls

A local `nominal_hook_entry` predicate unwraps `UnionAll`, requires a struct
`DataType`, excludes structural Tuple and NamedTuple families, and queries
`hasfield(U, :hook_index)`. The module discovery still derives its complete
name set from every module binding and compares it to the hook-kind table.
The rule does not use concreteness as admission: real parametric nominal
entry declarations have fixed named fields even when their field types
remain unspecified.

Five direct negative controls cover `Tuple`, `_LongHostTuple`, `NamedTuple`,
a named but value-type-unspecified NamedTuple, and a fully specified
NamedTuple. The last two deliberately name `hook_index`: structural data
cannot become a nominal hook declaration by using that name. Table-derived
positive controls require the fixture to contain parametric declarations,
confirm that those nonconcrete declarations remain admitted, and require
every real table entry to be discovered. The original observer/action
warning checks at both task and line placements are unchanged.

The source census searched `test/`, `src/` and `validation/` for
`isstructtype`, `fieldnames`, `unwrap_unionall`, `hasfield` and module-name
scans before editing. This was the sole arbitrary module-binding-to-field
enumeration. The sibling wrapper field probes in legacy.jl are restricted
to `AbstractTrackOp` descendants; other module-name scans filter function or
string names, and other field enumeration uses known nominal types or
actual instances. The structural alias is not an `AbstractTrackOp` subtype.
An independent read-only integration reviewer reached the same census.

The immediate behavior neighbour is `A strong-strong line's scheduled hook
that cannot fire warns, as the tracking task's does`; both warning blocks
remain in the selected complete artifact-observer suite.

## Verification and disposition

Root's package-mode `checkpoint_04` consumed the corrected source through
`Pkg.test` at four threads, full lane, with
`only=artifact_observers,strong_beam_scales,machine_composition` plus the
always-included structural core. Its executing summaries record:

| Executed block | Passed | Failures/errors/skips | Time |
|---|---:|---:|---:|
| A scheduled hook that cannot fire warns, for every hook kind at every placement | 41 | 0 | 5.4 s |
| A strong-strong line's scheduled hook that cannot fire warns, as the tracking task's does | 5 | 0 | 14.3 s |

Thus the formerly crashing discovery and its warning behavior ran through
**41/41**, and the immediate strong-strong warning neighbour passed **5/5**.
The five structural-alias controls and parametric-positive controls are
included in the 41 assertions. No assertion in these two blocks was skipped.
The two summaries are preserved in the
[`checkpoint_04` transcript](../audit_madx_translation_2026_11_29_evidence/checkpoint_04/transcript.txt);
the [checkpoint receipt](../audit_madx_translation_2026_11_29_evidence/checkpoint_04/receipt.json)
records the exact package command, lane, selection and four-thread request.
The [red receipt](../audit_madx_translation_2026_11_29_evidence/observer_reflection_red_04_receipt.json)
records the unmodified baseline hash and failing command.

`git diff --check` also completed without whitespace errors. The complete
three-file checkpoint was still running when this report froze; its other
blocks and final outcome are deliberately unclaimed here. No new physics,
backend or concurrency result is claimed by this test-only correction.

Root owns all Julia/package/GPU execution for this follow-up; this unit
launched none. A selected-file checkpoint is not the full gate. The combined
four-thread active-CUDA gate_04 remains root's completion authority and is
not claimed as passed by this unit report.

The design decision is recorded in
[`large_lattice_execution.md`](../../design/large_lattice_execution.md),
section “Semantics and verification”. The correction preserves nominal
parametric discovery while excluding structural containers from its subject.

Final U9 source boundary (SHA-256). The first two files changed in this
follow-up; the dispatch alias and nominal entry definitions in the final
two runtime files retain their U5 source hashes:

| File | SHA-256 |
|---|---|
| `test/suite/artifact_observers.jl` | `6d970f76b5aae733367d86a482b2da1e036ca7689a2807490391c06a1f087a95` |
| `docs/design/large_lattice_execution.md` | `44d10c7dd705709f98f517decdcda6123740361a75ca6225e46bb590c4be7e94` |
| `src/track/Track.jl` | `c6ce91f691aa894128aabd80a0c3d6d2d044b05636d3776bb8bfa8411f76a8ee` |
| `src/tasks/Tasks.jl` | `f9034de666b37b6eb6c38374d67e2e0c99bfb66d4bf2ddd0ce5d22b6828c78ba` |
