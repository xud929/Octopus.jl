# Distributed correctors, RF cavities and crab cavities

This note defines the tracking maps of `CorrectorSpec`, `RFCavitySpec` and
`CrabCavitySpec`. Each spec has its own map below; they share only the
integration stages. The existing thin-element kinds retain their previous
meaning. In particular, `ThinRFCavitySpec(L=...)` remains a localized energy
impulse between two drifts, and `ThinCrabCavitySpec` remains its documented
ultrarelativistic gradient model.

The external reference is MAD-X **5.09.03**, tag commit
`3865cb633e66fb4cf53d2f37b00c919dbd6ab495`, with PTC `MODEL=1`,
`EXACT=true`, `TIME=false`, `METHOD=2` or `4`, a stated `NST`,
`TOTALPATH=0`, no radiation, no cavity fringe fields and no radial Bessel
terms. MAD-X sets PTC's `piotr_freq=true` at universe creation: this matters
even though the standalone PTC library initializes it false. The reference
configuration and source-value conversions belong in the translator's
validation record; they must be recorded, not inferred from command defaults.

Relevant source at that tag:

- [`madx_ptc_module.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/5.09.03/src/madx_ptc_module.f90):
  universe creation, beam charge policy, and construction of RF/crab/corrector
  fibres;
- [`Sn_mad_like.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/5.09.03/libs/ptc/src/Sn_mad_like.f90):
  `HKICKTILT`, `GKICKTILT`, `RFCAVITYL`, and `EL_Q`;
- [`Sh_def_kind.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/5.09.03/libs/ptc/src/Sh_def_kind.f90):
  `DRIFTR`, `INTE_CAV4R`, `KICKCAVR`, `CAVITYR`, and
  `ADJUST_TIME_CAV4R`;
- [`madx_ptc_track_run.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/5.09.03/src/madx_ptc_track_run.f90):
  `Coord_MAD_to_PTC` and `Coord_PTC_to_MAD`. The external table's time
  orientation differs from the old 5.03.06 reference used elsewhere in this
  repository. Reusing an old sign-flip matrix without checking the current
  I/O conversion is incorrect.

## 1. State, drift and splitting

The Octopus state is the canonical tuple

\[
 u=(x,p_x,y,p_y,z,\delta),\qquad
 z=s-\ell,\quad \delta=\Delta P/P_0.
\]

The straight exact drift is the existing magnetic-family map. For length
\(d\), let \(p_s=\sqrt{(1+\delta)^2-p_x^2-p_y^2}\). Then

\[
 x' = x+d p_x/p_s,\quad y'=y+d p_y/p_s,\quad
 z'=z-d\left[(1+\delta)/p_s-1\right],
\]

