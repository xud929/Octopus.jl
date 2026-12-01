from pathlib import Path
import hashlib, tomllib, collections

root=Path('/cfs/ad/dxu/Library/Julia/Octopus')
def read(relative): return tomllib.loads((root/relative).read_text())
refpath='validation/reference/madx_translation_ptc_5.09.03.toml'
runpath='validation/reference/madx_translation_validation_20261129.toml'
methodpath='validation/reference/madx_translation_method2_validation_20261129.toml'
controlpath='validation/reference/madx_translation_controls_20261129.toml'
ref,run,method,controls=map(read,(refpath,runpath,methodpath,controlpath))
assert run['passed'] and len(run['cases'])==51
assert all(c['passed'] and c['emitted_source_independence'] for c in run['cases'])
assert method['passed'] and len(method['cases'])==4
assert run['reference_sha256']==hashlib.sha256((root/refpath).read_bytes()).hexdigest()
byid={c['id']:c for c in ref['cases']}
counts=collections.Counter(c['periodic']['status'] for c in run['cases'])
assert counts=={'passed':31,'degraded':17,'initial-value transport':1,'unstable periodic orbit':2}, counts
def fmt(x):return f'{x:.9g}'
def metric(case,name):
    return max(c['max_abs'] for c in case['checks'] if c['quantity']==name)
def metrics():
    names=[]
    for c in run['cases']:
        for q in c['checks']:
            if not q['quantity'].startswith('emitted Julia ') and q['quantity'] not in names:names.append(q['quantity'])
    rows=[]
    for name in names:
        rows.append(f"| {name} | {fmt(max(q['max_abs'] for c in run['cases'] for q in c['checks'] if q['quantity'] in (name,'emitted Julia '+name)))} |")
    return '\n'.join(rows)
def percase():
    rows=[]
    for c in run['cases']:
        kind=c['periodic']['status']
        if kind in ('passed','degraded'):kind='periodic / '+kind
        rows.append(f"| {c['id']} | {kind} | {c['survey_occurrences']} | {fmt(metric(c,'nonlinear source tracking'))} | {fmt(metric(c,'Taylor map at PTC expansion point'))} | {fmt(max(q['max_ratio'] for q in c['checks']))} |")
    return '\n'.join(rows)
def hashes():
    paths=[refpath,runpath,'validation/reference/madx_translation_ptc_method2_5.09.03.toml',methodpath,controlpath,'validation/reference/madx_translation_fd_resolution_20261129.toml']
    return '\n'.join(f"| `{p}` | `{hashlib.sha256((root/p).read_bytes()).hexdigest()}` |" for p in paths)
def defects():
    return '\n'.join(f"| {d['defect']} | {fmt(d['active_tracking_max_abs'])} | {fmt(d['active_tracking_max_ratio'])} | {d['zero_passed']} | {d['active_rejected']} |" for d in controls['defects'])

