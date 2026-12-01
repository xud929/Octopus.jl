# U3 — MAD-X PTC translation validation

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

Each side checked 765
six-dimensional one-turn endpoints and
80351 explicit survey
occurrences; source and emitted rows are both required and nonempty.
The largest componentwise acceptance ratio over the entire campaign was
0.0521099266.
All accepted ratios are at most one. No numeric tolerance was widened.
The seed is `261129`; actual sampled values and consumed-source-field
readbacks are stored in the oracle artifact. The zero case plus 31 portable
random draws and the ESR baseline plus seven random configurations are
finite samples, not a proof over every possible field value.

## Reproduction and provenance

The optional external generator is
`validation/madx_translation_reference.py`. It uses CPyMAD 1.18.1,
MAD-X 5.09.03, Python 3.11.5 and NumPy 1.23.5. The loaded libmadx SHA256 is
`149c7c1ab8c364f400a8efdf37e447b217a9ea5f318f9f4543776f45d5c1eb55`.
The pinned release source is
`3865cb633e66fb4cf53d2f37b00c919dbd6ab495`. Source hashes and original archive include
graphs are stored with the reference. The supplied HSR zip SHA256 is
`4de73a899c65c6ce72cd51012567c14f4da013b98121e345cc75ddf7eb88fb08`.

Primary generation command:

```bash
/opt/anaconda3_2024_02/bin/python3 validation/madx_translation_reference.py \
  --cases 32 --nst 8 --full-cases 8 \
  --esr /cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq \
  --hsr-zip /cfs/ad/dxu/Downloads/261129/EIC-HSR-main.zip \
  --all-hsr --refine-hsr-orbits \
  --source-root /tmp/octopus-madx-finite-length-20261129 \
  --output validation/reference/madx_translation_ptc_5.09.03.toml
```

The final standalone comparison used Julia 1.12.4, one Julia thread and
existing package images only; it did not run package precompilation or a
repository gate:

```bash
JULIA_PKG_PRECOMPILE_AUTO=0 julia --startup-file=no \
  --compiled-modules=existing --project=. validation/madx_translation_ptc.jl \
  kinds=portable,esr,hsr output=validation/reference/madx_translation_validation_20261129.toml
```

The reference uses `MODEL=1`, `EXACT=true`, `TIME=false`, `TOTALPATH=0`,
`nocharge=true`, METHOD 4, NST 8. Radiation, stochastic effects and global
fringe fields are inactive. Actual method/NST, flags and effective charge
are stored per case. A separate four-case METHOD 2 / NST 8 reference pins
the translator's default order. The broad PTC aperture
`MAXAPER={1,1,1,1,10,1}` is labelled a request: CPyMAD exposes the command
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
| survey positions and arc | 3.63797881e-11 |
| survey orientation frames | 1.69864123e-14 |
| nonlinear source tracking | 3.4444532e-13 |
| origin finite-difference map | 7.48918074e-08 |
| Taylor map at PTC expansion point | 2.10409468e-11 |
| PTC optics expansion trajectory | 4.38571054e-13 |
| periodic tune cosines | 2.76856316e-12 |
| periodic physical beta | 7.21378797e-08 |
| periodic physical alpha | 3.31558522e-12 |
| periodic physical dispersion | 8.48812951e-13 |
| initial-value physical beta transport | 7.87814258e-13 |
| initial-value physical alpha transport | 1.12798659e-12 |
| unstable linear spectrum | 3.05178105e-12 |
| stable transverse cluster mode count | 0 |
| unstable analysis cluster classification | 0 |
| unstable whole-frame optics unavailable | 0 |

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
| 4 | 32 | 480 | 7.51614262e-16 |
| 2 | 4 | 60 | 5.52672057e-16 |

Intentional source-field defects are tested against the zero and first
active fixture; the active source tracking alone rejects each one:

| Injected defect | Active tracking max abs | Active tracking ratio | Zero passes | Active rejected |
|---|---:|---:|---|---|
| sextupole_factorial | 3.01516497e-05 | 2319357.67 | True | True |
| crab_sign | 4.3768637e-07 | 33668.1823 | True | True |
| rf_voltage | 3.11334784e-09 | 239.488295 | True | True |

