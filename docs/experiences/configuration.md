# Metadata, defaults and options

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0237 -->
## Two spellings of one truth are reconciled by construction, not convention

- `k1` and a nonzero `kn[2]` together THROW rather than letting one spelling
  silently win; `angle` contradicts `h`/`b0` and throws; a `harmon` cavity
  compiled without its ring context carries a NaN sentinel and REFUSES to
  track rather than guessing a frequency.
- A constrained pair is one degree of freedom: `beta0`/`gamma0` are perturbed
  JOINTLY on the physical manifold, after the generic sweep "checked" beta0
  at 1.12 — faster than light (U14-4).
- A positional convenience is a second spelling of a keyword. Stage 1 of the
  API migration (2026-12-01) found all five positional families (the two
  Lorentz boosts' angle, the thin RF, accelerating and crab cavities'
  frequency) letting a keyword of the same name beside the positional argument
  win silently, the crab cavity's copy skipping the frequency check and the
  conversion to the element type (`ThinCrabCavitySpec{1}(4e8; frequency =
  -1.0)` stored -1.0), and the typed forms resolving an unequal `numeric_type`
  keyword in opposite directions (the RF cavity took the keyword, the other
  33 kinds the parameter). The reconciliation is a test, not a convention:
  `test/suite/element_constructors.jl` derives every positional convenience
  from the constructors' methods (one positional argument named as a declared
  parameter), refuses the duplicate on each and the unequal type on every
  typed form, and pins the derived set by name, so the next convenience fails
  there until it is covered.
- A name stored twice is two spellings too, and removing one moves the check.
  Before API migration stage 2 a `Lattice` stored a name beside its top
  line's, and 140 of the 534 lattice constructions the stage's census logged
  in the suite gave them different values; a snapshot could key a lattice
  apart from its line, and the old adoption idiom `Lattice("R"; line = L)`
  would have silently doubled every path to `R/R/...` once a name meant a
  composition. Stage 2 reads the name from the line instead (`lattice.name`
  delegates), refuses the equal-name spelling by name, and refuses the
  two-name snapshot with both remedies. The cost of one spelling on a MUTABLE
  object is that construction-time checks no longer hold: a machine's key
  uniqueness is re-checked at every lookup, export and task admission
  (`_machine_names`), because renaming a top line now renames a key.

<!-- L0649 -->
## A keyword one solver ignores is a second keyword

- `batch_mode` was spelled identically on three solvers and meant three
  things: the soft-Gaussian read it on both backends, the PIC pair loops read
  it on CUDA and scheduled by their own mesh rule on CPU, and the spectral
  solver had no such field while its two backends disagreed by construction
  (2026-09-04). The owner's rule -- reuse keywords, invent none -- has a
  flip side: a shared spelling is only reuse when every consumer reads it,
  and the receipt is how that is checked. Since every route records the
  requested mode beside the schedule that ran, a tripwire derived from the
  solver tree can assert the shape once for all of them, and the next solver
  cannot join without it.
- Where a request cannot be honoured (a mesh that cannot batch, a map with no
  order, a device with one schedule), the honest landing is three things at
  once: the receipt shows the request beside what ran, the schema declares
  the dependency or the backend, and the report says inactive. Silence and a
  throw were both wrong here: the default value is the one that cannot act.

<!-- L0924 -->
## Re-price accepted limitations after every campaign

- The curved-girder exit patch was measured wrong at dx·θ, documented, warned
  about, and ACCEPTED in 2026-08-05 — correctly, because closing it "needs a
  real accumulated-frame survey, which is a feature, not a patch". The
  floor-plan campaign then built exactly that feature for a different reason,
  and the limitation's price collapsed: the closure (2026-08-16) was one
  generalised frames function plus a walker over machinery that already
  existed, exact at 2.3e-16 where the acceptance had tolerated 4e-4. An
  accepted limitation is a decision priced against the machinery of its day;
  when a campaign lands new machinery, re-read the accepted list — one of its
  prices has usually just dropped.
