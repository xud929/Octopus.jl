# U4 — MAD-X translation integration audit

Frozen unit report, 2026-11-29. Auditor: `/root/integration_audit`.
This is a bounded unit of the MAD-X translation campaign, not a full
repository audit or a final-tree gate receipt. The root report owns the
campaign verdict, final gate, active CUDA coverage and runtime scalability.

## Executive summary

The review found incorrect BEAM state, three frozen live relationships,
unsupported thin-multipole dipole semantics, and two validation blind spots.
The corresponding source changes or explicit refusals are present. U4
implemented the BEAM correction; the parser and validation owners made the
other changes. A targeted four-thread process passed 55 BEAM assertions and
five instrument controls, and independently rechecked the live-gap,
frequency, fringe and multipole refusals. The final additional comparator
controls and full acceptance run remain the validation owner's and root's
execution responsibility.

No tolerance was loosened by this unit. No ElementSpec, tracking kernel or
public option was added by this unit. No commit, push, GPU job, full suite,
precompile or performance benchmark was run by this unit.

## Scope, provenance and coverage ledger

The scope was declared in
[`madx_translation_review.md`](../../design/madx_translation_review.md).
The later, explicitly delegated BEAM fix is specified in
[`madx_reference_translation.md`](../../design/madx_reference_translation.md).
U4 read the root AGENTS instructions, the complete comprehensive-audit
protocol and experiences record, campaign and translator/validation design
notes, and the applicable development and documentation guides.

| Region | Depth and provenance |
|---|---|
| `src/lattice/madx_parser.jl` | Direct line-by-line review of lexer, arithmetic AST, source evaluation, immediate/deferred bindings, includes, skipped computations and statements; changed scalar parser/constants re-read after the root's correction. |
| `src/lattice/madx_translate.jl` | Direct line-by-line review; changed conversion, sentinel, sequence, output-protection and emission functions re-read. U4 owns only the BEAM helper/reference changes and parser BEAM call. |
| `validation/madx_translation_reference.py` | Direct line-by-line review of source preparation, independent MAD-X execution, points, endpoint witnesses, optics and artifact construction. No Python generator edit by U4. |
| `validation/madx_translation_ptc.jl` | Direct line-by-line review, then targeted re-read of final survey buckets, private-knob cleanup, hidden inputs and explicit emitted survey/optics calls. |
| `src/elements/floor_plan.jl` | Direct review of all survey and girder traversal/step code, merged knob resolution and numeric conversions. |
| `src/lattice/Lattice.jl`, `src/lattice/Machine.jl` | Targeted direct review of ReferenceParticle formulas and new survey forwarding. |
| `src/knobs/Knobs.jl`, `src/knobs/symbolic.jl`, `ext/OctopusSymbolicsExt.jl` | Targeted direct review of operator whitelist, differentiation, same-precedence printing, Symbolics activation and opaque sinc/cosc terms. Not a whole knob-system audit. |
| `test/suite/madx_translator.jl`, `madx_geometry.jl`, `madx_reference.jl`, `madx_ptc.jl`, `madx_expressions.jl` | Direct source review of the relevant tests. Only the BEAM file and scratch controls listed below were executed by U4; other owners/root own their execution receipts. |
| Suite and metadata integration | Targeted direct review of `test/suite/common.jl`, translator metadata/effectiveness helpers, the contract call site, docs index and API declarations. No structural-core or effectiveness-contract execution by U4. |
| MAD-X 5.09.03 | Direct targeted inspection of `src/mad_dict.c`, `mad_beam.c`, `mad_seq.c`, `survey.f90` and `madx_ptc_module.f90` in the campaign source checkout; independent cpymad probes below. |

The local engine was cpymad 1.18.1, MAD-X 5.09.03. The loaded
`cpymad/libmadx.cpython-311-x86_64-linux-gnu.so` SHA-256 was
`149c7c1ab8c364f400a8efdf37e447b217a9ea5f318f9f4543776f45d5c1eb55`.
Julia receipts identify Julia 1.12.4. All U4 Julia package probes used
`--startup-file=no --compiled-modules=existing --project=. --threads=4`.
This avoids writing package images while the other campaign jobs run; it
does not turn a targeted process into a suite gate.

