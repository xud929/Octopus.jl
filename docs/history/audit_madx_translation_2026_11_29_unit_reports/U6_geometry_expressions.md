# U6 — Live geometry and scalar-language integration

Frozen unit report, 2026-11-29. Owner and reviewer: `/root`.
This is a targeted neighbour audit of the integration changes. The parent
campaign report and its gate receipt own final-tree acceptance.

## Scope and evidence

The applicable routes are public APIs/documentation, scientific validation,
and the post-campaign neighbour audit. The complete audit protocol and
experiences record were read before edits. This unit inspected the changed
floor-plan readers and their girder walk, Lattice/Machine forwarding, the
closed knob operator/derivative/Symbolics paths, MAD-X expression parsing and
evaluation, and their test and include-list seams. It did not audit the
entire knob system, optics solver or tracking engine.

Design decisions are in
[`madx_translation_campaign.md`](../../design/madx_translation_campaign.md)
and [`madx_expression_semantics.md`](../../design/madx_expression_semantics.md).
The parent evidence directory archives the named scratch receipts below;
its manifest maps each original path to a SHA-256 and committed copy.

## Confirmed findings and corrections

| Finding | Change and consumer | Discriminating evidence |
|---|---|---|
| An RBEND chord-to-arc expression is singular if written as a bare angle divided by a sine. Freezing the angle loses its native knob relationship. The closed knob grammar lacked the stable primitive. | `Knobs.jl:92` admits pure unary normalized `sinc` and `cosc`; `symbolic.jl:284` differentiates sinc with cosc. The converter uses `chord / sinc(angle/(2pi))`. | `/tmp/octopus-madx-geometry-red-20261129.log` rejects the new expression before the whitelist change. The green test covers exact zero, 1e-12 and both finite polarities, length retuning and independent derivatives. |
| Survey converted live curvature, patch and roll parameters directly to Float64 without resolving their knob expressions. The girder-frame sibling had the same issue. | `_floor_param` at `floor_plan.jl:46` resolves the merged parameter before the existing Float64 conversion; patch, curvature and both roll walks consume it. | `/tmp/octopus-madx-geometry-red-neighbours-20261129.log` fails the live survey; the final 31-assertion geometry test compares native numeric frames and girder design frames. |
| Generic survey treated a Lattice/Machine record as a leaf and returned an empty table. | `Lattice.jl:781` forwards its line; `Machine.jl:258` uses the existing one-lattice selector. | `/tmp/octopus-madx-lattice-survey-red-20261129.log` records the empty result. The same geometry test requires three frames, equality with the line, and an ambiguity error for two lattices. |
| Symbolics tracing expands Base.sinc into sinpi(x)/(pi*x), breaking the closed expression round trip and its removable zero limit. | `symbolic.jl:363` preserves sinc/cosc as named symbolic terms through the existing adapter. | `/tmp/octopus-madx-symbolic-probe.log` is the failing control; `...-green.log` records both terms and `MADX_SINC_SYMBOLIC_PASS`. The committed optional-extension test has 15 assertions at zero, a tiny angle and both signs. |
| Source powers were parsed with Julia's right association, DEGRAD/RADDEG were reversed, and unrecognized source constants could become implicit zero. Julia-only function spellings were accepted. | `madx_parser.jl:160`, `:233`, `:305` use the bounded source function inventory, left-associated powers and versioned source constants. Native conversion preserves the parsed tree. | `/tmp/octopus-madx-expressions-red-20261129.log` records 8 passes and 23 failures before the correction. The final independent oracle/consumer tests pass 49 + 9 assertions. |

The scalar oracle derives constant/function names from the official MAD-X
source and obtains their values from the engine, independently of Julia's
converter. Its release source and file hashes are committed in
`validation/reference/madx_expression_5.09.03.toml`; regeneration is
`validation/generate_madx_expression_reference.py`. Tests compare every
constant and each accepted unary function at 0.3, explicit power witnesses,
and invalid function/syntax forms. The pinned 5.09.03 engine itself reports
the scalar VERSION as 50902; the measured value is retained.