- Second instance (2026-08-19): `GaussianPoissonSolver` was deliberately
  denied `luminosity_schedule` because scheduling could save no compute (the
  by-product, ~0%). The run artifact changed what the schedule MEANS — which
  turns get a row — and that half applies to every solver, so the refusal's
  price collapsed and the keyword completed the set with reporting-only
  semantics. A refusal is priced against what a knob DID at the time; when a
  campaign changes what the knob means, re-read the refusals too.

<!-- L1317 -->
## A docstring template is a hand-copy the suite never runs

The `@element_spec` docstring carries a fill-in template of an element
declaration. When the Twiss analysis object landed (stage 4b, 2026-09-12)
the template kept `analyses = [PlaceholderAnalysis]` beside
`tracking_methods = [Symplectic6DMap]`, and the handoff ruled that it
"stays". Stage 5 (2026-09-13) then added the tripwire that derives the
required analysis set from the tracking methods: from that commit on, a
kind copied from the template would have failed the suite on the spot,
and nothing would have said so before the copy was made, because a
docstring is text the tests never execute. The readiness audit caught it
and the template now declares the analysis the rule requires.

Rule adopted: when a tripwire starts deriving a set from declarations,
grep the docstrings and guides for every TEMPLATE a reader is meant to
copy and make each one pass the new rule in the same commit; a template
that the suite's own rule rejects is a trap, not documentation. The
tripwire protects the tree, not the reader who copies stale text.

<!-- L1764 -->
## A docstring above `function (::Type{T})(...)` binds to `Core.Type`

The crab cavity's modulation paragraph sat above its parametric constructor
and was bound to `Core.Type`, so `?ThinCrabCavitySpec` showed no
`phase_noise` while `?ThinRFCavitySpec`, whose constructor is a plain method
on the name, showed it. The detached-docstring sweep could not see this,
because the docstring IS attached, to the wrong binding; the tripwire now
refuses any Octopus docstring bound outside the module. The rule: a
docstring for a type goes on the type, and a sweep that checks attachment
must also check where.

<!-- L2182 -->
## A convention is one function

Batch 3 of the audit's fix campaign met the same defect in five dresses: a luminosity
scale with two conventions, a slicing-method alias list spelled in three places, a
deposit-method pair hand-written at every validator and message, a hook-kind table that
existed only in the code that happened to warn, and a namespace prefix matched by
`startswith` in one view and by the dot in another. Each fix was one table or one predicate
that every consumer reads (`_LONGITUDINAL_SLICING_METHODS`, `_PIC_DEPOSIT_METHODS`,
`_HOOK_KINDS`, `_knob_under_prefix`, `LongitudinalSlices.live`) and a tripwire that derives
the consumers from it, so a second spelling cannot grow back unnoticed. Where two units
held the two halves (unit M's predicate, unit K's twin), the integrator joined them on the
merged tree with a red run first.

<!-- L2225 -->
## Nothing is accepted for its shape alone

A Bool where a number is expected, a `hvoffset` key nobody reads, a longitudinal
component the rigid Gaussian's field ignores, a differentiation variable that is not a knob,
a `sigma` beside an `emit`, a second spelling of the coupling coefficients: each was
accepted and silently ignored or silently overridden (F-122 to F-124, F-181, F-185, F-199,
A-6). The repaired constructors refuse each by name at construction, before anything is
activated or drawn, so a refusal consumes no stream and a configuration the code did not
read cannot look like one it did.

<!-- L2274 -->
## A declared default is read from the one place it is declared