## Findings and traceability

These were sent to the owning agents as leads. The table records the
observed mechanism and the implemented disposition; root integration and
final execution remain distinct from this unit's observations.

| ID | Confirmed mechanism and witness | Disposition and source seam |
|---|---|---|
| U4-1 | BEAM defaulted to a proton; bare `BEAM;` appeared absent. MAD-X defaults to positron, 1 GeV. Repeated commands retained stale ENERGY ahead of a later PC/GAMMA. Explicit known PARTICLE incorrectly allowed MASS/CHARGE overrides. Deferred beam expressions were read at final translation time. | U4 added immediate numeric beam normalization, MAD-X species and energy precedence, consistent derived attributes and diagnostics. `madx_parser.jl:479`; `madx_translate.jl:44`, `:140`; 55 regression assertions. |
| U4-2 | One global beam dictionary accepted sequence-qualified beams, merging a second sequence's reference into the selected first sequence. MAD-X independently retained A = electron/2 GeV and B = proton/3 GeV. | Sequence-qualified BEAM explicitly refused at `madx_translate.jl:49`; no reference guessed. Reverse BV, radiation and unsupported attributes are also explicit refusals. |
| U4-3 | An initially zero SEQUENCE gap was omitted even when its neighbouring length remained live. After a length retune 1 → .5, a marker at AT=1 moved to s=.5 and declared sequence length 2 became 1.5. | Live zero gaps are retained and an overlap guard rejects invalid retunes. `madx_translate.jl:207`, `:488`. Independent green witness retains marker s=1 and end s=2. |
| U4-4 | FREQ=0 selected HARMON once and discarded a live FREQ dependency. Retuning FREQ 0 → 123 left 495222236.8691763 Hz instead of 123000000 Hz on the pre-fix default reference. | Live zero-sentinel selection at `madx_translate.jl:195`; green witness reads 123000000 Hz. |
| U4-5 | FINTX<0 fallback to FINT and FINTX=0 exit-fringe suppression were fixed at import. Retuning -1 → .2 retained .5. | Live negative/zero sentinel conversion at `madx_translate.jl:200` and the magnetic conversion branch; green witness reads .2. Owner's regression additionally checks runtime kill flags and invalid overlapping geometry. |
| U4-6 | Native thin multipole field kicks do not represent PTC dipole/reference semantics. For MULTIPOLE KNL={.01}, MAD-X survey bends by -.01 while a zero particle stays at zero PTC coordinates. KSL={.01} also leaves the zero PTC particle unchanged; the native field kick would change py. | Nonzero or live first coefficients in either KNL or KSL explicitly refused in `madx_translate.jl:374`. Literal zero first coefficients and higher multipoles remain supported. Refusals independently executed by U4. |
| U4-7 | Survey filtering by normalized `drift_N` name could discard a legitimate explicit drift_1 and its nonfinite row. Replacing that with translator-derived names alone could still hide a completely dropped source element. | Final comparator buckets all independent oracle explicit rows; only raw `drift_N:0` generated drifts and endpoints are excluded before normalization. It checks all oracle geometry for finiteness and detects missing source buckets. `madx_translation_ptc.jl:46`, `:106`. Final strengthened source and six committed regression assertions reviewed; execution is owed by owner/root. |
| U4-8 | A fresh Julia module shares Octopus's global knob registry. An emitted script with all required `@knob` declarations removed still loaded while source translation's knobs existed. | Comparator now removes private source knobs and hides copied MAD-X inputs before loading emitted Julia, then cleans up in `finally`. `madx_translation_ptc.jl:299`. U4's negative control proved the defective script succeeds with shared state and fails after removal. |
| U4-9 | Earlier comparator coverage ran source survey/optics and emitted tracking; those receipts did not establish emitted survey/Twiss execution. | Final comparator explicitly runs emitted survey and Taylor/Twiss comparisons with separate metric labels and reports source independence. `madx_translation_ptc.jl:299`. Final full execution belongs to owner/root. |

