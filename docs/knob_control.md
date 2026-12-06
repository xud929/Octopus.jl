# Knob Control: Deferred Parameter Expressions

Design note for the `@knob` subsystem (`src/knobs/Knobs.jl`,
`src/knobs/symbolic.jl`). A knob is a named value such as
`HSR.power_supply.arc_quad`; element parameters may be *expressions* over
knobs, stored as data and evaluated when the tracking line or lattice is
built. One knob then drives many element parameters — the classic
`Q1.K1 = K`, `Q2.K1 = -K` pattern, or a single half-crossing-angle knob
feeding the Lorentz boost pair and every crab-cavity strength.

## 1. Design: expressions stored as data

A knob-controlled parameter is stored as a small **closed expression tree** —
an *intermediate representation*, meaning the formula is kept as a plain data
structure rather than as executable code. Three node types:

- `KnobRef` — a reference to a knob by flattened path;
- `KnobConst` — a numeric literal;
- `KnobCall` — a whitelisted operator (`+ - * / ^`, `sqrt`, trig/hyperbolic,
  `exp`/`log`, `abs`, `min`/`max`, …) applied to child expressions.

Storing the formula as data is the accelerator-code mainstream: MAD-X deferred
expressions (`:=`) and Xsuite's `xdeps` dependency system are both expression
trees with explicit dependency graphs, and Octopus follows that line. Keeping
the tree *closed* — exactly these three node types over a fixed operator
whitelist, rather than arbitrary Julia code — is what buys every property this
codebase's rules ask for (`AGENTS.md`): definition-time validation (unknown
knobs, unsupported operators, wrong arities, dependency cycles are all
immediate errors — never silent), lossless printing
(`knob_expression(string(e)) == e`), plain-struct serialization, static
dependency extraction, native symbolic differentiation, and a 1:1 mapping to
external symbolic packages. Knob expressions are data, not programs: there is
deliberately no control flow. If an operation is genuinely missing, extend the
whitelist with a *named pure function* — the name stays in the stored tree, so
introspection degrades gracefully instead of silently.

## 2. Semantics

**Declaration and types.** `@knob path.to.name` declares an independent knob
(unset; evaluating it before assignment is an error, never a default).
`@knob path.to.name::T` declares its value type — the default is `Float64`,
and assigned values are converted to the declared type (a lossy assignment
such as `1.5` into an `Int` knob is an error, never a truncation).
`@knob path = 1000.0` declares-and-assigns. `@knob path = expression` declares
a *dependent* knob; `@knob a = b` is an alias. A right-hand side that reads
no knob at all (`2pi`, `1 / 3`, `sqrt(2)`) is a *value*: the knob is
independent and holds the evaluated number, so `set_knob!` and the namespace
assignment drive it like any other (it used to be installed as a dependent
knob with no inputs, which nothing could assign; 2026-10-18 audit, F-182).
Dependent knobs require a `Real` declared type (expressions evaluate
numerically); non-`Real` knobs (`Symbol`, `Bool`, ...) hold plain values and
can drive non-numeric element parameters through a bare knob reference. Every knob referenced by an
expression must already be declared — declaration-before-use is what catches
typos at definition time. Redefinition is allowed and rewires the dependency
graph; cycles are rejected. Names that knob expressions read as literal
constants (`pi`/`π`, `ℯ`, `NaN`, `Inf`) are rejected as knob names: such a
knob could never be reached by an expression, so the registry and the
expression language would silently disagree about one name.

**Namespaces are names, not modules.** `HSR.power_supply.arc_quad` is
flattened to the single key `Symbol("HSR.power_supply.arc_quad")` in a flat
registry; `list_knobs("HSR.power_supply")` and `knob_report(prefix="HSR")`
give the hierarchical views. A prefix is a namespace, not a string: it
selects the knobs under it (and a knob whose whole path it is), so
`list_knobs("HSR")` never lists `HSRx.y`, and `list_knobs("HSR.power")` is
empty when the namespaces are `HSR.power_supply` and `HSR.powerful`
(2026-10-18 audit, F-182).

