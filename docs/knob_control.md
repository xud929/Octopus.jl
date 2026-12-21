# Knob Control: Deferred Parameter Expressions

A knob is a named control such as `HSR.power_supply.arc_quad`. Multiple
physical parameters can share one knob. A change to the control then reaches
every element built from its live reference. The implementation lives in
`src/knobs/Knobs.jl`, `src/knobs/turn_values.jl` and `src/knobs/symbolic.jl`.

## 1. Expressions stored as data

The expression tree has four kinds of nodes.

- `KnobRef` refers to a declared knob by its full path.
- `KnobConst` stores a Float64 literal.
- `KnobCall` applies a whitelisted operator to child expressions.
- `TurnSource` selects an output from a table, a named pure function, a
  program or the absolute turn number (`TURN`).

Direct arithmetic, `@knob` and `@knob_expr` share the operator and arity
checks. The macros accept interpolated numbers and sources. A static
expression such as `2 * k` round-trips through
`knob_expression(string(e))` when `k` is a live reference. Printed turn
sources show a summary. Machine snapshots keep the data for table and
program sources in the snapshot sidecar. A named function must be
tabulated before the machine can be saved.

## 2. Semantics

**Declaration and types.** `@knob path.to.name` declares an independent knob
(unset; evaluating it before assignment is an error, never a default).
`@knob path.to.name::T` declares its value type — the default is `Float64`,
and assigned values are converted to the declared type (a lossy assignment
such as `1.5` into an `Int` knob is an error, never a truncation).
`@knob path = 1000.0` declares-and-assigns. `@knob path = expression` declares
a *dependent* knob; `@knob a = b` is an alias. A right-hand side that reads
no knob or source (`2pi`, `1 / 3`, `sqrt(2)`) is a *value*: the knob is
independent and holds the evaluated number, so `set_knob!` and the namespace
assignment drive it like any other (it used to be installed as a dependent
knob with no inputs, which nothing could assign; 2026-10-18 audit, F-182).
Dependent knobs require a `Real` declared type (expressions evaluate
numerically); non-`Real` knobs (`Symbol`, `Bool`, ...) hold plain values and
can drive non-numeric element parameters through a bare knob reference. Every knob referenced by an
expression must already be declared — declaration-before-use is what catches
typos at definition time. Redefinition is allowed and rewires the dependency
graph; cycles are rejected. Names that knob expressions read as literal
constants (`pi`/`π`, `ℯ`, `NaN`, `Inf`) or the absolute turn (`TURN`) are rejected as knob names: such a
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

**Evaluation point.** The flexible constructor accepts expressions.

```julia
q1 = ElementSpec{:crab_dispersion}(;
    zeta1 = @knob_expr(HSR.power_supply.arc_quad * HSR.current_transfer / HSR.B_rho),
    zeta2 = 0.0, zeta3 = 0.0, zeta4 = 0.0,
    tracking_method = Symplectic6DMap())
```

On a static line, `compile_runtime` calls `resolve_knobs(spec)` before
constructing an element. Its `:knob_resolution` receipt names the element,
the epoch read before the values, and the resolved parameters. A turn value
has a nominal value for compilation and use outside a task. When a task
tracks a dynamic line, it evaluates the sources on the host each turn and
passes numeric elements to the tracking kernels. See the
[turn-value design](design/turn_values.md) for the staged element coverage.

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
value* through the namespace and binds a constant snapshot. Use
`@knob_expr(...)` or the `KnobRef` returned by `@knob` to keep the binding
live.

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
  with the flexible-form remedy. Some static knob restrictions remain
  on the geometry and optics builders. For example, `LinearOptics` stores
  numeric fields. A changing advance can be supplied through `dmu` on
  `Linear6DSpec`. Counts, numerical methods and the harmonic number
  stay fixed.
- **Task recompilation follows the knob epoch.** Static knob changes reach
  an existing task at its next `execute!`. With `reference_program`,
  tracking checks for a knob move by a user hook each turn. Advancing a
  program by one turn leaves the registry and its epoch unchanged.

### Program knobs and turn values

```julia
V = @knob rf.voltage = 1.0e6
delta = TurnValue(Float32[0.0, 0.125, -0.125]; name="fraction")
voltage = V * (1 + delta)
@assert voltage == @knob_expr(rf.voltage * (1 + $delta))
@assert turn_value(voltage, 1) == 1.125e6
set_knob!(V, 2.0e6)
@assert turn_value(voltage, 1) == 2.25e6

energies = [2.5e9, 2.5001e9, 2.5002e9]
E = @knob rf.E0 = TurnProgram(energies)
@assert turn_value(E, 2) == energies[3]
ref = ReferenceParticle(:proton; E0=E)
cavity = ThinRFCavitySpec(; frequency=400e6, voltage, reference=ref)
task = TrackingTask((cavity,); reference_program=ref)
```