with all momenta unchanged. The implementation uses the cancellation-free
equivalent
\(z'=z-d(p_x^2+p_y^2)/[p_s(1+\delta+p_s)]\). An unphysical negative
radicand produces the ordinary dead-particle NaNs, using the shared drift's
loss semantics, rather than throwing in a particle kernel.

The integrated field is divided into `nst` equal slices. Method 2 composes
\(D(d/2)K(1/\mathrm{nst})D(d/2)\), where \(d=L/\mathrm{nst}\).
Method 4 uses the same Forest-Ruth drift and kick coefficients as the
existing lattice magnets and PTC. The local reference position advances
through every drift, including negative method-4 stages. Thus changing
`nst` or `integrator_order` changes the actual map, rather than merely its
metadata. At `L=0` the element is one integrated kick and both integration
options are deliberately inactive.

## 2. `CorrectorSpec`: distributed magnetic steering

The spec stores integrated kicks \((h,v)\), independent of `L`. A kick
with weight \(w\) is

\[
 p_x'=p_x+wh,\qquad p_y'=p_y+wv,
\]

with the other coordinates unchanged. Its generating potential is
\(U=-hx-vy\). Distributed drift/kick integration therefore preserves the
path-length change caused by steering within the magnet. Replacing the
magnet by a single kick at its centre generally changes nonlinear tracking,
even when its linear transverse response is close.

The signs are the corrector convention: positive `hkick` increases `px`,
positive `vkick` increases `py`. They are opposite to the normal dipole
field coefficient in the horizontal multipole convention. `L=0` gives
exactly the existing `KickerSpec` map without requiring a field-density
division by zero.

## 3. `RFCavitySpec`: distributed longitudinal momentum kick

The model is explicitly PTC's `TIME=false` momentum-kick model. It does
not claim to be the exact energy-to-momentum conversion used by
`ThinRFCavitySpec`. With frequency \(f\), reference speed \(\beta_0 c\)
and additive phase \(\phi\), define

\[
 k=\frac{2\pi f}{\beta_0c},\qquad
 \theta=k[z+\chi(L/2-s)]+\phi,
\]

where \(s\) is the local reference position of the integration kick and
\(\chi\) is `cavity_totalpath`. The half-length term makes `phase` the
reference phase at the centre. Setting `cavity_totalpath=false` removes
the reference-path phase advance, corresponding to PTC's
`no_cavity_totalpath=1` model.
With method 2 and `nst=1`, the only kick is at the centre, so this reference
phase term is zero and the flag is deliberately invisible at that working
point. Its effectiveness check uses multiple slices.

For integrated dimensionless amplitude \(a\), a weight-\(w\) kick is

\[
 \delta'=\delta+wa\sin\theta.
\]

All other coordinates are unchanged by that kick. A generating potential is
\(U=a\cos\theta/k\), up to a coordinate-independent constant. At
\(f=0\), the well-defined kick is the constant
\(\delta'=\delta+wa\sin\phi\); the implementation never divides by
\(k\).

This native DC limit is an extension of the kick formula, not a promise about
MAD-X's cavity-activation policy. A sole nonzero-voltage MAD-X cavity with
both `FREQ=0` and `HARMON=0` is disabled by that interface's PTC `NOCAVITY`
selection and tracks as a drift (confirmed for both RF and crab cavities).
The translator rejects an active source cavity without a resolvable positive
frequency or harmonic instead of silently emitting the native DC kick.

The spec's `strength` is \(a\), not a voltage with an implicit charge or
normalization. Conversion from MAD-X `VOLT`, `LAG`, `FREQ` and beam data
is an explicit translator operation. The reference speed is derived, never
given: the cavity's one reference input is `gamma0` (finite and above 1, or
`reference = ReferenceParticle(...)`, whose \(\gamma_0\) is stored), and
\(\beta_0=\sqrt{(\gamma_0-1)(\gamma_0+1)}/\gamma_0\) is formed at compile
for the frequency conversion, the thin cavities' rule (owner decision 4,
applied to these kinds by the owner's decision of 2026-12-05 in the hygiene
batch). `beta0` was this spec's input, defaulting to 1, until then; it is
refused by name on every route now, because near the speed of light it is an
ill-conditioned spelling of the reference (about 0.5 % in \(\gamma_0\) at
275 GeV in Float32). A derived \(\beta_0\) differs from a typed one in the
last bits, which moves the PTC comparisons by rounding only (recorded with the
batch).
Neither `gamma0` nor `reference` given is the physical-input form (plan
step 5b, the owner's answer of 2026-12-06), as the thin cavities' `voltage`
alone is: no \(\gamma_0\) is stored, and the compile takes it from the
reference in scope, the executing beam's current reference under
`execute!(task, beam)` or `compile_runtime(spec; reference = ...)`, so the
cavity is the `reference = ref` one at that reference, bit for bit; it is
refused by name with none in scope and downstream of
an accelerating cavity, where the beam's reference is not the local one.

*The voltage route* (plan step 7, the owner's answer 12 of 2026-12-07). A
strength \(a\) is a normalization: \(a=qV/(P_0c)=qV/(\beta_0E_0)\) for a peak
voltage \(V\), stale once the reference momentum moves. The cavity also takes
the thin ring cavity's physical inputs, `voltage` with `e0`, `mc2` and
`charge` (or `reference = ReferenceParticle(...)`, whose `E0`, `mc2` and
`charge` are stored; `voltage` alone is the physical-input form), and the
compile derives \((\beta_0,\gamma_0)\) from \((E_0, mc^2)\) and
\(a=qV/(\beta_0E_0)\) by the thin cavity's functions (`_reference_pair_fold`,
`_rf_strength_fold`), so at a fixed reference the compiled cavity is the
strength route's built from those numbers bit for bit (a typed `Float32`
cavity derives in its inputs' precision and rounds once, one `Float32` ulp of
\(\beta_0\) from the strength route, which narrows \(\gamma_0\) first). The
sign and charge convention is the thin cavity's (\(q\) signed); the MAD-X
translator keeps the strength route with its own PTC `NOCHARGE` normalization.
The kick enters \(\delta\), following PTC's `TIME=false` coordinates, although
\(qV/(P_0c)\) is the change of \(p_t=\Delta E/(P_0c)\). To first order
\(\Delta E=\beta_0P_0c\,\Delta\delta\), so the particle gains
\(\beta_0qV\) and not \(qV\). At 100 kV that is 92.7 keV for a 2.5 GeV proton
and 31.4 keV at 50 MeV kinetic, where `ThinRFCavitySpec` gives 100 keV.
Divide the voltage by \(\beta_0\) to ramp or to compare with a thin cavity
at low energy.
With `reference_program` the host computes the wave number and normalized
strength at the energy of each turn. Use physical voltages or a declared
reference whose energy reads the same program knob. A fixed normalized
strength, including an explicit zero, is refused because it would retain
the old normalization. An omitted plane has zero kick.

