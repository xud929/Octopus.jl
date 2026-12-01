# Standalone MAD-X source translation

This design implements the owner's 2026-11-29 direction: MAD-X source is
translated into an editable Octopus Julia lattice. TOML is an exchange and
snapshot format, not the generated authoring language. MAD-X and Python are
optional validation tools, never import-time or translation dependencies.

## Boundaries

The implementation has four stages: a location-carrying lexer; an arithmetic
and statement parser; sequential MAD-X definition resolution; and a conversion
table followed by native Julia emission. Source text is never passed to
`eval`, `include`, a shell, or Julia's general expression parser. The input
language is data. Generated Julia is ordinary trusted output code containing
native constructors and knob declarations.
Source filenames and labels remain data during emission. Diagnostic and
element-label comments normalize LF, CR, U+2028 and U+2029 to spaces; the
native constructor strings separately use Julia's escaped `repr`, preserving
the actual labels. Fresh-module tests include interpolation-looking text and
an LF comment-boundary positive control. On Julia 1.12 the proposed CR-only
comment injection does not reproduce, but comment formatting still requires
normalization rather than leaking source control characters into the script.

The converter's local field readers use closure-local temporaries, and loops
consume integrated strengths without capturing a reassigned RBEND length.
The repository's lowered-IR `Core.Box` sweep verifies this property; there is
no new allowlist entry. The finite-length element rounding declarations also
have explicit registry-example pins at the same three-turn point measured by
the backend check, with their measured bounds unchanged.

Immediate `=` expressions are evaluated when encountered. Deferred `:=`
expressions retain their dependencies until the selected lattice is built.
Element inheritance copies the parent's current attributes at declaration,
while an explicit `element->attribute` remains a deferred reference. Names
are case insensitive; quoted strings and file paths retain their spelling.
`CALL` and `CHDIR` use one virtual working directory without changing Julia's
process directory. Include cycles are refused with source locations.
MAD-X keeps distinct element and LINE namespaces; a LINE reference selects
the line when the same label also names an element. The HSR far-forward
detector assembly exercises that distinction.

MAD-X's `src/mad_eval.c:act_value` initializes an undefined scalar to zero
when it is first evaluated (its warning depends on `OPTION,VERIFY`). The
translator implements that source behavior with an unconditional,
source-located `implicit_zero` diagnostic and a native independent input.
Consequently `a=b; b=2` freezes `a=0`, while `a:=b` retains the connection.
It does not substitute zero for unavailable computational results: `TABLE`
reads are recognized as unresolved computations, and names defined or varied
inside skipped matching/macro blocks are tracked separately. If no supplied
value exists for one of those outputs and a selected field needs it,
translation fails. Unused unresolved computation definitions remain in the
report and do not prevent an independent lattice from being translated.

`LINE` supports nesting, reflection, repetition and groups. `SEQUENCE`
placements are resolved to element entrances using its reference convention,
and intervening field-free drifts are generated. Rectangular-bend source
length and physical arc length are distinguished. Negative overlaps are
errors, apart from an explicitly bounded rounding allowance on exported
decimal positions (1e-8 m). Entrances tied within that bound retain source
order: sorting a rounded zero-length pole-face kick behind the following
magnet would move it through the magnet and change the map.
An initially zero gap whose expression is live remains an explicit drift.
Its expression clamps only export-roundoff overlaps and includes an eagerly
evaluated square-root domain guard, so a later knob change cannot silently
create an overlapping sequence. Fixed `AT` markers and total sequence length
therefore remain fixed after a valid length change.

## Computations are reported, not executed

`MATCH ... ENDMATCH`, macro bodies, `TWISS`, `SURVEY` and `SAVEBETA` are
recognized and retain their source locations in diagnostics. A skipped match
means that the generated lattice uses the supplied settings, not a matched
solution. Statements inside a skipped block do not alter the definition
environment. Missing computational values needed by a lattice are errors.
Unknown commands and unsupported lattice mutations are errors, rather than
being guessed to be analysis commands. `BEAM`, `USE`, `CALL`, `CHDIR` and
element-attribute assignments are construction semantics and are interpreted.
Native knob definitions are staged until conversion succeeds; an unsuccessful
import removes only its newly installed knobs. A repeated import with a
different definition refuses a collision instead of rewiring a live model.