The reproducible controls driver ran 16/16 assertions successfully under
Julia 1.12.4 with 1 thread. It also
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
| portable_000 | periodic / degraded | 14 | 3.85975973e-16 | 1.0658141e-14 | 0.00230826959 |
| portable_001 | periodic / passed | 14 | 7.51614262e-16 | 6.43929354e-15 | 0.00215604984 |
| portable_002 | periodic / passed | 14 | 6.05407482e-16 | 1.0658141e-14 | 0.0132854047 |
| portable_003 | periodic / passed | 14 | 5.54909918e-16 | 8.43769499e-15 | 0.00171802526 |
| portable_004 | periodic / passed | 14 | 5.89079863e-16 | 7.10542736e-15 | 0.00185551736 |
| portable_005 | periodic / passed | 14 | 6.00991475e-16 | 1.46549439e-14 | 0.00469272191 |
| portable_006 | periodic / passed | 14 | 4.78903958e-16 | 7.10542736e-15 | 0.00890938674 |
| portable_007 | periodic / passed | 14 | 7.35588822e-16 | 1.0658141e-14 | 0.00443226159 |
| portable_008 | periodic / passed | 14 | 5.49705748e-16 | 5.32907052e-15 | 0.00133372177 |
| portable_009 | periodic / passed | 14 | 6.71554826e-16 | 4.10782519e-15 | 0.00120077479 |
| portable_010 | periodic / passed | 14 | 4.68700599e-16 | 3.77475828e-15 | 0.00605173695 |
| portable_011 | periodic / passed | 14 | 5.3906532e-16 | 3.55271368e-15 | 0.00115697208 |
| portable_012 | periodic / passed | 14 | 5.24428591e-16 | 2.44249065e-15 | 0.00141235244 |
| portable_013 | periodic / passed | 14 | 4.52993644e-16 | 1.59872116e-14 | 0.00166084857 |
| portable_014 | periodic / passed | 14 | 5.09069342e-16 | 6.66133815e-15 | 0.00463173984 |
| portable_015 | periodic / passed | 14 | 5.7938663e-16 | 3.55271368e-15 | 0.00142446994 |
| portable_016 | periodic / passed | 14 | 5.45595097e-16 | 8.8817842e-15 | 0.0015814367 |
| portable_017 | periodic / passed | 14 | 6.45317133e-16 | 7.10542736e-15 | 0.00223318301 |
| portable_018 | periodic / passed | 14 | 5.80030375e-16 | 1.59872116e-14 | 0.00404803157 |
| portable_019 | periodic / passed | 14 | 5.65519853e-16 | 5.32907052e-15 | 0.0015548992 |
| portable_020 | periodic / passed | 14 | 5.08382399e-16 | 4.6629367e-15 | 0.0019037782 |
| portable_021 | periodic / passed | 14 | 4.76693202e-16 | 1.0658141e-14 | 0.00108683122 |
| portable_022 | periodic / passed | 14 | 5.10876064e-16 | 5.32907052e-15 | 0.00182951295 |
| portable_023 | periodic / passed | 14 | 6.76944496e-16 | 8.65973959e-15 | 0.00483996814 |
| portable_024 | periodic / passed | 14 | 5.61725146e-16 | 1.77635684e-15 | 0.00124218187 |
| portable_025 | periodic / passed | 14 | 5.76036614e-16 | 7.10542736e-15 | 0.00150233672 |
| portable_026 | periodic / passed | 14 | 4.97757217e-16 | 1.0658141e-14 | 0.000953032605 |
| portable_027 | periodic / passed | 14 | 6.43281078e-16 | 8.8817842e-15 | 0.00488992256 |
| portable_028 | periodic / passed | 14 | 3.21021675e-16 | 4.10782519e-15 | 0.000736870611 |
| portable_029 | periodic / passed | 14 | 6.00105902e-16 | 1.77635684e-15 | 0.0026121698 |
| portable_030 | periodic / passed | 14 | 5.71993726e-16 | 4.88498131e-15 | 0.00114019744 |
| portable_031 | periodic / passed | 14 | 6.33149505e-16 | 5.32907052e-15 | 0.0053012447 |
| esr_000 | periodic / degraded | 3607 | 3.1794969e-13 | 2.02895478e-11 | 0.012126596 |
| esr_001 | periodic / degraded | 3607 | 2.17515358e-13 | 2.10409468e-11 | 0.0216852085 |
| esr_002 | periodic / degraded | 3607 | 3.29436604e-13 | 1.89306348e-11 | 0.0521099266 |
| esr_003 | periodic / degraded | 3607 | 1.75336533e-13 | 1.96500594e-11 | 0.012126596 |
| esr_004 | periodic / degraded | 3607 | 2.91101959e-13 | 2.05364614e-11 | 0.0234123247 |
| esr_005 | periodic / degraded | 3607 | 1.93974616e-13 | 1.95043981e-11 | 0.0234744847 |
| esr_006 | periodic / degraded | 3607 | 2.90869584e-13 | 1.85558235e-11 | 0.0460776492 |
| esr_007 | periodic / degraded | 3607 | 3.4444532e-13 | 1.89039895e-11 | 0.0122482159 |
| hsr_00 | periodic / degraded | 4705 | 1.50086107e-13 | 5.76427794e-13 | 0.0103973032 |
| hsr_01 | periodic / degraded | 4705 | 1.65200536e-13 | 9.9475983e-13 | 0.00684093002 |
| hsr_02 | periodic / degraded | 4705 | 1.762826e-13 | 6.48370246e-13 | 0.00675975013 |
| hsr_03 | periodic / degraded | 4705 | 1.85919639e-13 | 2.03392858e-13 | 0.00660950584 |
| hsr_04 | periodic / degraded | 4705 | 1.77873558e-13 | 9.62094553e-13 | 0.00816100478 |
| hsr_05 | periodic / degraded | 4705 | 1.90465699e-13 | 6.91002811e-13 | 0.00727913295 |
| hsr_06 | periodic / degraded | 4705 | 1.7229859e-13 | 9.48574552e-13 | 0.00810929957 |
| hsr_07 | periodic / degraded | 4705 | 1.48639564e-13 | 4.92939023e-13 | 0.00632403291 |
| hsr_08 | initial-value transport | 4469 | 1.72347813e-13 | 4.14279722e-13 | 0.00825867734 |
| hsr_09 | unstable periodic orbit | 4469 | 1.30305489e-13 | 1.85078619e-11 | 0.00761482219 |
| hsr_10 | unstable periodic orbit | 4469 | 1.53404199e-13 | 1.09103837e-11 | 0.00795815032 |