Five runtime constructors restated their parameters' defaults beside a `getparam`
fallback, or read a defaulted key with a bare `spec.params[key]`, so a raw
`ElementSpec{:crab_dispersion}(; zeta1=0.1)` was refused for the keys it was allowed to
omit while the schema said otherwise (F-93, after batch 1's by-name refusal had reached
past the required keys). `_declared_param(spec, key)` reads the schema's default when the
spec carries no value and refuses by name only a key the schema requires; the same rule
made `bend_fringe` a per-kind declaration (PTC's BEND_FRINGE, on for the bend, off for the
straight kinds) instead of one switch carrying two meanings (F-160). The batch-2 validator
compares every declared default on two bases, so a constructor that restates a default
wrongly is caught; one that reads it from the declaration cannot restate it at all.

<!-- L2517 -->
## An option whose rule can never pick one of its values must say so

`preferred_form = :auto` promised "the admissible Edwards-Teng form with the
larger area weight, ties to form 1". The rule is correct, and under the
analysis's own labelling (mode 1 = the x-dominant mode) it is also a constant:
form 1's weight `1 - u` always exceeds form 2's `u`, and form 1 is admissible
whenever the pair is. Nothing was wrong in the code; the description invited a
reader to expect form 2 from `:auto` in a strongly coupled ring, and the first
such reader was the owner, asking during the LinearOptics design whether the
analysis ever presents form 2. The 2026-11-21 second batch (design D13) kept
the rule, wrote the consequence into the option's description and both
docstrings, and pinned it with a tripwire over coupled fixtures.

How to apply: when an option's rule depends on a convention the code fixes
elsewhere (a labelling, an ordering, a sign), state the resulting constant in
the option's description, and add the tripwire that would fire if the
convention moved.

<!-- L2535 -->
## A zero "undefined" enum member is a third branch in every kernel

`XYCouplingMode` carried `XY_UNDEF = 0`, "the identity", beside the two
Edwards-Teng forms. It bought nothing: zero coefficients in the default form
give the identity (in form 2 they give the plane exchange, which is what form 2
means). It cost a branch in the tracking kernel, in the inverse and in
the cross-backend rounding class, a coefficient check so that nonzero
coefficients beside it would not be ignored silently (D8), a sentence in two
docstrings and the mode metadata, and a value the effectiveness sweep had to
visit. The 2026-11-21 third LinearOptics batch retired it (D14).

How to apply: an enum of conventions should hold conventions only. When a
"none" or "undefined" member is spelled equally well by a neutral value of the
parameters it governs, do not add it; if it exists, retire it as its own
commit (the symbol-removal class), since every reader of the enum is a site.

<!-- L2756 -->
## A loop over a registry in a later file is include order in disguise

The class form of the same batch (unit U8) was first generated by a loop over
`ELEMENT_META_BY_KIND` in a file included last in `src/elements/Elements.jl`,
and the registry-derived smoke run found the aperture without one: its spec
registers from `src/elements/aperture.jl`, included from `src/Octopus.jl` after
`Elements.jl` because its runtime needs the loss record. "Derive it from one
source" is not satisfied by a loop that runs once at a time of its own
choosing; the registration (`_install_class_form!`, called where
`ELEMENT_META_BY_KIND[kind] = meta` is written) is the one place every kind
passes, whenever it passes, and the method body it points at may live
anywhere in the module since it is resolved at the call. The suite's tripwire
now derives every registered kind, so a kind registered later would fail the
suite rather than silently lack the form.

<!-- L2852 -->
## A restore written against yesterday's registration misses today's side effect

The suite's U12-8 control (2026-09-07) registers a scratch element kind with
`DriftSpec` as its friendly constructor and restores afterwards every
container the registration wrote: four of them, derived from the registering
function's source so that a fifth could not join unrestored. On 2026-11-26
the registration gained a side effect that is not a container, the class
form `(::Type{DriftSpec})(template::ElementSpec)` installed by `@eval`, and
the control's restore was complete for the old registration and silent
about the new one: every `DriftSpec(template)` after that block derived a
`u12_8_probe`. Nothing failed, because in the single-file suite every
consumer of the drift's class form happened to run before the control; the
2026-11-27 split put the structural sweeps first and the next gate's fast
lane was red 231 rows in (`history/suite_split_2026_11_27.md`, section 2).
**Why:** a restore enumerates the effects it knows; a side effect added to
the registration later is outside the enumeration, and a method is not a
container. **How to apply:** when a registration or constructor gains a
side effect, grep `test/` for every call that registers and restores it in
the same commit and extend each restore (here `_install_class_form!` of the
displaced meta); write the control that checks the restore from OUTSIDE the
block (an `@eval`ed method is a world-age matter inside it); and treat a
reorder of the suite -- a split, an `only=` run -- as the instrument that
finds such leaks, which is one more reason for testsets that do not depend
on their order.