text=f'''# U3 — MAD-X PTC translation validation

Frozen unit report, 2026-11-29. Owner: `ptc_validation`.
This report records numerical acceptance of the stated external model.
The parent campaign owns the final four-thread repository gate, active CUDA
checks, public large-lattice execution checks, registry and ledger updates.

## Outcome

The final independent reference comparison executed all **51** configurations:
32 portable seeded cells, eight full ESR configurations and all eleven
valid supplied HSR drivers. Every source translation and independently
included emitted Julia lattice passed its numerical checks: **48 stable
periodic optics comparisons, one initial-value Twiss transport comparison,
and two correctly classified unstable periodic orbits**. This is not a
claim that the latter three have stable periodic Twiss functions.

Each side checked {sum(c['tracked_particles'] for c in run['cases'])}
six-dimensional one-turn endpoints and
{sum(c['survey_occurrences'] for c in run['cases'])} explicit survey
occurrences; source and emitted rows are both required and nonempty.
The largest componentwise acceptance ratio over the entire campaign was
{fmt(max(q['max_ratio'] for c in run['cases'] for q in c['checks']))}.
All accepted ratios are at most one. No numeric tolerance was widened.
The seed is `261129`; actual sampled values and consumed-source-field
readbacks are stored in the oracle artifact. The zero case plus 31 portable
random draws and the ESR baseline plus seven random configurations are
finite samples, not a proof over every possible field value.

## Reproduction and provenance

The optional external generator is
`validation/madx_translation_reference.py`. It uses CPyMAD 1.18.1,
MAD-X 5.09.03, Python 3.11.5 and NumPy 1.23.5. The loaded libmadx SHA256 is
`{ref['generator_versions']['libmadx_sha256']}`.
The pinned release source is
`{ref['source_commit']}`. Source hashes and original archive include
graphs are stored with the reference. The supplied HSR zip SHA256 is
`{ref['invalid_inputs'][0]['archive_sha256']}`.

Primary generation command:

```bash
/opt/anaconda3_2024_02/bin/python3 validation/madx_translation_reference.py \\
  --cases 32 --nst 8 --full-cases 8 \\
  --esr /cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq \\
  --hsr-zip /cfs/ad/dxu/Downloads/261129/EIC-HSR-main.zip \\
  --all-hsr --refine-hsr-orbits \\
  --source-root /tmp/octopus-madx-finite-length-20261129 \\
  --output {refpath}
```

The final standalone comparison used Julia 1.12.4, one Julia thread and
existing package images only; it did not run package precompilation or a
repository gate:

```bash
JULIA_PKG_PRECOMPILE_AUTO=0 julia --startup-file=no \\
  --compiled-modules=existing --project=. validation/madx_translation_ptc.jl \\
  kinds=portable,esr,hsr output={runpath}
```

The reference uses `MODEL=1`, `EXACT=true`, `TIME=false`, `TOTALPATH=0`,
`nocharge=true`, METHOD 4, NST 8. Radiation, stochastic effects and global
fringe fields are inactive. Actual method/NST, flags and effective charge
are stored per case. A separate four-case METHOD 2 / NST 8 reference pins
the translator's default order. The broad PTC aperture
`MAXAPER={{1,1,1,1,10,1}}` is labelled a request: CPyMAD exposes the command
schema default rather than a last-call array readback. Survival through the
HSR's 25 mrad frame rotation is its effectiveness witness.

Core translation and emitted Julia do not depend on MAD-X or Python.
The comparator uses the same native per-placement compiled maps, walked
dynamically to bound compiler work; public `Lattice` API scalability is a
separate parent-owned check.

## Coordinates and field conversion

`docs/theory/madx_field_conventions.md` derives these source boundaries:
current `PTC_TRACK.T` equals native `z`; `PT` equals `delta`. The old
5.03.06 sign convention remains unchanged in its historical fixtures.
The current proton/electron masses are 0.93827208816 and
0.00051099895 GeV. `nocharge=true` makes PTC's effective normalized-field
charge +1 even when the requested beam charge is negative.

MAD-X initializes `piotr_freq=true`, so `k=2pi*f/(c*beta0)` in this
time-false model. Native plus-sine RF amplitude is `-1e6*V_MV/P0c_eV`
and phase is `-2pi*LAG`. A finite crab uses the same signed amplitude
times its length; a thin crab has no length factor. This reproduces the
pinned PTC RF-dipole density convention. Source crab TILT is explicitly
reported inert, as independently witnessed by identical active tracks.
Sextupole `K2` has the same factorial convention as native `kn[3]`.
Corrector KICK is an integrated positive kick in its named plane.

Current frame rotations map to negative native Patch angles; translation
uses `dx=DX,dy=DY,dz=DS,t_offset=-DS`. Two finite six-dimensional points
through each of four frame-change families are stored independently.
PTC beta/alpha output is transposed from plane-mode to mode-plane order;
beta is divided by `1+delta_closed`, and third-plane alpha changes sign.
These rules were derived from pinned source and independently checked
against Taylor eigenvectors, not fitted by changing native tracking.

## Fixed tolerances and measured maxima

Every scalar comparison uses
`abs(actual-reference) <= atol + rtol*max(1,abs(reference))`.

| Quantity | atol | rtol |
|---|---:|---:|
| Survey position and arc, m | 3e-9 | 0 |
| Survey orientation matrix | 3e-12 | 0 |
| Portable tracking | 3e-12 | 1e-11 |
| Full-lattice tracking | 3e-9 | 1e-9 |
| Portable Taylor map | 2e-10 | 2e-10 |
| Full-lattice Taylor map | 2e-7 | 2e-8 |
| Origin finite-difference map | 3e-7 | 1e-6 |
| Portable physical optics | 3e-8 | 3e-8 |
| Full-lattice physical optics | 3e-5 | 3e-6 |
| Tune cosine | 3e-8 | 0 |
| Counts and classification predicates | 0 | 0 |

Maxima below combine the source and emitted comparisons; each residual's
own tolerance and count remain in the machine-readable per-case report.

| Quantity | Largest absolute residual |
|---|---:|
{metrics()}

The full-machine finite-difference step is `2e-6`; the portable step is
stored per case. A measured resolution ladder at `2e-8`, `2e-7`, `2e-6`
gave source/oracle Jacobian residuals 1.866276638e-6, 2.459723391e-7 and
2.819005551e-8, while the independent Taylor maps already agreed near
1e-11. The step change resolves amplified endpoint roundoff without
changing acceptance bounds; the study is committed alongside the claim.

## Supplied unmatched optics

MATCH regions and analysis/output workflows are suppressed only in the
independent oracle's source copy; original construction statements are
parsed by MAD-X. The translator reads original unfiltered sources and
must diagnose MATCH and SURVEY rather than execute them. Both sides retain
supplied pre-match strengths. Surveys use the same zero origin and identity
frame, so a recognized source SURVEY's external origin is not imported.

All eight hi-2s HSR drivers have stable transverse periodic optics under
this model. The three hi-8s-2c drivers initially crash PTC's default periodic
solver. The unchanged PTC tracking map was therefore subjected to a logged
damped Newton search (24 iterations maximum, derivative step 1e-6,
residual target 1e-10, up to ten powers-of-two backtracking steps).

* `hsr_08`, 275 GeV: search remained at residual 0.15972641223068143.
  A full initial-value PTC Twiss run succeeds at the recorded entrance
  point. Native covariance transport agrees at the exit; periodic optics
  remain unavailable.
* `hsr_09`, Au injection: the transverse fixed-point residual reached
  5.91e-15. Its eigenvalues include -11.6996647552 and -0.08547253455,
  plus 0.7676048248 +/- 0.6409234220i. One stable cluster mode survives.
* `hsr_10`, proton injection: the transverse residual reached 4.4e-15.
  Eigenvalues are -10.2079244375, -0.09796310760, 0.30504242894 and
  3.27823248547; no stable transverse mode survives.

PTC prints finite beta/tune columns at the latter two hyperbolic points.
Those columns are not a stable-periodic reference. Native analysis must
report unstable clusters, the same resolved stable cluster-mode count,
and unavailable whole-frame optics. `physical.tunes=[]` is preserved by
its documented complete-frame contract. A red exact-linear reproducer
exposed the earlier instrumentation mistake of counting that empty field
as a partial-spectrum inventory; the corrected regression passes. No
analysis runtime or numerical tolerance was changed.

Coasting PTC closes the transverse orbit and momentum while leaving the
accumulated path offset unconstrained. The comparison uses the explicit
`closed_orbit=:warn` policy and stores every degradation/residual. Of the
48 periodic comparisons, 31 native analyses are `passed` and 17 are
`degraded`; none is advertised as a six-dimensional fixed point when it
is not. Native automatic closed-orbit finding and complete s-dependent
Twiss profiles are not claimed by this unit.

The twelfth supplied HSR driver,
`EIC-HSR-main/lo-8s-2s/041-05-collision/hsr.madx`, is invalid independently
of Octopus: unmodified MAD-X terminates with
`line contains unknown element: ir12_lo`. The original fatal output and
its hash are stored in `invalid_inputs`; no replacement lattice is
invented. This is the one rejected full-input scenario.

## Default order, live updates and falsification

The separate default METHOD 2 reference executes four configurations,
60 particles per source/emitted path, including zero and active fields.
All pass. A second experiment translates one portable zero-field lattice
once, then updates all five field knobs and the relevant phase overrides
against each stored state, recompiling the consuming native maps:

| Method | Live states | Particles | Largest absolute endpoint residual |
|---|---:|---:|---:|
| 4 | {controls['method4_live_fields']['configurations']} | {controls['method4_live_fields']['particles']} | {fmt(controls['method4_live_fields']['max_abs'])} |
| 2 | {controls['method2_live_fields']['configurations']} | {controls['method2_live_fields']['particles']} | {fmt(controls['method2_live_fields']['max_abs'])} |

Intentional source-field defects are tested against the zero and first
active fixture; the active source tracking alone rejects each one:

| Injected defect | Active tracking max abs | Active tracking ratio | Zero passes | Active rejected |
|---|---:|---:|---|---|
{defects()}

The reproducible controls driver ran 16/16 assertions successfully under
Julia {controls['julia_version']} with {controls['threads']} thread. It also
checks both exact-linear hyperbolic classifier regressions. Full-lane suite
coverage runs every stored portable case, both integration methods, live
updates, defect witnesses, four frame families and source-independence
controls without requiring the external engine or Downloads inputs.

## Independence and neighbour audit

The emitted script is included only after deleting the source translation's
private knob registrations and hiding every scratch input. Direct emitted
survey, tracking, Taylor and optics comparisons all execute. The negative
control removes generated knob declarations and must fail, preventing a
fresh module from concealing leaked global registry state.

Survey coverage starts from independent raw oracle occurrence names.
Only generated `drift_N:0` rows and endpoints are excluded; explicitly
named `drift_1:1` remains mandatory. Missing whole source placements,
nonfinite rows and empty reductions fail. Completed-turn tracking rows
require actual endpoint s and turn1 in trackone/tracksumm, with consistency
when both publish a row. Sampled fields are checked against values read
back by MAD-X, and method/NST readbacks are asserted rather than trusting
requests. Root and the integration reviewer independently inspected these
seams; the root separately reproduced the hyperbolic analysis contract.

This unit did not run the final repository gate, active CUDA tests,
thread-count invariance, radiation/stochastic/fringe/radial-Bessel models,
reverse beams, or an unbounded random campaign. The parent report records
its final-tree gate and backend checks. The original 5.03.06 contract
fixtures and their coordinate rules are preserved.

## Per-case numerical receipt

All rows below also repeat survey/tracking/Taylor/optics on emitted Julia.
Tracking and Taylor columns are absolute residuals; ratio is the maximum
over every recorded source and emitted check. Every row has 15 particles.

| Case | Optics classification | Explicit survey rows | Tracking max abs | Taylor max abs | Worst ratio |
|---|---|---:|---:|---:|---:|
{percase()}

## Evidence files

| Artifact | SHA256 |
|---|---|
{hashes()}

Owned implementation and notes:
`validation/madx_translation_reference.py`,
`validation/madx_translation_ptc.jl`, `test/suite/madx_ptc.jl`,
`docs/design/madx_ptc_validation.md`,
`docs/theory/madx_field_conventions.md`, and this unit report.
Scratch oracle logs are under
`/tmp/octopus-madx-translation-oracle-vgcsqcds` (primary) and
`/tmp/octopus-madx-translation-oracle-zlkb96po` (METHOD 2).
The parent archives the named scratch drivers and red/green receipts.
'''
out=root/'docs/history/audit_madx_translation_2026_11_29_unit_reports/U3_validation.md'
assert not out.exists(), 'Frozen history report already exists; do not overwrite'
out.write_text(text)
print('WROTE',out,'bytes',len(text))