## Evidence files

| Artifact | SHA256 |
|---|---|
| `validation/reference/madx_translation_ptc_5.09.03.toml` | `41fa8bf8a5f8b81128a6a36e6792833d73eb2b9a0264c221303e8da836fc100c` |
| `validation/reference/madx_translation_validation_20261129.toml` | `50fd757d65949218f5b792b472b77674e6776195ab643aa00e9714de767b1dd0` |
| `validation/reference/madx_translation_ptc_method2_5.09.03.toml` | `0f03d89bebcb960c982d6d8ec1f5885872f5c039401b645da65b31c71f6ee50a` |
| `validation/reference/madx_translation_method2_validation_20261129.toml` | `68a41520f53ee6b721504b2cd4453b1a532e21db26b7d9ee35892d5d5d1fc77a` |
| `validation/reference/madx_translation_controls_20261129.toml` | `1d54bb7de5a22548d3a8964393a47a889f76cc30c3a922264bceb7ee0a882cbe` |
| `validation/reference/madx_translation_fd_resolution_20261129.toml` | `341c70a5e28af27dc39bc624935c820c779cbb0a42ab22c1298efe0163a10877` |

Owned implementation and notes:
`validation/madx_translation_reference.py`,
`validation/madx_translation_ptc.jl`, `test/suite/madx_ptc.jl`,
`docs/design/madx_ptc_validation.md`,
`docs/theory/madx_field_conventions.md`, and this unit report.
Scratch oracle logs are under
`/tmp/octopus-madx-translation-oracle-vgcsqcds` (primary) and
`/tmp/octopus-madx-translation-oracle-zlkb96po` (METHOD 2).
The parent archives the named scratch drivers and red/green receipts.
