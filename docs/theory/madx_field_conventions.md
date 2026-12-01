# MAD-X source values and the PTC tracking convention

This note fixes the numerical conversion boundary for the MAD-X source
translator. Element names and parameter names do not establish equivalent
physics. The tracking derivations of the new finite-length elements are in
`ptc_finite_length_elements.md`; this note establishes what source numbers
mean and how the external oracle presents them.

## Reference and scope

The development oracle is MAD-X **5.09.03**, release source
[`3865cb633e66fb4cf53d2f37b00c919dbd6ab495`](https://github.com/MethodicalAcceleratorDesign/MAD-X/tree/3865cb633e66fb4cf53d2f37b00c919dbd6ab495).
The reference model is `ptc_create_layout, model=1, exact=true, time=false`,
with the same stated integration method and step count on both sides.
`TOTALPATH=0`, radiation, stochastic effects and global fringe fields are
inactive. MAD-X's default `nocharge=true` is part of this model. It does
not mean the lattice's reference particle has positive charge: the original
charge remains in `ReferenceParticle`, while the source's normalized field
parameters follow the oracle's charge convention.

The mathematical meaning of normalized magnetic strengths and Octopus's
path-length coordinates is derived in
`lattice_hamiltonian_and_conventions.md`. Those older PTC reference tables
were generated with **5.03.06**. Their output-coordinate and internal-mass
conventions must not be copied into a current-engine converter.

## Magnetic coefficients and sextupoles

MAD-X defines

\[
B_y+iB_x=(B\rho)_0\sum_{n\ge0}\frac{K_n+iK_{ns}}{n!}(x+iy)^n.
\]

`K2` is a distributed sextupole coefficient in m⁻³. `KNL[3]` is the
corresponding integrated coefficient in m⁻². Octopus's `k2` and the third
entry of `kn` use the same factorial convention; they receive the MAD-X
number without an additional factor of two. A thin normal sextupole must
therefore give

\[
\Delta p_x=-\frac{K_2L}{2}(x^2-y^2),\qquad
\Delta p_y=K_2Lxy.
\]

The independent identity is the kick, not the numerical equality of the
two source fields. A converter to a potential parameter written as
`-λ(x³-3xy²)/3` would instead need `λ=K2/2`. The seeded campaign perturbs
this factor deliberately to ensure that its tracking comparisons fail.

MAD-X `HKICKER.KICK` and `VKICKER.KICK` are integrated signed kicks,
positive in their named plane. They are not the magnetic dipole `K0L`,
whose horizontal kick has the opposite sign. A finite-length corrector
distributes that integrated kick over its physical length and retains
its length when the kick is zero.

For a curved magnet, geometric curvature and magnetic dipole strength
are separate quantities. The current PTC
`SUMM_MULTIPOLES_AND_ERRORS` branch adds `K0-ANGLE/L` to the residual
field when source `K0` is nonzero. Thus the native geometry remains
`h=ANGLE/L`, while its total `b0` is the supplied nonzero `K0`; exact
source zero is the sentinel that uses the design curvature. The same
release consumes quadrupole `K0`. This was checked against active
current-engine probes and must not be inferred from the older 5.03.06
bend tests, whose constructor behavior differs. A source `KNL` term and
its named distributed coefficient are additive. For an `RBEND`, that
integrated coefficient is divided by the physical arc length, while the
source length describes the chord.

## Current PTC coordinates, and a measured version change

The current tracking reference table uses

\[
(X,PX,Y,PY,T,PT)=(x,p_x,y,p_y,z,\delta),\quad
z=s-\ell,\quad\delta=\Delta P/P_0.
\]

There is **no extra sign flip on current `PTC_TRACK.T`** when
`TOTALPATH=0`. The code's internal sixth variable is the opposite
orientation; the MAD-X boundary converts it on both input and output.
The source witness is `Coord_MAD_to_PTC` / `Coord_PTC_to_MAD` at the end of
[`madx_ptc_track_run.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/3865cb633e66fb4cf53d2f37b00c919dbd6ab495/src/madx_ptc_track_run.f90).
The corresponding 5.03.06 output routine reversed the sign only when
`mytime` was true. That difference is why the existing historical
time-false references use `z=-T`. Neither convention may be inferred just
from a table column named `T`.

The generator also stores finite-difference tracking derivatives and
PTC's Taylor matrix independently, so a sign error is exposed by drift
path length and the crab's transverse–longitudinal cross derivatives.

## RF frequency, phase and voltage

MAD-X `FREQ` is in MHz, `VOLT` is in MV and `LAG` is in turns. Octopus
frequency and phase are in Hz and radians. A harmonic-only frequency is
resolved from the selected sequence circumference and the reference
particle's speed, rather than guessed from a filename.

There is another global PTC default that matters at finite energy:
`ptc_create_universe` explicitly sets `piotr_freq=true` in
[`madx_ptc_module.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/3865cb633e66fb4cf53d2f37b00c919dbd6ab495/src/madx_ptc_module.f90).
Consequently the time-false cavity wavenumber is

\[
k=\frac{2\pi f}{c\beta_0},
\]

even though the standalone PTC library declares the switch false before
MAD-X initializes it. Reading the library's initial value alone gives the
wrong phase for a proton beam.

For a zero-length normal RF cavity in the chosen model, let

\[
A=\frac{10^6V_{\rm MV}}{P_0c\ [{\rm eV}]},\quad
\phi=2\pi\operatorname{LAG}.
\]

Its time-false map is

\[
\Delta\delta=A\sin(\phi-kz)=-A\sin(kz-\phi).
\]

The native `RFCavitySpec` writes
`δ += strength*sin(k*z + phase)`, so its conversion is
**`strength=-A`, `phase=-2πLAG`**.
This is a direct time-false Hamiltonian map. The pre-existing
`ThinRFCavitySpec` performs an energy–momentum conversion and has a
different strength convention; substituting its parameters without
deriving that boundary is incorrect away from the ultrarelativistic
linear limit.

For a finite-length RF cavity, the PTC constructor divides its stored
longitudinal voltage by `L`, so the integrated voltage remains the
source `VOLT`. Its distributed phase includes the particle's path
inside the cavity and the source's reference-centre correction. This is
why a localized central impulse and a distributed finite-length model
cannot be equated by preserving the total voltage alone.

## Crab kick and its companion longitudinal kick

For the normal thin crab cavity the same source amplitude gives

\[
\Delta p_x=A\sin(\phi-kz),\qquad
\Delta\delta=-kAx\cos(\phi-kz).
\]

The second equation is required by the generating potential and makes
the six-dimensional kick symplectic. In particular
`∂Δpx/∂z = ∂Δδ/∂x`; changing only the transverse sign fails this check.
The native `CrabCavitySpec` uses plus signed strengths in both equations,
so `strengthX=-A`, `strengthY=0`, `phase=-2πLAG` reproduces this map.
Its own design roll rotates the complete canonical kick. However the
pinned MAD-X-to-PTC `CRABCAVITY` case does not consume the source `TILT`
attribute: an active 15-particle comparison at `TILT=0` and `0.17` is
bit-identical. The translator therefore reports nonzero source crab tilt
as inert under this PTC model rather than inventing a vertical kick.

There is a counterintuitive finite-length source detail. MAD-X converts
`CRABCAVITY.VOLT` into an RF dipole coefficient `BN(1)=VOLT*1e-3`.
PTC's `EL_Q` constructor divides the longitudinal RF voltage by `L` but
does **not** divide `BN` by `L`. The distributed crab kick multiplies
that coefficient by the substep length. Therefore the corresponding
integrated crab amplitude is

\[
A_{\rm crab}=\frac{10^6V_{\rm MV}}{P_0c}\begin{cases}
1,&L=0,\\ L,&L>0.
\end{cases}
\]

This is a compatibility rule for this pinned PTC source model, not a
general statement that a physical cavity's integrated voltage grows
with length at fixed voltage. It is independently witnessed by varying
`L` while keeping `VOLT`, `LAG` and the integration prescription fixed.
The source owners are `case(code_crabcavity)` in `madx_ptc_module.f90`,
`EL_Q` in
[`Sn_mad_like.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/3865cb633e66fb4cf53d2f37b00c919dbd6ab495/libs/ptc/src/Sn_mad_like.f90),
and `KICKCAVR` in
[`Sh_def_kind.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/3865cb633e66fb4cf53d2f37b00c919dbd6ab495/libs/ptc/src/Sh_def_kind.f90).

## Reference particle and charge

Current PTC substitutes its internal species mass when the beam mass is
close to a supported species. Its proton mass in this release is
`0.93827208816 GeV`, and its electron mass is `0.00051099895 GeV`
(`precision_constants` in `a_scratch_size.f90`). Older PTC versions use
different constants. Portable low-energy comparisons use the exact
current internal mass on both sides. The supplied ESR beam already
uses the current electron constant.

The `nocharge=true` source branch sets PTC's effective charge to `+1`;
the requested beam charge is still recorded independently. Positive and
negative beam-charge witnesses have identical normalized-field kicks
under this switch. A future `nocharge=false` import mode would be a
different explicit model requiring its own validation; it cannot be
silently inferred from `particle=electron` or `particle=antiproton`.

## PTC periodic-optics output

The one-turn Taylor matrix and the printed optics columns need separate
convention checks. In current
[`madx_ptc_twiss.f90`](https://github.com/MethodicalAcceleratorDesign/MAD-X/blob/3865cb633e66fb4cf53d2f37b00c919dbd6ab495/src/madx_ptc_twiss.f90),
the loop near lines 479–484 writes `beta(k,i)` and `alfa(k,i)` for physical
plane `k`, normal mode `i`. Octopus `physical.beta` and `physical.alpha`
index mode first. The external arrays are therefore transposed before
comparison; matching only diagonal entries would not expose this mistake.

The output routine near lines 1972–2000 multiplies every printed beta by
`onedp`. Under its default `scale_with_pt=true` and `TIME=false`,
`onedp=1+delta_closed` at that row. The canonical beta of a map whose
momenta remain normalized to the design `P0` is consequently

\[
\beta_{\rm canonical}[i,k]
=\frac{\operatorname{BETA}_{ki}}{1+\delta_{\rm closed}}.
\]

Alpha is not multiplied by that factor. The internal third PTC plane is
ordered `(delta, opposite-z)`; the code explicitly swaps its beta and
gamma near lines 496–503 but preserves alpha in its internal orientation.
After transposition, the third physical-plane alpha changes sign to give
the canonical `(z,delta)` value. These source rules are independently
witnessed by normalized eigenvectors of the reported Taylor matrix on
nonzero-momentum, fully coupled periodic orbits.

For coasting `icase=5` output, the neutral coordinate's `RE55=0` is an
omission marker. Completing it with `RE55=1` recovers the six-dimensional
canonical coasting map. PTC's closed-orbit search in that mode fixes the
transverse coordinates and momentum, while a constant accumulated path
offset remains unconstrained. The validation reports that offset and uses
Octopus's explicit `closed_orbit=:warn` analysis policy rather than
claiming a six-dimensional fixed point.

## Frame changes and their version boundary

Current MAD-X/PTC source rotations map to the native `PatchSpec` as

| MAD-X source | Octopus parameter |
|---|---|
| `XROTATION, ANGLE=a` | `angle_x=-a` |
| `YROTATION, ANGLE=a` | `angle_y=-a` |
| `SROTATION, ANGLE=a` | `angle_s=-a` |
| `TRANSLATION, DX, DY, DS` | `dx=DX, dy=DY, dz=DS, t_offset=-DS` |

The translation's extra time offset is essential: native `PatchSpec`
retains the displaced reference path, while current PTC includes the
absolute path to the new entrance face. A purely longitudinal 0.1 m source
translation gives `z_out=z_in-0.1` on axis; omitting `t_offset` would give
an exactly 0.1 m discrepancy. Both formulations can be canonical, but they
do not identify the same reference path without that constant correction.

The same negative rotation signs match **current** MAD-X `SURVEY`. This
has its own source-version boundary: the 5.03.06 `YROTATION` survey step
was `Ry(-a)`, whereas 5.09.03 uses `Ry(+a)` (`suelem` in `src/survey.f90`).
The existing historical survey references intentionally keep their old
conversion. The new importer must not change the native patch map to make
an old external convention appear current.

The reference generator stores two six-dimensional particles through each
of the four source frame-change families. The source field signs, nonzero
longitudinal momentum and absolute-path correction are checked after source
translation, independently of the full HSR lattice's eventual ring closure.

## Evidence and limitations

`validation/madx_translation_reference.py` regenerates source and seeded
oracle data; `validation/madx_translation_ptc.jl` compares translated
and emitted Julia maps. The corresponding design note is
`../design/madx_ptc_validation.md`. Measured counts and residuals belong
to the dated campaign record and reference artifacts, not this derivation.
No claim of equality over all possible field values follows from a finite
random sample. Unsupported fringe, radiation and reverse-beam models
must remain explicit rather than being covered by widened tolerances.