## 4. `CrabCavitySpec`: distributed RF dipole and longitudinal coupling

The phase and drift stages are those of section 3. With integrated
transverse amplitudes \((a_x,a_y)\), the kick follows from

\[
 U=-(a_xx+a_yy)\sin\theta:
\]

\[
 p_x'=p_x+wa_x\sin\theta,\quad
 p_y'=p_y+wa_y\sin\theta,\quad
 \delta'=\delta+wk(a_xx+a_yy)\cos\theta.
\]

The longitudinal term is required by symplecticity. In particular,
\(\partial\Delta p_x/\partial z=\partial\Delta\delta/\partial x\),
and similarly in the vertical plane. A sign conversion that gets the
transverse kick right while dropping or reversing this energy channel is
incorrect.

`strengthX` and `strengthY` are scalar integrated kick amplitudes; the voltage
route of section 3 gives them as `voltageX` and `voltageY` (integrated
deflecting voltages, \(a_{x,y}=qV_{x,y}/(\beta_0E_0)\), an absent one zero), with
the same storage, derivation and ramp rule (plan step 7). The thin
crab's existing gradient convention instead gives
\(\Delta p_x=-g_x\sin\theta/k\), so even in a common longitudinal
convention its gradient would be \(g_x=-ka_x\). The translator must not
copy one strength field into the other by name.

MAD-X 5.09.03 has a further measured normalization boundary: `EL_Q`
divides the finite RF cavity's `VOLT` by length, but does not divide the
crab's RF-dipole `BN(1)` by length. Consequently a finite crab created by
that MAD-X interface has an integrated RF-dipole amplitude proportional to
`VOLT*L`; the exactly zero-length interface uses `VOLT` directly. The
translator reproduces this versioned reference behavior explicitly. The
native spec itself has a continuous zero-length limit at fixed integrated
amplitude, without baking the source interface's discontinuity into native
physics.

The native placement wrappers can rotate this full canonical map. This does
not imply that every source-code rotation attribute is active: the MAD-X
5.09.03 PTC input branch for `CRABCAVITY` does not transfer its `TILT`,
and paired nonzero-field runs with `TILT=0` and `0.17` give identical PTC
results. A translator targeting that interface reports the source attribute
as inert instead of introducing a native rotation that the reference never
applied.

## 5. Symplecticity, optics and geometry

Every kick above is an exact canonical transformation at a fixed reference
position, and every drift is an exact Hamiltonian flow. Their composition
is symplectic for either integrator and any positive `nst`, to numerical
roundoff. Native Twiss and transfer matrices differentiate this same map;
there is no separate MAD-X `TWISS` corrector approximation.

The survey advances each of these straight element frames by its physical
`L`, independent of field amplitude. A zero-voltage crab or zero-kick
corrector therefore retains its length. Generic placement and design-roll
wrappers apply unchanged; no new convention is hidden inside these maps.

## 6. Validation boundaries

The focused suite checks zero-length identities, exact zero-field drift
limits, canonical cross derivatives, finite-length versus localized
differences, integration settings at the runtime consumer, invalid inputs,
numeric types and survey length. The shared symplecticity and element
parameter effectiveness contracts include all three kinds. External
reference checks must use active fields, longitudinally displaced particles,
off-momentum particles and reproducible signed random strengths, with the
MAD-X/PTC version, internal reference mass, effective charge policy and
I/O orientation recorded.

An axisymmetric RF body commutes with a roll about its own axis. Thus the
generic all-parameter probe cannot obtain strong evidence for every roll
under one placement convention: in its MAD-X placement setting `tilt`
turns the pitch axes while `ref_tilt` leaves the displaced axisymmetric
body unchanged; in the default Bmad placement setting the roles differ.
The focused suite separately checks both effective settings and the
structural body-roll identity instead of treating roundoff as strong
consumption evidence.

`validation/ptc_finite_length_device_ir.jl` compiles kernels for every
registered runtime owning the shared body's kick methods, in Float32 and
Float64, with an explicit `sm_80`/PTX 8.0 target and GPUCompiler's device-IR
validation enabled. Runtime length, integration-order and phase-clock
branches remain in those kernels. This check can run without a CUDA device
or context; it produces PTX and a configuration/hash receipt, and performs
no GPU execution or numerical backend comparison.

This model excludes cavity fringe fields, Bessel radial corrections,
radiation, modulation and reference-energy changes. An importer must reject
requests for these effects or report an explicitly selected inert value;
it must not silently accept an active unsupported field. CPU checks cannot
certify CUDA execution: the rounding reader's CPU-against-CUDA rule (G,
`../design/rounding_policy.md`) still requires an active-device run when no
GPU is available locally.
