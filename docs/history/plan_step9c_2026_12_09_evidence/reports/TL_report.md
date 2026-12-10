# Unit TL report: the `template` label on class-form specs (addendum (a))

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-adedea52547690e13
Branch: worktree-agent-adedea52547690e13; base 362b5f2 (confirmed).
LocalPreferences.toml copied (untracked).

## Progress log
- Read briefs, AGENTS.md invariants, addendum (a), R11, templates.jl, the named experiences sections.
- Re-measured on 362b5f2 (probe /tmp/claude-octopus-s9c/TL/probe1.jl, probe2.jl):
  * every registered kind (35) declares `name` and `numeric_type` in its schema (via `_PLACEMENT_PARAMS`), none `template`;
  * `QuadrupoleSpec(Q; name="QF", k1=1.0)` stored no label (params: kn, name, L);
  * `QuadrupoleSpec(; params(q)..., template="Q")` stored it with the unknown-key warning;
  * EVERY friendly constructor (all 35 kinds, `BeamLine` included) passes an unknown keyword through to the stored
    dictionary (probe2: `ctor(; params(example)..., template="T")` stores "T" on all 35) -- so no wrapper is needed:
    the constructors already pass unknown stored keys through; pinned by the registry-derived sweep (keyword rebuild).
- Design decision: `template` is NOT added to any kind's schema (that would put it in every kind's parameter list,
  require every hand-written construction_help to mention it -- validate_element_metadata's mention rule -- and move
  the effectiveness contract's `carried` metric); it lives in one table `_KIND_INDEPENDENT_PARAMS` (name, numeric_type,
  template) in src/knowledge/Knowledge.jl, with `_SPEC_LABELS` (name, template: the carried labels with their reasons).

## Implementation (uncommitted at this point; files)
- src/knowledge/Knowledge.jl: `_SPEC_LABELS`, `_SPEC_LABEL_KEYS`, `_KIND_INDEPENDENT_PARAMS`, `_KIND_INDEPENDENT_SPEC_KEYS`
  (after `_PLACEMENT_PARAMS`); `_check_spec_label`/`_check_spec_labels` (non-empty AbstractString); the inner
  constructor runs `_check_spec_labels`; `_warn_unknown_spec_keys` and `setproperty!` read the tuple; `setproperty!`
  and `set_param!` run the label check; element_help's class-form line names the label; `@element_spec` docstring bullet.
- src/elements/templates.jl `_derive_spec`: stores `template` = the template's `name` (deletes a carried label; no key
  for an unnamed template); a given `template` keyword refused by name (remedy: the keyword form, which stores it).
- src/contracts/Contracts.jl: `CARRIED_ELEMENT_PARAMS` built from `_SPEC_LABELS` (name and template, each reason).
- src/elements/beam_line.jl: guard `_guard_spec_label` (5th of `_PLACEMENT_OVERRIDE_GUARDS`) via
  `_reject_label_placement_override`; `_line_has_own_state` skips labels (a labelled line still dissolves).
- src/tasks/Tasks.jl: the hook-in-whole-line message's "own parameters" list skips labels (twin of own-state).
- src/lattice/toml.jl: `_toml_declared_keys` reads the tuple; `_toml_element_hint` falls back to
  `_KIND_INDEPENDENT_PARAMS`; `_toml_check_labels` located on the element and line writers and readers.

## Red (base 362b5f2 src, new tests) -- log /tmp/claude-octopus-s9c/TL/red_base.log
Command: base src restored (`git checkout -- src/`, the WIP src saved as /tmp/claude-octopus-s9c/TL/src_wip.patch
and re-applied, verified identical), `jl-TL --project=. --threads=4 test/run_extracted_testsets.jl <5 titles>`; exit 1.
- "Spec labels: ..." 2 pass / 4 error (UndefVarError `_KIND_INDEPENDENT_SPEC_KEYS`: the table did not exist).
- "The class form's `template` label: ..." 209 pass / 159 fail / 1 error; first failing line
  `getparam(d, :template) == "TPL" && getparam(d, :name) == "D"`, kind = aperture (the class form stored no label),
  x33 kinds for each of: label stored, chain, knob resolution, retyping; 24 refusals absent (a Symbol/""/3/nothing
  label accepted); the line label made the line own-state; `s.template = "Q2"` refused as "no parameter template".
