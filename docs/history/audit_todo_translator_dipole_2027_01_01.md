# MAD-X bends at the former dipole mismatch limit

**60.4 closed on 2027-01-01.** Octopus preserves a nonzero MAD-X
`k0` in the translated bend's `b0`. The old rounding classifier
could report `UNMEASURED` for the resulting kick. Commit
`f431b288` retired that classifier. The current reader judged
both sides, including exact equality, in all 48 synthetic cases.
This change adds a regression and reproducible measurements.
No physics formula, runtime, declaration or tolerance changed.

## Scope and traceability

This was a targeted check of combined-function bends, from source
through the compiled kick to the rounding decision. Octopus separates
the lattice specification from the tracking map. The translator chooses
the drift-kick model, which moves the specified field to the kick.
A check of the compiled map's `b0` alone would see zero throughout.

| Question | Coordinator inspection and execution |
|---|---|
| Which field does the source specify? | [Field conventions](../theory/madx_field_conventions.md) lines 57–68 and [multipole normalization](../theory/lattice_hamiltonian_and_conventions.md) lines 145–168. Checked `src/lattice/madx_translate.jl:196–214,288–298,337–389,787–842` and the public translation and rounding sections of [the API](../public_api.md). |
| What does tracking use? | Checked `src/elements/lattice_magnets.jl:1792–1800,3384–3422,3501–3515`. The probes read the line entry, the compiled order, step count, drift-kick route, curvature and both coefficients. |
| Where did the cutoff apply? | [Original review](designs_at_compile_2026_12_10_evidence/review/R2_leads.md) lines 707–723 and [step 9d](designs_at_compile_2026_12_10.md) section 2.5. Replayed the last classifier at `283465aa`, `src/elements/lattice_magnets.jl:2690,2823–2860,2926–2964` and `src/track/Track.jl:1087–1113`. |
| What does the reader do now? | [Simplification](../design/rounding_simplification.md) section 4.3, [rounding policy](../design/rounding_policy.md) and `test/suite/core.jl:1194–1225`. Traced `src/elements/lattice_magnets.jl:2620–2710,2853–2905`, `src/contracts/Contracts.jl:2675–2686` and `src/contracts/rounding_reader.jl:103–169,505–823,1477–1484`. Executed the reader and its verdict. |
| What would the suite catch? | Inspected the conversion helpers, chord and live field tests in `test/suite/madx_translator.jl:4–16,274–301,404–479` and the portable reference checks in `test/suite/madx_ptc.jl:1–68`. Added the live field regression at line 548. |

[U7](audit_todo_translator_dipole_2027_01_01_unit_reports/U7_report.md)
read the source converter and checked sector and rectangular bends.
[U8](audit_todo_translator_dipole_2027_01_01_unit_reports/U8_report.md)
read the magnet guards and exercised the reader with native bends.
Both worked in clean isolated clones at `8b3e54fa`, one CPU thread
each. Their recorded intervals overlap by 102 seconds. I repeated
their probes on four threads and checked the translator-to-reader
path separately. The table describes targeted reads, with the
line-by-line regions in the unit reports.

## A decision that changed with the reader

The translated curvature is `h = angle/L` for arc length `L`.
For a nonzero field the design plus the residual is
`h + (k0 - h) = k0`. Omission and exact zero select `h`.
With no extra integrated dipole, the model transfers the field
once, leaving the map's `b0 = 0` and `kn = (k0, k1)`.
The translation is Float64. For the Float32 run the source values
are exactly representable in Float32 and the spec goes through
the suite's precision conversion.

The [input generator](todo_translator_dipole_2027_01_01_evidence/cases.jl)
uses `L = 0.5` m, `h = ±125/1024` m⁻¹, `angle = h L` rad,
`k1 = 0.25` m⁻², four steps and orders 2 and 4. The two boundaries
are `h ± 1/8192` m⁻¹ because `(1/8192)/(125/1024) = 1/1000`.
Step one representable field inward and outward in each precision.
An independent cross product compares `1000 abs(k0 - h)` with
`abs(h)` in widened arithmetic. Source, stored and compiled fields
must agree exactly. The tables give the actual fields as round-trip
Float64 decimals. Step −1 is inward, 0 is equality and +1 is outward.

The [historical replay](todo_translator_dipole_2027_01_01_evidence/legacy.jl)
isolates admission with an identical pair of 400-particle beams at
the classifier's own seed and three turns. It checks the other guards
separately. The gradient is nonzero, there is no extra kick content,
the design survives, and design departure, design term, focusing and
angle stay strictly below 0.4, 0.25, 1 and 1 respectively. The paired
beam supplies a zero gap solely to ask whether the classifier would
judge it. The [results](todo_translator_dipole_2027_01_01_evidence/legacy.tsv)
give the relative mismatch after division in the magnet's precision.