The absolute turn starts at zero. A table must cover the entire requested
window. A program holds the first value through `start_turn`, then advances
one entry per turn and holds the last value at the end. The table's
default nominal is zero. A program uses its first value. A function needs
an explicit nominal, such as
`TurnValue(n -> sin(n / 10); name="phase", nominal=0)`.

A matrix supplies one output per column. A function can return a tuple of
the same shape as its nominal. Use `v[1]`, `v[2]` and so on to bind
individual outputs. Using the same source in several expressions shares
one evaluation per turn. A knob holds a scalar, so select a column before
assigning a joint source to a knob. The namespace returns a live reference
for a program knob. Read addressable sources with `turn_value`.
A generator knob such as `@knob rf.walk = RandomWalk(1e-5; rng_id=9)`
advances only in its owning task. Inspect its recorded outputs with
`turn_value_provenance`. To replace a program, redeclare it with `@knob`.

Library noise sources also form expressions. For example,
`jitter = @knob rf.jitter = WhiteNoise(1e-4; rng_id=12, lane=2)` and
`voltage = V * (1 + jitter)` share one source across every use of that
knob in the plan. Supply distinct positive ids or disjoint lanes for
independent channels. Snapshot source ids retain the distinction between
a shared source and separate equal-valued inputs. A conflicting sharing
pattern on live knobs is refused. See the
[noise and recording examples](public_api.md#turn-modulation).

Tracking evaluates dynamic expressions in Float64, including on Float32
lines. The element converts to its own precision during the rebuild.
Direct arithmetic and interpolated constants require a literal that
Float64 can hold exactly. For example, `v / 3` stores the divisor 3
exactly, while `v * (1 // 3)` would lose precision in the literal and is
refused. A dual-valued knob inside a dynamic expression would lose its
derivatives and is also refused.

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
current evaluated value or `per turn`). It also lists each site and the
knobs its expressions read. Use
`knob_dependencies(e; transitive=true, turn_sources=true)` to get the knob
paths and distinct turn sources under an expression. Placement overrides report at their placement path through the merged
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

## 3. Reading expressions outside element specs

An expression stays live against the registry. `knob_value` evaluates a
static expression and passes a plain number through unchanged.

```julia
@knob ip.half_crossing_angle = 12.5e-3
e = @knob_expr(tan(ip.half_crossing_angle))
@assert knob_value(e) == tan(12.5e-3)
set_knob!("ip.half_crossing_angle", 15.0e-3)
@assert knob_value(e) == tan(15.0e-3)
```

`2 * e` builds a new expression. A conversion such as `Float64(e)`
raises an error because it would freeze the value. Use `knob_value(e)` or
`turn_value(e, n)` when a number is needed. All referenced knobs must be
declared first.

## 4. The symbolic layer

Two tiers, both consequences of the closed expression tree
(`src/knobs/symbolic.jl`):

**Native differentiation, zero dependencies.** `knob_derivative(expr, path)`
treats turn sources as constants and applies the chain rule over the
whitelist with constant folding. With
`through_registry=true` (default) it chains *through* dependent knobs'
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

**Symbolics.jl adapter, optional.** For static expressions,
`knob_symbolic(expr)` builds a Symbolics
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
- **Purity.** A function source must depend only on its turn argument and
  fixed captured data. It must return a finite scalar or fixed-size tuple.
  A snapshot can save a table of sampled values.
- **Bare names need `knobs.` or the macro for assignment.** Plain `x = 1.0`
  rebinds a Julia global and cannot be intercepted; only dotted knobs get
  native assignment syntax. This is a language constraint, and one more reason
  knobs are namespaced.
- **Simplification is minimal** (constant folding and identity elimination in
  the derivative's smart constructors). By design: the stored tree is a
  faithful record of what the user wrote; use the Symbolics adapter to
  normalize.
- **The registry is global state**, guarded by a lock. `reset_knobs!()`
  clears it. A machine snapshot stores all the knobs under its declared
  roots. Reading the snapshot checks for conflicts with live definitions
  before installing the saved controls.

## 6. Precedents

MAD-X deferred expressions (`:=`), Bmad/Tao overlays and groups, and Xsuite
`xdeps` (expression trees + dependency graph; the closest relative).