The BEAM energy priority is within each command:
ENERGY > PC > GAMMA > BETA > BRHO. A later command can replace the chosen
spelling. Thus a full exported ESR BEAM containing consistent redundant
energy fields remains supported. Nonreference ensemble settings are
reported together; deferred BEAM values get an informational snapshot
diagnostic matching MAD-X execution. Frozen `beam->...` relationships are
also reported. Known species mass/charge precedence and ignored lower
priority values are visible rather than silently discarded.

## Independent oracle witnesses

The following cpymad pattern reproduces the BEAM observations without the
Julia parser or converter:

```python
from cpymad.madx import Madx
for source in (
    "beam;",
    "beam,energy=3; beam,pc=2;",
    "beam,energy=3; beam,gamma=4;",
    "beam,particle=proton,mass=2,charge=2,pc=3;",
    "beam,mass=2,charge=-2,brho=10;",
    "energy_value=3; beam,particle=electron,energy:=energy_value; energy_value=4;",
):
    m = Madx(stdout=False)
    assert m.input(source)
    b = dict(m.beam)
    print(source, {k: b[k] for k in ("particle", "mass", "charge", "energy", "pc", "brho")})
    m.quit()
```

Recorded values include:

| Source | Recorded MAD-X result |
|---|---|
| `BEAM;` | positron, mass .00051099895 GeV, charge +1, E=1 GeV |
| ENERGY=3 followed by PC=2 | PC=2 GeV, E=2.0000000652799805 GeV |
| ENERGY=3 followed by GAMMA=4 | E=.0020439958 GeV |
| known proton with MASS=2, CHARGE=2 | proton mass .93827208816 GeV, charge +1 |
| MASS=2, CHARGE=-2, BRHO=10 | PC=5.995849160000001 GeV, positive rigidity 10 T m |
| deferred `energy_value` witness | E remains 3 GeV after energy_value becomes 4 |

For associated beams, define `a:line=(d)` and `b:line=(d)`, issue
`beam,particle=electron,energy=2,sequence=a;` and
`beam,particle=proton,energy=3,sequence=b;`, then USE each separately.
Actual A and B keep their distinct references. This stage rejects that
unsupported association rather than merging them.

The dipole multipole witness was:

```madx
beam,particle=proton,energy=3;
m:multipole,knl={.01}; d:drift,l=1;
r:line=(m,d); use,sequence=r; survey;
ptc_create_universe;
ptc_create_layout,model=1,method=2,nst=2,exact=true,time=false;
ptc_start,x=0,px=0,y=0,py=0,t=0,pt=0;
ptc_track,icase=6,closed_orbit=false,element_by_element=false,
          dump=true,onetable=true,turns=1,file="multipole_witness";
ptc_track_end;
```

At the drift exit MAD-X survey gives x=-.009999833334166664 m,
z=.9999500004166653 m and theta=-.01 rad. PTC's zero particle stays at
x=px=0, s=1. Replacing KNL by KSL={.01} gives a straight survey and still
zero py. The native straight ThinMultipole field map would instead kick
px=-.01 or py=.01. This confirms the staged refusal is necessary.

For survey-row provenance, an independent source with explicit `drift_1`
and sequence gaps produced
`r$start:1, drift_0:0, q:1, drift_1:0, drift_1:1, drift_2:0, r$end:1`.
MAD-X `mad_seq.c:1673` generates drift names, and `:1727` constructs them
with `new_elem_node(drift,0)`; source occurrences start at one. Filtering
must precede suffix removal. An inventory read of the stored artifact
found the following independent row counts:

| Geometry base | Total rows | Generated drifts | Endpoints | Explicit occurrences |
|---|---:|---:|---:|---:|
| portable_000 | 16 | 0 | 2 | 14 |
| esr_000 | 5408 | 1799 | 2 | 3607 |
| hsr_00 | 4707 | 0 | 2 | 4705 |
| hsr_08 | 4471 | 0 | 2 | 4469 |