| Precision | Inward | Equal | Outward | Measured and judged |
|---|---|---|---|---|
| Float64 | 0.0009999999999998864 | 0.001 | 0.0010000000000001136 | 16 of 24 |
| Float32 | 0.0009999389294534922 | 0.0010000000474974513 | 0.0010000610491260886 | 8 of 24 |

The old reader compared against the Float64 literal `0.001`.
Both outward neighbours gave `measured=false` and `NOT JUDGED`.
Equality did too in Float32. This corrects the assumption that an
inclusive comparison alone would admit equality in both precisions.

U8-1 is confirmed as a stale ledger premise. The example at
`src/contracts/rounding_reader.jl:1482–1483` kept its historical
name after the range rule disappeared. The suite explicitly
prevents reintroducing the retired machinery. The live check asks
which comparisons ran.

## Live measurements

The [live probe](todo_translator_dipole_2027_01_01_evidence/live.jl)
ran on acnlinj4, Julia 1.12.4, four threads, CUDA.jl 6.3.1,
NVIDIA RTX 4500 Ada Generation, Philox seed 123456789, 400 particles
per bend. Every case retained all 400 particles on turns 1, 2
and 3, verified the 256-bit reference, had no special declaration
or declared member and returned no skipped or unjudged comparison.
The [48 rows](todo_translator_dipole_2027_01_01_evidence/live.tsv)
cover 864 coordinate and turn pairs. Maxima are in ulps of the
reader's element-boundary scale.

| Precision | CPU vs reference | CUDA vs reference | CPU vs CUDA |
|---|---|---|---|
| Float64 | 17.951023072307326 | 15.408890790070034 | 15 |
| Float32 | 16.246527233001107 | 18.35765435147397 | 17 |

The reader requires bitwise CPU repeats and checks coordinates
left untouched by the reference. With one spec over one to three
turns the generic reference limit is `64 max(envX, 1)` and the
backend limit is `32 max(envT, 1)`. The maxima fit even at unit
envelope. This measures the specified instances. It establishes
neither a new tolerance nor a claim about every mismatched magnet.

## Neighbour audit and controls

* The [U7 probe](todo_translator_dipole_2027_01_01_evidence/spec.jl)
  varied both signs on SBEND and RBEND. The latter's curvature
  used an independent chord calculation. My rerun matched U7's
  four sets of stored values, including the zero and omitted
  fallbacks. Geometry allowed two local Float64 spacings, the
  field had to match exactly.
* U8's native order-4 cases at three steps and both precisions
  verified all eight adjacent-field reads on CPU. In my replay the
  upper equality control with 32 steps in Float64 and 20 in Float32
  triggered the separate many-step declaration. The reference
  distances there were 46.54896026596553 and 83.84871205207234.
  On both sides of the upper edge, adding `2^-36` to the first
  particle's horizontal momentum on a synthetic second arm failed
  both comparisons at 1.07e9 ulps. Unchanged copies passed.
  These injected results use no GPU. The separate table above
  comes from the actual device.

## Reproduction

Use Julia 1.12.4 with the repository dependencies. Start in the
project root. The archived classifier runs in a separate Julia
process from the current reader. Use a scratch directory, an idle
GPU for the live run, and a private first depot. The recorded
TSVs are inputs to the one-thread transfer check.

```bash
set -eu -o pipefail
e=docs/history/todo_translator_dipole_2027_01_01_evidence
work=$(mktemp -d)
export JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:"
mkdir "$work/old"
git archive 283465aa17992e7e2a5bc13eaf3ac36bc701ff2f src ext Project.toml Manifest.toml |
    tar -x -C "$work/old"
CUDA_VISIBLE_DEVICES="" julia --startup-file=no --threads=4 --project="$work/old" "$e/legacy.jl" > "$work/legacy.tsv"
diff "$e/legacy.tsv" "$work/legacy.tsv"
julia --startup-file=no --threads=4 --project=. "$e/live.jl" > "$work/live.tsv"
julia --startup-file=no --threads=4 --project=. "$e/spec.jl"
CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl"
```

The live script checks the reader's own verdict for each new
measurement. Last-bit distances may depend on the host and device.
The [transfer check](todo_translator_dipole_2027_01_01_evidence/verify.jl)
recompiles all 48 bends and reads the current declarations. It
checks each archived decision against independently widened
arithmetic and the corresponding live row against the recorded
coverage and unit-envelope bounds. It performs no device run.