- "Machine snapshot: ..." 1 pass / 10 fail / 1 error (no labels written; `template = 3` not refused at its path).
- "Machine description: the class form derives ..." 173/3 fail (the edited (a), (c), (f) lines).
- "Placement overrides: every route runs the one guard list ..." 84/9 fail (the new guard's cases).

## Synthetic omissions of the tripwire (each injected, run, reverted; src verified identical to the patch after)
- `_toml_declared_keys` back to the hand copy `(..., :name, :numeric_type)`: "Spec labels" 637 pass / 35 fail, one per
  kind, `key in O._toml_declared_keys(meta)` Evaluated `template in Set([...])`, kind = aperture first.
  Log /tmp/claude-octopus-s9c/TL/omission_declared.log.
- `_warn_unknown_spec_keys` without the tuple: 637 / 35 fail, "Log Test Failed ... unknown = [:template]" kind =
  aperture first. Log /tmp/claude-octopus-s9c/TL/omission_warning.log.

## Green (worktree src) -- logs green1.log, green2.log
- "Spec labels: ..." 672/672; "The class form's `template` label: ..." 369/369; "Machine snapshot: ..." 13/13;
  "Machine description: the class form derives ..." 176/176; "Placement overrides: every route runs the one guard
  list ..." 93/93.

## Other checks (worktree tree)
- Sweeps extracted (log sweeps.log): "No method grows a Core.Box outside the argued allowlist" 5/5; "No docstring is
  detached by comment lines" 11/11; "Every export is documented" 1/1; "Architecture integrity" 49/49.
- validate_element_metadata(): passed, 0 errors (checks_after.log). element_help class-form line names the label in
  both forms (:quadrupole, QuadrupoleSpec, :sbend, RBendSpec, and an instance): true.
- Registry snapshot: `write_registry_snapshot` to scratch, diff against docs/registry_snapshot.md: EMPTY (no public
  object changed; `template` is in no schema). docs/registry_snapshot.md untouched.
- MAD-X translator (item 7): FLATTENED. probe /tmp/claude-octopus-s9c/TL/probe_madx.jl on madx/cell.madx
  (`Q: QUADRUPOLE, L=1.0; QF: Q, K1=1.0; ...`): cell/qf stores [L, bend_model, integrator_order, kn, name, nst], no
  template. Follow-up for the coordinator (no change in this batch): the translator could build a class element
  through the class form (or stamp `template = "Q"` when the parent is a user element), so a translated lattice
  carries the MAD-X class relation.
- ElementParameterEffectivenessContract metrics, base 362b5f2 src (checks_base.log) vs worktree (checks_after.log):
  IDENTICAL -- status passed; carried 35; checked 631; rejected 30; unperturbable 36; undecided 66; exemptions
  applied/declared 27/27; stale 0; ignored 0; weak_evidence 11; expression_checked 379; broken/skipped kinds 0.
  (The ratchets do not move: `template` is in no schema, so the sweep never meets it; `CARRIED_ELEMENT_PARAMS` now
  holds `name` and `template`, built from `_SPEC_LABELS`; the suite pin `carried == length(registered_element_specs())`
  holds unchanged.)

## Neighbours re-walked
- Routes that copy stored parameters: keyword rebuild `ctor(; params(spec)...)` (35/35 kinds pass unknown keys
  through: probe2 + the registry sweep), flexible form, `_with_numeric_type`, `resolve_knobs`, typed form
  `Spec{T}(; ..., template)`, `_stored_only_keys` carry in `_derive_spec` (untouched; the label is set before the
  rebuild), `with_overrides` (shares specs; a line's `own` keeps the label: overrides.jl:188 left as is, it excludes
  only name/entries which it passes separately), `@elements` (passes through; pinned in the snapshot testset).
- Readers of `name`/`numeric_type` grepped across src/: Knowledge.jl (warning, setproperty!, set_param!), toml.jl
  (declared keys, hints, element and line writer/reader), Contracts.jl (CARRIED), beam_line.jl (guards 3/4, own state),
  Tasks.jl:1363 (the own-state twin in the whole-line hook message), Lattice.jl:623-690 (numeric checks: a String is
  no float, unaffected), BPMObserver/BeamObservers/RunArtifact `:name` hits are observer/probe names, not spec keys.
- CPU/CUDA twin: nothing CUDA-reachable changed (the label is never compiled); runs CPU-only (CUDA hidden), stated.
- The U12-8 control / class-form restore (core.jl): the registration's side effects did not change
  (`_install_class_form!` untouched), so no restore needed extending; core.jl run under only=core.

## only=<file> runs (under the suite lock, CPU-only: CUDA_VISIBLE_DEVICES= ; logs only_<file>.log)
- only=lattice_machine (first run, before commit): exit 1 -- 4 failures in "The class form's reference replaces the
  template's stored reference keys ... (plan step 5b, lead R1-3)" line 1435, `params(derived) == params(ctor(; rest...,
  name="D", reference=ref))`: the derived spec now also stores `template = "T"` (an expected consequence of item (a),
  a pin comparing a class-form result with a keyword build). Fixed in the test (the keyword build given
  `template = "T"`); the block re-run extracted: 35/35 (refkeys.log). The other 2 failures were the parallel gate's
  accounting rows reporting that file's failure. A re-run of only=lattice_machine on the commit is queued.

## Commit
- 58ab8f6 feat(lattice): the class form stores a template label, one table of the kind-independent stored keys
  (branch worktree-agent-adedea52547690e13, on 362b5f2).

## Proposed "as landed" sentence for addendum (a) (coordinator's note)
> *As landed (plan step 9 part (c), unit TL, 58ab8f6):* the one table is `_KIND_INDEPENDENT_PARAMS` /
> `_KIND_INDEPENDENT_SPEC_KEYS` (name, numeric_type, template) with the labels `_SPEC_LABELS` (name, template) in
> src/knowledge/Knowledge.jl; `template` is declared by no kind's schema (so the parameter lists, the construction-help
> mention rule, the registry snapshot and the effectiveness contract's metrics are unchanged) and is accepted by every
> kind through the table; every friendly constructor already passed an unknown keyword to its stored dictionary
> (35 of 35), so no wrapper was needed; a `template` keyword on the class form is refused by name (the form records
> the label itself); a line may carry one as a label (it keeps no line whole); the MAD-X translator flattens a class
> element, so a translated lattice carries no label (a follow-up).

## Proposed text for the batch record
Item (a), the class form's `template` label (unit TL, 58ab8f6): `QuadrupoleSpec(Q; name = "QF", k1 = 1.0)` stores
`template = "Q"` on every kind's class form (33 kinds derived in the registry sweep, the RBEND alias and the sector
form over an RBEND template included; a chain records the immediate template; an unnamed template gives no key). One
table of the kind-independent stored keys replaced the hand spellings of `name`/`numeric_type` at the snapshot's
declared keys, the unknown-key warning, `setproperty!`, the contract's carried keys and the line's own-state rule; its
tripwire calls every consumer on every key for all 35 kinds (672 checks) and was red on two synthetic omissions (35
failures each). The label is a non-empty string on every route (Symbol, "", 3 and nothing refused by name on the
flexible form, the friendly constructor, a line, an assignment, set_param!, the snapshot reader at its path and the
writer), refused as a placement override (a new guard `_guard_spec_label` in `_PLACEMENT_OVERRIDE_GUARDS`), never read
by a compile (for every kind with a probe a spec with and without it compiles to runtimes equal field by field, floats
by `===`, and moves the contract's probe coordinates identically on the CPU), and round-trips through the snapshot
(format 3, `machine_diff` shows a label difference, a label naming an absent element read as written). Red on 362b5f2:
159 failures across 33 kinds in the class-form testset. Effectiveness contract metrics identical before and after.

## todo.md rows this closes / opens
- Closes the "template label" item of plan step 9 part (c) (owner decision 13 of 2026-12-05).
- Opens (proposed): "MAD-X translator: a user class element (`QF: Q, K1 = 1.0`) is flattened, so a translated lattice
  carries no `template` label; build it through the class form or stamp the parent's name (machine description,
  addendum (a) follow-up)".

## What I did NOT verify
- No GPU run (nothing CUDA-reachable changed; the label never reaches a runtime); the fast lane and the full gate (the
  coordinator's). MPI not touched.
- The compile-equality sweep compares at the effectiveness contract's working point per kind, one point each; kinds
  with no probe (none today: skipped_kinds = 0) would be missed.
- Docs under docs/design/ not edited (coordinator's); docs/guides/elements.md does not describe the class form, so
  only the `@element_spec` docstring bullet was updated.

## Questions for the owner
1. The class form given `template = "..."` explicitly is REFUSED (the label would state a template the spec was not
   derived from). The alternative was "a keyword replaces its key" (the class form's general rule). Default chosen:
   refuse; the remedy is the keyword form, which stores a label as given.
2. A `:line` may carry `template` (accepted as a label through the kind-independent table, written in its line table,
   no effect on dissolving). No route sets it (the line has no class form). Alternative: refuse it on lines by name.
3. The label is accepted as any non-empty `AbstractString` (stored as given; the class form stores a `String`).

## Lessons for experiences.md (proposed)
- "A key no schema declares still needs a decoder entry": the snapshot reader types a value by the kind's schema hint;
  a kind-independent key outside every schema decoded with no hint and no type check, so `template = 3` would have
  passed the reader. **How to apply:** when a stored key lives outside the schemas, give the codec's hint function a
  fallback to the key's own table entry, and test a wrong-typed literal at the reader.
- "A class-form pin that compares with a keyword build moves when the class form gains a stored key": the
  reference-key testset compared `ctor(template; ...)` with `ctor(; ...)` by `==` on the stored dictionaries and went
  red on the label. **How to apply:** before adding a key the class form stores, grep `test/` for comparisons of a
  class-form result with a keyword build (`params(derived) == params(ctor(; ...`) -- only=<file> found what the
  extracted runs of the touched blocks did not.
- Grep of test/ for other class-form results compared with keyword builds found one more pin:
  emittance_interface.jl "Emittance interface: a stored sigma beside emit is the removed stored key on every route,
  and the class form has no pair to replace" (`params(derived) == params(LumpedRadSpec(; ...))`, the template named
  "EI_PE"): the keyword build now gives `template = "EI_PE"`; extracted 9/9 (emit.log). Not run red separately (the
  same comparison shape as the reference-key pin, which was red under only=lattice_machine).
- Commit a34cd07 test(lattice): the two pin updates.
- Other class-form call sites in test/ re-run extracted (neigh.log), failed blocks 0: "The strong beam's removed
  spellings ..." 66 pass + 1 broken (pre-existing); "The strong beam's physics form stores the bunch ..." 14/14;
  "Element constructors: the crab cavity infers N ..." 97/97; "Luminosity channels carry their arc position ..." 35/35;
  "Weak-strong luminosity channels are labelled by element name ..." 23/23.
- only=contracts_metadata (on a34cd07): exit 0, "Testing Octopus tests passed"; core.jl ok 4.4 min, contracts_metadata.jl
  ok 14.7 min. CUDA hidden: the CUDA-gated testsets skipped (reported Broken/skipped), incl. the CUDA half of the
  public-configuration effectiveness check (rp.status = :skipped). Log only_contracts_metadata.log.
- Neighbour files extracted whole (neigh_files.log; my driver /tmp/claude-octopus-s9c/TL/run_neigh_files.jl feeding
  every column-0 title to test/run_extracted_testsets.jl): madx_translator 18/18 blocks green; machine_composition 16 of
  21 green, the other 5 errored on the extraction environment, not on the change (`UndefVarError: TOML`/`CUDA` not
  defined in Main, a file-level `_MDCWrappedVector` method not carried) -- covered by only=machine_composition below.
- only=lattice_machine re-run on a34cd07 (only4_lattice_machine.log): exit 0, "Testing Octopus tests passed";
  core.jl ok 4.7 min, lattice_machine.jl ok 16.3 min. CPU-only.
- Extracted (core_ec.log): "The U12-8 probe leaves the drift's class form as it found it" 2/2; "A refused
  friendly-type claim leaves the drift's class form and the registry as it found them" 4/4; "Element constructors:
  every friendly constructor's keyword, typed, positional and template spellings reach one normalization, derived
  from the registry" RED on a34cd07: 388 pass / 1 fail, kind = aperture (the one kind whose example is named), at
  `_ec_same_params(_ec_unnamed(derived), _ec_unnamed(by_keyword))` (element_constructors.jl:196) -- a third pin of a
  class-form result against its template. Fixed: the pin asserts the label for every kind (template's name, no key
  when unnamed) and compares the rest; extracted 422/422 (ec_fixed.log). Commit 7a1ed24.
- My first grep for such pins matched `<Name>Spec(x; name=...)` only and missed `F(by_keyword; name=...)` (a
  constructor held in a variable); a wider grep (`\(([a-z_]+); name = "`) found no further one (ptc_elements.jl:318
  reads only `gamma0`; lattice_machine.jl:7152 is inside the green only=lattice_machine).

## Lesson (third, proposed)
- "A grep for a call shape misses the constructor held in a variable": three pins compared a class-form result with
  another build; the third (`F(by_keyword; name=...)`) escaped a grep for `\w+Spec(x; name=` and was found by running
  the file's registry-derived block. **How to apply:** when a constructor gains a stored key, run every testset that
  iterates the registry's friendly constructors (they hold the constructor in a variable), not only the grep hits.
- only=emittance_interface (q4, started on a34cd07): emittance_interface.jl ended ok (exit 0) after 7.6 min, core.jl ok
  8.5 min; the run exits 1 ONLY on the parallel gate's accounting testset: "commit: parent 7a1ed24..., worker
  a34cd07..." for both files -- I committed 7a1ed24 (a test-only change to element_constructors.jl) while the run was
  in flight, and the accounting holds the parent's HEAD to the workers'. Every testset of both files passed; the
  emittance file is byte-identical between a34cd07 and 7a1ed24. Not re-run (the suite lock queue was hours long).
  Lesson: do not commit in a worktree while an only= run of it is in flight (the accounting reads HEAD at the end).
- only=machine_composition (q4, on 7a1ed24): exit 0, "Testing Octopus tests passed" (only4_machine_composition.log).
- only=element_constructors (q4, on 7a1ed24): exit 0, "Testing Octopus tests passed" (element_constructors.jl ok 1.8
  min, core.jl ok 5.2 min).
- NOT run as only=: madx_translator and core (queue stopped to free the suite lock): madx_translator's 18 blocks ran
  extracted green; core.jl ran as a worker in every only= above (exit 0 each time) and its four sweeps and two
  class-form blocks ran extracted green.

## Final state
- Commits on branch worktree-agent-adedea52547690e13 (over 362b5f2): 58ab8f6 (feat), a34cd07 (test pins), 7a1ed24
  (test pin). `git status --porcelain`: empty (LocalPreferences.toml untracked and ignored).
- Shared hunks the coordinator merges: docs/public_api.md (one paragraph after the class form's), test/suite/
  emittance_interface.jl and element_constructors.jl (one pin each).

## Checklist status
1. One table of kind-independent keys, every reader routed, tripwire red on 2 synthetic omissions: DONE.
2. Class form sets it (every kind, chain, RBEND/SBend): DONE.
3. Every copying route keeps it; stored form accepted; non-empty String rule on every route incl. writer: DONE (no
   wrapper needed: all 35 constructors pass unknown keywords through, pinned).
4. Never consumed: compile-equality + CPU probe sweep over every kind; CARRIED entry; contract metrics identical: DONE.
5. Snapshot: written/read, @elements round trip with chain and RBEND, absent-template label, machine_diff, format 3,
   `template = 3` refused at path: DONE.
6. Help (both forms), @element_spec docstring bullet, public_api.md; validate_element_metadata passes; registry
   snapshot diff empty: DONE (docs/guides/elements.md does not describe the class form: unchanged).
7. MAD-X translator: FLATTENED, reported as a follow-up, no change: DONE (measured).