## Physical conversion

The conversion table is authoritative for supported source families and
attribute names. Numeric values are converted by physical meaning: GeV to
eV, MHz to Hz, MV to V, phase turns to radians, and source normalized or
integrated multipole strengths to the native map's convention. MAD-X design
`tilt` is normally Octopus `ref_tilt`, not a placement error. PTC 5.09.03's
crab conversion ignores `CRABCAVITY.TILT`; that source attribute is reported
as inert rather than applied to the native crab map. Corrector signs, sextupole
factorials and RF/crab phase and longitudinal coupling are covered by the
PTC validation campaign and its field-convention theory note. The native
finite-length element theory note owns the maps.

Independent scalar inputs become namespaced native knobs; representable
deferred arithmetic remains connected to them. The conversion report names
any dependency that must be frozen. Source labels are retained as element
names; safe generated Julia identifiers are separate from physical names.
Generated Julia ends with its `Machine` and exposes `machine` and `lattice`.

A pure straight solenoid is exact; its multipole perturbation map has fixed
order two and refuses a request for order four. Every imported bend explicitly
chooses `bend_model=:drift_kick` to match the finite-step PTC `MODEL=1`.
The current PTC source consumes `K0` on bends and quadrupoles; historical
5.03.06 ignored the bend attribute. Current bend `K0=0` means the design
`angle/L` field. The live conversion uses the existing pure knob primitives
`K0 + (1-abs(sign(K0)))*(angle/L)`, preserving that exact-zero sentinel without
freezing it. Named normalized strengths are added to `KNL/L` and `KSL/L`,
not supplied as contradictory aliases to native constructors. The divisor is
the physical arc length, including an RBEND's chord-to-arc conversion.
Source sentinels are live expressions, including `FREQ=0` selecting harmonic
frequency and `FINTX<0` selecting entrance `FINT`. The exit-fringe kill flag
also follows `FINTX=0` through knob changes. Current PTC disables a cavity at
zero resolved frequency; the native source-voltage factor remains zero in
that domain and the translation reports that rule. An initially active source
cavity without frequency or harmonic is refused. The harmonic frequency uses
the selected circumference at translation; retranslate after changing the
reference particle or overall circumference.

MAD-X 5.09.03 patch angles convert with the opposite sign to native
`PatchSpec` angles in all three planes. A source translation keeps its
`DX/DY/DS` and supplies `t_offset=-DS`. This mapping is independently pinned
in tracking and survey; the historical 5.03.06 YROTATION survey sense differs.
The existing native patch's `NonSymplectic6DMap` tag is a kernel-family tag;
line linearization operates on its actual canonical map.

The supported thin `MULTIPOLE` subset requires literal zero first entries
in `KNL` and `KSL` (an omitted or empty array also qualifies). Nonzero and
live first coefficients are refused with their source locations. In PTC
those entries have reference-orbit/dipole-geometry semantics; substituting a
native thin field kick changes both the nominal orbit and, for the normal
coefficient, the survey. Higher multipole coefficients remain live. A future
extension needs a source-backed tracking derivation and explicit frame maps;
there is no silent approximation in this stage.

## Verification

Parser tests distinguish immediate and deferred definitions, inheritance
copies, nested untranslated commands, include state and cycles, occurrence
order, invalid syntax, and unknown or unresolved field values. Constructor
and emitter tests use nonzero fields and load the emitted Julia in a fresh
module. The supplied ESR sequence is the first complete-file acceptance
case; the HSR scenario exercises the multi-file construction and skipped
matching blocks. The independent PTC harness owns tracking, survey and Twiss
comparisons, reproducible random configurations, tolerances and receipts.

Alternatives rejected: requiring MAD-X/cpymad at import time; evaluating MAD-X
as Julia; treating every unrecognized statement as ignorable; executing
matching during translation; and generating only TOML.