## What the checks reject

The extracted regression passed through the ordinary importer.
A process-local replacement of `_madx_zero_default` forced every
field to the fallback. All twelve nonzero settings failed at both
the stored field and compiled kick, 24 failed assertions out of
80, zero errors. For example the stored value was −0.1220703125
instead of −0.12219238281250001. The zero controls still passed.
The extractor could not import ForwardDiff or MPICH_jll, neither
needed by this block. Two earlier setups gave no evidence.
A scratch project lacked the suite folder. Supplying it exposed
a second mistake. Multiplying a staged knob by zero consulted the
registry before installation. The final injection returns the
already supplied fallback without constructing a knob expression.

```bash
printf '%s\n' '@eval Octopus _madx_zero_default(value, fallback) = fallback' > "$work/inject.jl"
CUDA_VISIBLE_DEVICES="" OCTOPUS_EXTRACT_PRELUDE="$work/inject.jl" \
    julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl \
    "MAD-X source: combined-function bends retain dipole errors around one per mille"
```

In a scratch copy of the evidence directory, changing both
booleans in the first Float64 equality row of `legacy.tsv` to
`false` made `verify.jl` exit 1 at its row comparison. The original
exited 0 with `60.4 verified` on stdout, empty stderr.

## Portable inputs

The two stored PTC tables contain 32 portable order-4 cases and
four portable order-2 cases, all at eight steps. Each source
has only `b:sbend,l=1,angle=.2;` for a bend and none specifies
`k0`. This explains why they cannot test the mismatch. This
inventory covers the portable sources only.

```bash
python3 -B - <<'PY'
from pathlib import Path
from collections import Counter
import tomllib
for path in sorted(Path("validation/reference").glob("madx_translation_ptc*.toml")):
    cases = [c for c in tomllib.loads(path.read_text())["cases"] if c["kind"] == "portable"]
    print(path.name, Counter((c["recorded_configuration"]["method"], c["recorded_configuration"]["nst"]) for c in cases))
    print(Counter(line for c in cases for line in c["source"].splitlines() if "bend" in line.lower()))
    print(sum("k0" in c["source"].lower() for c in cases))
PY
```

## Targeted checks and limits

The [check excerpts](todo_translator_dipole_2027_01_01_evidence/checks.txt)
record both failed controls and the targeted full-lane package run.
All 57 selected units ran once, with no skips. Layout passed 8/8,
accounting 22/22, core 431, geometry 46, expressions 59, translator
338 including the new 80, reference 81 and PTC 161. The core
checked the registry snapshot, index, removed rounding names and
closure captures. Its warnings concern the diffusion-only identity
and a deliberate BPM observer schema replacement and restoration.

The portable source and emitted Julia comparisons passed all 36
cases under the existing tolerances in
`validation/madx_translation_ptc.jl:26–42,352–397`.
Both orders reported degraded optics on `portable_000`. The log
includes a fixed-point residual warning of 9.834893815751616e−8
against 1.4210854715202004e−14. The injected sextupole, crab sign
and RF errors each failed the active second case as required.
The controls did not require external MAD-X.

```bash
files=$(git ls-files 'test/suite/madx_*.jl' | sed -e 's,.*/,,' -e 's/\.jl$//' | paste -sd,)
JULIA_PKG_OFFLINE=true julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only="*only(ARGS),"parallel=6"], julia_args=["--threads=4"])' "$files"
python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage Records.test_routes Records.test_evidence_and_legacy
```

All three workflow checks passed after staging the archive. Comparing
the ledger with the base through `routes.ledger(..., named=True)`
found one removal and 55 unchanged rows. The previous three
transfer checks passed on entry. The complete batch requires
all four checks again at transfer.

The excerpts list the 24 files omitted by `only=`. The full gate
with CUDA active remains due on the exact delivery tree. This
round did not run the full rounding files, a separate backend
contract sweep, MPI, examples, performance benchmarks, new external
PTC tracking or private lattices. No performance change is claimed.
The two earlier Gaussian timing flags remain as documented in the
[CUDA precision review](audit_todo_cuda_precision_preflight_2027_01_01.md).

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Translator dipole mismatch | Closed | Exercise synthetic k0 values around 0.1% off angle/L. Verify b0 = k0 and the UNMEASURED boundary missing from the current lattices. | [60.4](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L60) [record](designs_at_compile_2026_12_10.md) |