This was an artifact inventory, not execution of those full lattice
comparisons by U4. The artifact contained 32 portable, eight ESR and eleven
HSR cases, each with 15 initial points; geometry reuse was explicit through
`survey_case`. An available initial-value Twiss transport is not evidence
of an available periodic solution.

## Checked-sound regions

Direct source review found no further confirmed defect in these inspected
paths:

- Source is tokenized into a closed AST and never evaluated as Julia.
  MATCH and macro bodies are skipped as complete structures; known analysis
  commands are diagnosed at `madx_parser.jl:417`, `:447`, `:460`.
  Missing outputs of skipped computations cannot acquire ordinary implicit
  zero semantics; supplied pre-match values remain available.
- Inheritance copies the current element definition. MAD-X independently
  confirmed that a child inherited L=1, K1=3 even after its parent changed
  to L=2, K1=8.
- Accepted field attributes are checked against one family table and reach
  explicit conversion branches. Unknown fields/commands refuse. The audit
  did not exhaust every numerical combination of those attributes.
- `_madx_install_knobs!` at `madx_translate.jl:578` validates collisions
  under the registry lock before installing, rejects changed existing
  definitions and rolls back only newly installed paths. Emission uses
  native constructors and printed knob expressions, not input parsing.
- Output protection uses `samefile` at `madx_translate.jl:703`; U4's private
  hardlink witness was refused without clobbering its source.
- `_floor_param`, `_floor_step` and `_floor_arc_step` resolve merged geometry
  knobs; subline/placement rolls and girder frames share the same walk.
  Lattice survey forwards to its line and one-lattice Machine forwarding
  rejects ambiguous multiple lattices.
- Normalized sinc/cosc have bounded arities and the first derivative rule;
  Symbolics keeps opaque named terms to preserve the removable zero limit.
  This unit inspected that bridge; root owns its numerical execution.
  The existing knob printer parenthesizes equal-precedence children, so a
  left-associated MAD-X power remains grouped in emitted Julia.
- Translator option effectiveness checks use different default/override
  values and inspect compiled consumers, emitted bytes, selected length
  and namespace isolation; the probe set is derived against schema keys.
  U4 inspected these checks but did not execute the whole contract.

## Formula verification

Independently checked at the integration boundary:

- For positive chord c and bend angle a, arc length is
  `c / sinc(a/(2pi))`. Its derivative is
  `c*(sin(a/2)-(a/2)*cos(a/2))/(2sin(a/2)^2)` and its small-angle limit is
  `c*a/12`; the zero-angle length is c. This agrees with the geometry tests
  and the normalized sinc/cosc chain rule.
- `E0=sqrt((p0c)^2+(mc2)^2)` and `BRHO=p0c/(CLIGHT*abs(charge))` explain
  the source/native unit conversions and positive rigidity for negative
  charge. Native negative-charge rigidity was explicitly read as
  +10.00692285594456 T m at p0c=3 GeV.
- FREQ MHz → Hz multiplies by 1e6. The live sentinel must select HARMON
  only when resolved FREQ is exactly zero; a negative FINTX selects FINT,
  while zero FINTX separately kills the exit fringe.

This unit did not independently derive the new finite-element Hamiltonians,
all coupled Twiss conversion formulas or CUDA numerics. Their theory and
execution reports belong to the physics/validation units and root.

## Tests and validation receipts

The persistent BEAM regression command is:

```bash
julia --startup-file=no --compiled-modules=existing --project=. --threads=4 \
  -e 'using Test, Octopus; include("test/suite/madx_reference.jl")'
```

Executed scratch receipt paths, to be copied by the root into the campaign
bundle, are recorded here so no scratch-only claim is necessary:

| Receipt | Actual execution/result |
|---|---|
| `/tmp/octopus-madx-U4-beam-red.log` | Original source: bare BEAM failed as absent; zero passes, one error, before the fix. |
| `/tmp/octopus-madx-U4-beam-red2.log` | Scratch replay of the old merge/reference function bodies, not a whole-tree checkout: three passes, six failures, three errors. Includes observed `4e9 == 3e9` snapshot failure, wrong known-species overrides and missing BEAM support. |
| `/tmp/octopus-madx-U4-probes2.log` | Pre-fix live witnesses: marker moved to .5/end to 1.5; FREQ remained 495222236.8691763 Hz; FINTX remained .5. |
| `/tmp/octopus-madx-U4-beam-green2.log` | Intermediate BEAM suite: 14+14+13=41 assertions passed; negative-charge BRHO positive. Later cases were added, so this is not the final 55-assertion receipt. |
| `/tmp/octopus-madx-U4-final-probes.log` | Final BEAM suite 14+26+15=55 passed; explicit-name/nonfinite controls 3 passed; generated-knob isolation controls 2 passed. Total 60 assertions. Live marker/end remained 1/2, FREQ resolved 123e6, FINTX resolved .2; hardlink refused; nonzero KNL/KSL and live zero KNL first coefficients refused. End marker `U4_FINAL_PROBES_DONE`. |

The final scratch driver was
`/tmp/octopus-madx-U4-final-probes.jl`, executed with the same Julia flags.
Its five instrument assertions checked a real `drift_1`, a nonfinite row,
and removal of generated knob declarations with and without shared state.
The later independent dropped-element/raw-occurrence controls and explicit
emitted optics calls were source-reviewed after their addition; U4 did not
rerun the final full comparator. Their committed regressions are in
`test/suite/madx_ptc.jl:57` and `:72`.

No suite lane ran in this unit. No structural core, full option contract,
full 51-case acceptance, final gate, CUDA job, backend consistency script,
thread-count invariance study or benchmark was run by this unit. Parent
messages about those jobs are not counted as U4 execution.

## Corrections to this audit's analysis

1. An initial source read suggested same-plane HKICKER.HKICK and
   VKICKER.VKICK aliases were inert because the final PTC consumer reads
   KICK. Actual execution overturned that inference: alias-only .01 gives
   the .01 kick; explicit KICK=.02 takes precedence, and explicit KICK=0
   takes precedence as zero. The existing presence-based conversion is
   correct. Orthogonal attributes absent from each family were separately
   restricted by the parser owner. No alias refusal was justified.
2. An exploratory BEAM snapshot used `e`, which is MAD-X's reserved Euler
   constant. The final independent witness uses `energy_value`; E=3 GeV is
   retained. Root separately corrected the scalar constants table.
3. A first green BEAM attempt tried to inspect unused variables after an
   immediate drift length had folded them away. This was a test-fixture
   mistake, not another translator defect. The fixture now consumes them
   through deferred L; the final 55 assertions pass.
4. The initial survey fix using only translator-derived name inventory
   was insufficient. Independent oracle buckets and raw occurrence suffixes
   are required; the final code contains both safeguards.

## Change log and remaining risks

U4 edited only its two design notes, the new BEAM regression file,
`_madx_update_beam!`/`_madx_reference` and adjacent BEAM tables, the parser's
BEAM call, and this new report. Other source changes were made by their
owners after receiving leads. Existing history was not edited.

The final-tree full gate, active CUDA and large-lattice public-workflow
runtime/scalability checks remain under root ownership. This unit's small
package-mode probes do not establish script-mode extension behavior, full
line compilation cost or performance on thousands of elements. The oracle
comparison's dynamic placement-by-placement map is not itself a scalability
measurement of every public lattice workflow.

Sequence-associated beams, radiation, reverse BV and nonzero/live dipole
integrals of thin MULTIPOLE are explicit unsupported domains. A finite
seeded corpus does not prove agreement for unbounded random configurations,
all fringe/geometry combinations or unavailable periodic optics. The root
report must retain those limits and distinguish periodic agreement from
initial-value transport, and must use the strengthened comparator's own
final execution receipts rather than inherit earlier, narrower passes.