The native-field consumer test exercises a bend angle, quadrupole field,
drift length and live sextupole power. Its emitted Julia machine has the
same structure, evaluates the sextupole coefficient as 64, and changes it
to 729 after retuning the source-valued knob from 2 to 3. This checks the
source-to-native-to-emitted boundary, including parentheses.

## Neighbour verification and tolerances

The unchanged numeric survey property was rerun across all nine existing
MAD-X 5.03.06 reference lines. `MADXSurveyConsistencyContract` passed with
worst deviation 7.105427357601002e-15. The 55 serialized numeric floor
frames before and after the geometry change are byte-identical, SHA-256
`63083c9aafaf156b2543b18f5bab64f6f9730bc169792c3785f6eef575f2a114`.
The retained driver is `/tmp/octopus-madx-geometry-fingerprint.jl`, with
`...-baseline.tsv` and `...-after.tsv`. Historical reference files were not
modified to accommodate current PTC's separate coordinate convention.

The live arc derivative uses atol 2e-16 and rtol 2e-13 against the analytic
chord/arc expression, using its independently derived linear coefficient
near zero to avoid cancellation in that comparison. Symbolics arc values
use rtol `3eps()`. Scalar source-oracle comparisons use rtol `4eps()` and
zero absolute tolerance. Numeric frame and structure controls use exact
equality where stated by their tests. No existing tolerance was widened.

Root also ran `validation/tracking_backend_consistency.jl` with four Julia
threads, 2,000 particles, two turns, CUDA required, on the host RTX 4500 Ada.
All 39 CPU/CPU and CPU/GPU runtime instances were within their declared
classes. The new mild finite-element witnesses measured maxima of 3/64
ulp for the corrector, 3/64 for RF and 2/128 for crab. The raw receipt is
`/tmp/octopus-madx-backend-gpu-20261129.log`. This measures those kernels;
it is not a full-machine CUDA performance or physics validation claim.

## Corrections to this unit's instruments and leads

The initial emitted-power consumer assertion called `resolve_knobs` on a
LineEntry and compared its still-symbolic merged field with a number. The
machine structure comparison already passed. The corrected assertion reads
the field with `knob_value`; the final receipt is
`/tmp/octopus-madx-expressions-green-final2-20261129.log`. The intermediate
two failures are retained, not represented as a product regression.

A source review independently confirmed that whole-frame
`result.physical.tunes` is empty when a complete periodic normal-mode frame
does not exist; it is not the inventory of surviving stable clusters.
Root reproduced both supplied hyperbolic HSR matrices through public
`analyze`, independently of the translator, in
`/tmp/octopus-madx-hyperbolic-classifier-root-20261129.log`. HSR09 has one
definite conjugate cluster and two unstable real clusters; HSR10 has no
definite cluster and four unstable real clusters. Both expose empty
whole-frame tunes. The validation owner corrected that instrument rather
than changing the analysis runtime or loosening a numeric tolerance.

The first CUDA visibility probe ran in a sandbox that hides NVIDIA device
nodes. Approved host execution exposed the RTX 4500 Ada and passed the
active backend checks above. The sandbox result did not establish that the
host lacked a GPU.

## Limits and verification authority

Survey remains Float64 geometry, as before; this work does not implement
automatic differentiation of survey. The first derivative of normalized
sinc is supported; differentiating cosc again raises an explicit unsupported
rule error. The MAD-X scalar language remains deliberately bounded.

The unit's probes used Julia 1.12.4, four threads and
`--compiled-modules=existing` while other authorized agents worked. These
are targeted checks, not a repository gate. The parent report owns the
metadata/configuration contract runs, generated registry, complete suite,
all skipped checks and final completion decision. Full-machine CUDA
execution and unbounded random configurations were not verified here.