<!-- L3642 -->
## A typed keyword is not a named refusal

`StrongStrongTask(...; loss_report = :yes)` with the keyword typed `::Bool` reports, on Julia 1.12,
"TypeError: non-boolean (Symbol) used in boolean context", naming neither the keyword nor the task
(plan step 4, unit A2). A public option's "invalid values refused by name" needs an explicit check
(`_validated_loss_report` serves both task kinds now); the other `::Bool` public keywords share the
gap (a `todo.md` row). Closed by plan step 5b: one helper, `_require_bool`, on 59 public slots and the
element flags; a `Union{Nothing,Bool}` annotation, by contrast, is reported with the keyword's name.

<!-- L3696 -->
## A refusal of a retired name is a read of it

Stage A made the strong-strong harness refuse the four retired `OCTOPUS_*_SLICE_PAIR_GREEN_*` variables
by name. The harness, and the EIC benchmark beside it, check that their header names exactly the
variables their body reads as string literals; the refusal's `haskey(ENV, "...")` is such a read, so both
scripts died at load ("header drift") and four suite testsets that run them went red in the diagnostic
(no targeted check had run them). **How to apply:** a refusal added to a script with a header-drift check
names the refused names in the header ("read only to be refused"), and a renamed harness variable is
checked by loading the harness, not only by grepping it.

<!-- L3988 -->
## A moved example moves every measurement that defaulted to it

Moving the registry examples to machine values (plan step 8, the owner's answer 14) moved measurements that never
name an example: the effectiveness contract falls back to a kind's example where it has no curated probe, and the
thin crab cavity's `frequency` at machine strength moved the map below roundoff, so the contract's expression arm
failed; the GPU survey re-ran an accelerating line from turn 0 with the exit reference until the new beam check
refused it. **How to apply:** before moving an example, grep the fallbacks (`example_spec`, `meta.example`) as well
as the literals, and route every measurement that must not move through one point function
(`_example_measurement_point`); a harness that re-runs a single-pass line restores the beam's entry reference.

<!-- L4037 -->
## A key that gains a second meaning on another route inherits every reader of the first

Unit CP of the rounding triage stored a strength-route cavity's particle as the voltage route's `mc2` and `charge`.
`_declared_reference_eps` read a stored `mc2` as "the precision the energy was given in", right on the voltage route
where `e0 / mc2` makes the energy, wrong on the strength route where `mc2` enters no energy: a Float32 `mc2` beside a
Float64 `gamma0` widened the energy tolerance to 4 eps(Float32) (red: a 1e-9 energy error accepted). The unit's own
neighbour walk caught it before it landed. **How to apply:** when a stored key starts being written on a new route,
grep its readers (`getparam(spec, :k`, `hasparam(spec, :k)`) and ask of each whether it assumed the old route.

<!-- L4046 -->
## A friendly constructor is a reader of its own stored form

"Store the particle only through `reference`" was not an option for unit CP: the class form and the keyword rebuild
(`ctor(; params(spec)...)`, `ctor(template; ...)`) hand a constructor the keys a spec stores, so a stored form the
constructor refuses breaks the rebuild of every element built through the new route. The flat spelling became legal
with the same meaning. **How to apply:** before adding a stored key that only one keyword route writes, rebuild an
element of that route through the class form and the keyword form; the sibling of "A writer must refuse what its own
reader refuses".
