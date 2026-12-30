# Documentation and Public APIs

Route here from the `AGENTS.md` task table for changes to public docstrings,
the public API surface, generated registries, or anything under `docs/`.

## Source is the authority

Octopus prefers source code, docstrings, reflection, and curated examples over
external metadata hierarchies. Public architecture APIs need docstrings, and
detailed API guidance belongs in docstrings, not in markdown. Do not
duplicate large source explanations in markdown, and do not claim contracts,
analyses, policies, or keywords before the implementation exists.

## Generated and volatile documents

- `docs/registry_snapshot.md` is generated. Regenerate it with
  `write_registry_snapshot()` after public architecture objects change; the
  suite compares the committed snapshot with the generated one. Never
  hand-edit it.
- `docs/current_runtime.md` holds runtime-specific details that are expected
  to change (particle representation, kernel interface, backend behavior).
  Put such details there, not in `AGENTS.md` or in public docstrings.
- `docs/public_api.md` routes readers to the public docstrings and metadata
  queries; update it when an entry point is added or renamed.

## The `docs/` taxonomy

- `docs/theory/`: physics and method derivations (the Knowledge Layer) that
  implementing code links back to.
- `docs/design/`: architecture decision notes: which design was chosen among
  alternatives and why, citing the theory it builds on and the alternatives
  it rejected. Theory derives, design decides, source implements.
- `docs/guides/`: development guides, one per task class, routed from
  `AGENTS.md`.
- `docs/history/`: dated, frozen records of implemented work (optimization
  and benchmark histories, audits, the archived TODO ledger). Add; never
  rewrite.
- Top-level `docs/`: entry-point, generated, or volatile notes
  (`public_api.md`, `registry_snapshot.md`, `current_runtime.md`), the live
  software ledger (`todo.md`), pending choices (`decisions.md`), triggers
  (`deferred.md`), the lessons index (`experiences.md`), the audit protocol
  (`comprehensive_audit.md`), and one grandfathered design note
  (`knob_control.md`, which predates `docs/design/`).

- `docs/experiences/` holds the lessons and standing decisions. Use the
  [topic table](../experiences.md) to route a new lesson. Keep older
  guidance accessible with a link to its replacement. Reserve the L
  numbers for original sections.

Add every new document to the [index](../README.md). When work closes,
archive the evidence in a new dated history record and link reusable
lessons from the common entry. The old TODO archive is frozen.

## `AGENTS.md` itself

The root file is a dispatcher: mission, invariants, the source map, the task
routing table, authorization, the verification matrix, and the definition of
done. It states stable invariants only; dates, campaign identifiers, counts,
and incident narratives belong in generated registries, `experiences.md`, and
`docs/history/`. Procedures live in these guides. When a guide changes, check
that the routing row pointing at it still names the right reads and the right
gate.

## Finish

`write_registry_snapshot()` when a public object changed, the docs index
entry, and the gate the `AGENTS.md` matrix names. The class is read from the
diff, never claimed: when `git diff --name-only` lists only `.md` files and
none of them is `docs/registry_snapshot.md`, the gate is the fast lane on the
final tree, because the fast lane already runs every docs check the suite has
(the index walk, the snapshot compare, the docstring and source-map
tripwires); anything else -- a `.jl` comment, the snapshot, the CI workflow --
is the full gate (`development_workflow.md`). The commit message names the
gate it rode, and nothing reaches `origin` ungated. (Owner decision
2026-09-04, restated 2026-09-11 when this paragraph still said docs-only
changes were a full-gate class.)