**Assignment.** Declaring a dotted knob binds its root namespace (`HSR`, `ip`,
...) as a `KnobNamespace` constant in the calling module, so afterwards plain
Julia syntax reads and writes knobs — no strings:

```julia
@knob ip.half_crossing_angle::Float64 = 12.5e-3
ip.half_crossing_angle              # read: 0.0125
ip.half_crossing_angle = 15.0e-3    # assign
```

The exported `knobs` constant is the root namespace covering every knob, which
is also the assignment path for *undotted* knobs (`@knob x` then
`knobs.x = 1.0`) — a bare global name cannot intercept `x = 1.0`, which in
Julia simply rebinds the variable.

The root constant (`ip`, `HSR`) is created at run time by the first dotted
`@knob` naming it, in the calling module. A function that declares a root and
then reads it through that constant *in the same body* was compiled before
the binding existed: Julia 1.12 warns of an access to a binding in a world
prior to its definition world, and a future release will make it an error
(2026-10-18 audit, F-184). Inside one function, use the forms that need no
run-time constant — `knobs.ip.half_crossing_angle`, `knob_value`, `set_knob!`
— or declare the root at top level first (every top-level statement is a new
world, which is why the examples above are silent). The macro form `@knob x = 1.0` and the
programmatic form `set_knob!(:x, 1.0)` (accepting `Symbol`, `String`, or
`KnobRef`) do the same thing; all of them convert to the declared type,
invalidate dependents, and bump the epoch.

**Mutation and invalidation.** Assigning a dependent knob is an error (change
its inputs or redefine it). Dependent values are memoized and invalidated
transitively through the reverse dependency edges. Every mutation bumps a
global epoch (`knob_epoch()`).

**Evaluation point.** Element parameters carry expressions through the
flexible constructor,

```julia
q1 = ElementSpec{:crab_dispersion}(;
    zeta1 = @knob_expr(HSR.power_supply.arc_quad * HSR.current_transfer / HSR.B_rho),
    zeta2 = 0.0, zeta3 = 0.0, zeta4 = 0.0,
    tracking_method = Symplectic6DMap())
```

and are resolved at exactly one place: `compile_runtime` calls
`resolve_knobs(spec)` immediately before the runtime constructor, replacing
every knob expression (scalars and tuples of scalars) with values. Runtime
tracking objects therefore never carry knobs — they stay compact, isbits, and
GPU-compatible, and the kernels are untouched. Each resolution emits a
`:knob_resolution` execution-audit receipt naming the element kind, the epoch
(read before the values, so the receipt never pairs an epoch with values
older than it) and the resolved values.

**Binding an existing element.** Element parameters are properties of the
spec, so an element defined first can be bound to a knob afterwards:

```julia
q1 = ElementSpec{:crab_dispersion}(; zeta1 = 0.0, zeta2 = 0.0, zeta3 = 0.0,
    zeta4 = 0.0, tracking_method = Symplectic6DMap())
q1.zeta1 = @knob_expr(HSR.arc_k1)     # live binding
```

Property assignment is validated against the element's registered parameter
schema (unknown names are typos and are rejected with the valid list; new
metadata keys go through `spec.params[:key] = value`), and every in-place
parameter mutation bumps a global *spec epoch* that task caches check next to
the knob epoch — so a binding added after a task was built reaches that task
at its next `execute!`, exactly like a knob assignment. One trap to know:
`q1.zeta1 = HSR.arc_k1` (without `@knob_expr`) reads the knob's *current
value* through the namespace and binds a constant snapshot; only
`@knob_expr(...)` stores the live expression.

Two consequences to know:

- The **friendly constructors accept knob expressions** since the
  machine-description stage 2 (design D10 in
  [`design/machine_description.md`](design/machine_description.md); record
  [`history/machine_description_stage2_2026_11_25.md`](history/machine_description_stage2_2026_11_25.md)).
  Before it they converted every parameter eagerly (`T(value)`) and refused
  an expression with a directed error. The rule is "convert a number, keep an
  expression": the typed-form conversion and the typed-by-hand constructors
  convert a number to the element's numeric type and store an expression as
  the tree it is, and the folds (`k1`/`k1s` into `kn`/`ks` through
  `_fold_named_strengths`, the bend's `angle / L`) build whitelisted
  expression nodes when an operand is an expression, so the stored parameters
  remain the folded, flattened ones a flexible-form spec would hold. A
  derivation the tree cannot express still refuses the expression by name
  with the flexible-form remedy; what still refuses, each by name with its remedy: the RBend `chord` with an expression `angle` (the zero-angle guard has no tree); the strong beams' `beta`, `alpha`, `sigma`, the coupling coefficients and the covariance (derived and validated at construction; the remedy is the flexible `ElementSpec{:thin_strong_beam}` form with the knob in a covariance entry); the inert third components `angle[3]` and `curvature[3]` (and `mean[6]`, until the `mean` keyword was removed by the API cleanup of 2026-12-05 and its stored key refused on every route by plan step 4); the Gaussian strong beam's `sigz` and `sigma_delta` beside a dispersive `LinearOptics` point; the cavity's `harmon`; and every entry of a `LinearOptics` point (`beta`, `alpha`, `R`, `zeta`, `eta`, `mu`, `dmu`), kept numeric on a measurement: one knob in `beta[1]` turns four of the thirty-six entries of a `Linear6DSpec` matrix into six-node trees whose evaluation costs about 80 times the numeric build, and one knob in `R` makes the Edwards-Teng block a 46-node tree (the committed harness `history/machine_description_stage2_2026_11_25_optics_trees.jl`). The flexible `ElementSpec{kind}(; ...)` form stays as the
  deferred path, and as the path the TOML loader of stage 4 (D13, proposed)
  will take; it must supply every parameter its runtime constructor reads,
  exactly as each element's `construction_help` documents.
- **Task recompilation is epoch-based.** `TrackingTask` and `StrongStrongTask`
  cache compiled runtime lines; lines containing knob parameters record the
  epoch and recompile when it has moved. A knob assignment therefore reaches
  an already-constructed task at its **next `execute!`**. Mid-execution
  turn-dependent modulation is the element-owned `TurnModulated` wrap with
  the pure per-turn `update` hook (design note
  `docs/design/turn_modulation.md`): a knob resolves at compile into the
  nominal element and a rule adds its per-turn offset at run time on top of
  it; extending the epoch check into the turn loop is recorded as future
  work below.

**Verification.** `validate(KnobEffectivenessContract())` checks the whole
chain at the consumer boundary: a knob-driven element tracks identically to
its directly-parameterized twin; a knob assignment recompiles the same task
object; the audit receipt is emitted; and the unset/cycle/dependent-set guards
fire. Knob entry points are listed in `docs/registry_snapshot.md` ("Knob
Control").

## 2a. Two reports: the registry and the wiring

`knob_report()` is the **registry** view: the declared knob namespace, its
values and dependent-knob structure. It deliberately does not know where
expressions ended up — expressions are plain values, copied freely through
placement overrides, line expansion and spec merges, and a global registry
of bindings would go stale the way stored copies always do here.

`knob_report(elements; prefix, io)` — a line spec, a `BeamLine`, or a tuple
— is the **wiring** view, derived on demand from the specs themselves: per
knob, the driven sites (provenance path, parameter, expression text,
current evaluated value); per site, its expressions and the knobs they
read. Placement overrides report at their placement path through the merged
view; tuple-nested strengths report with their index (`kn[2]`); a bare
`KnobRef` binding is a wiring edge to that knob. The scope is the container
you hand it — the same knob can drive two lines differently — and **an
expression bound to a plain Julia variable is invisible by design**: it
drives nothing until it is stored on a spec parameter, and findability
begins there.

The reference designs, measured (2026-08-14): Tao prints an overlay lord's
slaves with expression text and evaluated contributions, and a slave's
"Controller Lord(s)" (Bmad *sums* stacked overlays into one attribute,
where an Octopus parameter holds exactly one expression); Xsuite's
`.xdeps.info()` reports per-variable `controlled_targets` from a live
global graph, affordable there because every assignment flows through its
ref/view machinery; MAD-X has the forward direction only (`show` prints
definitions with `:=` expressions); elegant freezes its RPN expressions at
parse and has neither.

## 3. Reading values; expressions outside element specs

`@knob_expr` returns a first-class expression object — it is not tied to
`ElementSpec`. Store it anywhere and evaluate it with `knob_value` when the
number is needed; the expression stays *live* against the registry
(`knob_value` of a plain number returns it unchanged, so a parameter that is
either a number or an expression can go through the one call):

```julia
ip.half_crossing_angle                       # read a knob via its namespace
knob_value(@knob_expr(ip.half_crossing_angle))   # the same, programmatic

e = @knob_expr(tan(ip.half_crossing_angle) / sqrt(ele.crab_beta_x * ele.beta_x))
knob_value(e)                    # 0.001376...  evaluated at 12.5 mrad
ip.half_crossing_angle = 15.0e-3
knob_value(e)                    # 0.001651...  same object, re-evaluated
```

Evaluation is memoized through the registry and invalidated by knob
assignment, so repeated `knob_value` calls are cheap. A free-standing
expression is also the input to every analysis and serialization entry point:
`knob_dependencies(e)`, `knob_derivative(e, @knob_expr(path))`,
`knob_symbolic(e)`, `knob_to_expr(e)`, and the lossless
`string(e)`/`knob_expression(s)` round trip (validation against declared knobs
happens at rebuild time). The round trip is total: non-finite constants — which
constant folding in `knob_derivative` can produce, e.g. `NaN` from
differentiating `x / 0.0` — print as `NaN`/`Inf`/`-Inf`, and the parser reads
those names as numeric literals, one reason they cannot be knob names (§2). A practical pattern: hold an expression inside a
`ScheduledAction` callback and call `knob_value` there, making a per-turn
parameter follow a knob chain during a run.

Two rules keep this safe:

- **An expression is not a number.** `2 * e` and `Float64(e)` do not silently
  evaluate — eager conversion raises a directed error. Compose syntactically
  (`@knob_expr(2 * tan(ip.half_crossing_angle))`) or through
  `knob_expression`, never by mixing expression objects into ordinary
  arithmetic; that is what keeps every stored expression validated and
  printable.
- **Referenced knobs must already be declared** when the expression is built —
  the typo check runs at `@knob_expr` time, not at first evaluation.

Element-spec parameters remain the one place the *runtime* resolves
expressions automatically (`compile_runtime` via `resolve_knobs`, §2). Any
other framework object that should accept knob expressions directly would be
routed through `resolve_knobs` the same way — a small, localized extension.

## 4. The symbolic layer

Two tiers, both consequences of the closed expression tree
(`src/knobs/symbolic.jl`):

**Native differentiation, zero dependencies.** `knob_derivative(expr, path)`
applies the chain rule over the whitelist with constant folding, and — with
`through_registry=true` (default) — chains *through* dependent knobs'
registered expressions. `knob_derivative(@knob_expr(HSR.k1),
@knob_expr(HSR.power_supply.arc_quad))` is therefore the total sensitivity
`∂k₁/∂I`, the response-matrix primitive (tune knobs, orthogonal knob
construction). The differentiation variable is looked up like every other
knob argument: an undeclared or mistyped path is refused by name (it used to
yield the constant `0.0`, a silent column of zeros in a response matrix;
2026-10-18 audit, F-181), and under `through_registry=true` a *dependent*
knob is refused with directions, because the total derivative with respect to
a quantity other knobs define is not defined — ask for the partial with
`through_registry=false`, which treats every reference as a free symbol. A
tree that names a knob since forgotten is refused by the registry-consulting
form exactly as `knob_value` refuses it. The variable may be given as a
`Symbol("m.k1")`, a `String`, or `@knob_expr(m.k1)`; a bare `:m.k1` is not a
Symbol but `getproperty(:m, :k1)`. Results are valid but only lightly
simplified; feed them to the Symbolics adapter for aggressive simplification.
Non-smooth operators (`sign`, `min`, `max`, two-argument `log`/`atan`) refuse
differentiation rather than return a wrong branch.

**Symbolics.jl adapter, optional.** `knob_symbolic(expr)` builds a Symbolics
expression with one variable per knob path; `knob_from_symbolic` converts back
through the same lowering and validation (function-object heads from
`Symbolics.toexpr` are mapped back through the whitelist). Symbolics is an
optional dependency declared under `[weakdeps]`, and how the adapter activates
depends on how Octopus was loaded. In package mode (`using Octopus`),
installing Symbolics is *not* enough: the `OctopusSymbolicsExt` extension
activates only when the session loads it — run `using Symbolics` (after
`import Pkg; Pkg.add("Symbolics")` if needed). In script mode
(`include("src/Octopus.jl")`, the developer form), the extension loader never
runs, so the adapter instead activates during the include when Symbolics is
importable from the load path — the active project and the environments
stacked after it, such as the default `@v#.#` — and a Symbolics that is
importable but fails to load (a broken precompile, a version conflict) leaves
the adapter inactive *with a warning naming the error*, not with the silent
"install Symbolics" the old bare `catch` gave (2026-10-18 audit, F-184).
`knob_symbolics_available()` is the public
query; when the adapter is inactive, only `knob_symbolic`/`knob_from_symbolic`
error (with instructions) and everything else — including `knob_derivative` —
works. The universal bridge `knob_to_expr`/`knob_expression` (expression tree ↔
Julia `Expr`/string) needs no packages at all and is the interface any other
symbolic tool can target.

## 5. Limitations and future work

- **Scalar-shaped values.** A knob holds one value of its declared type. No
  units. A knob *expression* may appear anywhere inside an element parameter
  that is a scalar, a tuple (at any nesting depth), a named tuple, or an array;
  the detector and the resolver walk the same shapes, so what is detected is
  what is resolved. Anything else — a `Dict`, a user struct — is opaque to
  both, consistently.

  This used to read "no array-valued knobs", but nothing enforced it: the
  detector tested one level while the resolver was already recursive, so an
  expression nested inside a tuple or held in a vector was *silently* left
  unresolved. The raw expression object reached the runtime constructor and the
  epoch gate treated the task as knob-free, so a later `set_knob!` never
  reached it. A limitation nothing enforces is not a limitation, it is a
  silent-wrong-answer path (2026-08-05_b audit, U13-9), so the two sides were
  made to agree rather than the shapes refused.
- **Next-`execute!` granularity.** Knob changes land when the line is next
  compiled, not mid-execution; per-turn knob ramps inside one `execute!` call
  would need the epoch check moved into the turn loop (and per-turn
  `resolve_knobs` cost accounting) — the clean extension, not done yet.
- **Bare names need `knobs.` or the macro for assignment.** Plain `x = 1.0`
  rebinds a Julia global and cannot be intercepted; only dotted knobs get
  native assignment syntax. This is a language constraint, and one more reason
  knobs are namespaced.
- **Simplification is minimal** (constant folding and identity elimination in
  the derivative's smart constructors). By design: the stored tree is a
  faithful record of what the user wrote; use the Symbolics adapter to
  normalize.
- **The registry is global state**, guarded by a lock; `reset_knobs!()` wipes
  it (tests). Serialization of specs holding knob expressions round-trips as
  plain structs, but the registry itself is not persisted with them — a saved
  lattice needs its knob definitions re-declared (or a future
  `save_knobs`/`load_knobs` pair).

## 6. Precedents

MAD-X deferred expressions (`:=`), Bmad/Tao overlays and groups, and Xsuite
`xdeps` (expression trees + dependency graph; the closest relative).
