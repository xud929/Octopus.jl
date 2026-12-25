# A programmed ring with local energy changes

This is model 7b of the [turn-value design](../design/turn_values.md).
It applies to each line of a TrackingTask or StrongStrongTask with an
entrance program and at least one ThinAcceleratingCavitySpec. The program gives the reference at the line
entrance on each turn, including the entrance after the last turn.
A thin RF or finite PTC cavity gives particles kicks at fixed reference.
A thin **accelerating** cavity also changes the reference. This distinction
lets a ring contain a bunching station alongside its accelerating stations.

Without an accelerating station the [boundary model](reference_ramp.md)
still describes a prescribed external step. Without a program the existing
[transfer line](rf_cavity_and_reference_energy.md) remains single pass.
The same accelerating map serves both uses. Only the ring supplies the
wrapped velocity slip and requires closure.

## From one station to the next

Write $m$ for the rest energy in eV, $q$ for signed charge in elementary
charges, $E_i$ for the design energy entering station $i$, and
$P_i=\sqrt{(E_i-m)(E_i+m)}$ for reference momentum times $c$, in eV.
Then $\beta_i=P_i/E_i$ and $\gamma_i=E_i/m$. With $V_i$ in volts,
$S_i=qV_i/P_i$ is dimensionless. A specified normalised strength instead
sets $qV_i=P_i S_i$. Use $k_i=2\pi f_i/c$ in inverse metres and phase
$\phi_i$ in radians relative to design arrival. The design particle at
zero delay gains

$$
G_i=qV_i\cos\phi_i,\qquad E_{i+1}=E_i+G_i.
$$

Thus positive voltage at zero phase accelerates a proton. Deceleration
is allowed while both entrance and exit are finite and above rest.
The host uses the realised inputs in Float64 for the reference, including
the stored phase of a typed spec. Particle maps use their tracking type.
A declared local energy must agree with the preceding exit. Species stays
fixed. A physical voltage without an explicit energy takes the reference
at that occurrence. The same rule supplies the local energy in the derived
Gaussian kick scale proportional to $1/E_i$. Its luminosity normalisation
is independent of this change. Normalised magnets retain their setpoints.

## Time and the particle map

For a segment of design length $d$ in metres the design clock advances by
$d/(c\beta_i)$. The geometric maps carry the path deficit $z$. At a thin
RF or accelerating kick first add the [velocity slip](arc_survey_and_velocity_slip.md)
$d(\beta/\beta_i-1)$, with $\beta$ the incoming particle speed divided by
$c$. Dividing the result by $\beta$ gives the time coordinate
$u=-c\Delta t$ in metres. Indeed an on-axis particle needs an extra
$d(1/\beta-1/\beta_i)/c$ seconds and a longer path contributes a further
$-z/(c\beta)$. The shift uses the factored expression of the slip note.
It survives zero voltage. Each centre takes the distance since the previous
thin centre, wrapping the tail onto the first centre even at injection as
in the established ring convention. At a line boundary the tail's slip is
therefore pending until the next centre. For a cavity of nonzero length
the two half drifts straddle the kick. The split assumes the particle
momentum is constant between thin kicks for purposes of velocity slip.
Distributed PTC kicks retain their own local TIME=false phase and splitting
approximation. Their variation of particle speed within an interval is
outside this slip model.

For $\delta=P/P_i-1$, where $P$ also includes the factor $c$, the time
momentum is $p_t=(\sqrt{P^2+m^2}-E_i)/P_i$. The electric kick changes the
physical energy by $qV_i\cos(k_i u+\phi_i)$. Subtracting the new design
energy and dividing by the new momentum gives

$$
\rho_i=P_i/P_{i+1},\qquad
p'_t=\rho_i[p_t+S_i\cos(k_i u+\phi_i)-S_i\cos\phi_i].
$$

The kick leaves $u,x,y$ continuous. Transverse physical momenta stay fixed,
so both normalised momenta acquire $\rho_i$. Convert back to path coordinates
at the exit with $E'=E_{i+1}+P_{i+1}p'_t$, $P'=\sqrt{E'^2-m^2}$,
$\delta'=P'/P_{i+1}-1$ and $z'=(P'/E')u$. The code uses the cancellation-free
conversions in the [RF note](rf_cavity_and_reference_energy.md).
The zero-delay design particle remains at the origin. The slip shear
and fixed-reference kick have unit determinant. Changing the three
momentum units gives determinant $\rho_i^3$. A normalised corrector adding
$a$ between two stations gives a final contribution $a P_2/P_3$ to $p_x$.
Deferring both changes to the end would give $a P_1/P_3$. The exit energy
alone cannot distinguish these maps.

## Closure and harmonic frequency

For station centres $s_1,\ldots,s_N$ along the fixed arc $C$, take
$s_0=0$, $s_{N+1}=C$. Only accelerating stations divide the **design**
clock. The revolution period for this turn is

$$
cT=\sum_{j=0}^N (s_{j+1}-s_j)/\beta_{j+1}.
$$

A harmonic ring cavity uses $k=2\pi h/(cT)$ wherever placed. At constant
speed this reduces to $2\pi h\beta_1/C$. A fixed frequency stays fixed.
Each station's phase is specified relative to its design arrival each
turn. This prescription contains no absolute oscillator clock.

Require $E_{N+1}(n)=E_1(n+1)$ before tracking the turn. Both sides are
Float64, so compare to $10^{-10}+4\epsilon_{64}$ of each reference quantity
plus the rounding of the stored gains, $4\epsilon_i|qV_i|(1+|\phi_i|)$ eV per
station with $\epsilon_i$ the precision unit of its inputs. Applying a Float32
$\epsilon_i$ to the *total* energy would exceed one turn of a slow ramp and
pass stations with no voltage. Require both energy and momentum agreement. Close to rest, two almost identical
total energies can correspond to substantially different momenta.
Use the shared physical exit reference to round the exit speed,
Lorentz factor and momentum ratio once into the tracking type. A mismatch is a setup error. At a flat top the net design gain
must vanish. The momentum ratios already telescope to the programmed
ratio. Applying it again would double the damping. An in-line observer
sees coordinates in its local units. The last station supplies the exit
units for the task observers. The beam's public reference and task cursor
advance on successful window completion.

## Small Float32 steps

When $0 < |d| \le 10\epsilon_{32}$ with $d=(P_i-P_{i+1})/P_{i+1}$,
compute $d$ on the host before converting it to Float32. Rounding $1+d$
alone can erase the change. Even with an accurate $d$, rounding the
product every turn can produce a systematic error whose size depends on
the particle's mantissa. The [10,000-turn checks](../history/audit_float32_ramps_2026_12_25.md)
show both effects.

For $p=p_x,p_y$, carry a relative error $e$ for this particle and plane.
Form $q=d+e+de$, compute $y=\operatorname{fma}(q,p,p)$, then save
$e'=\operatorname{fma}(q,p,p-y)/y$. The subtraction of nearby normal
momenta is exact. Thus $y(1+e')$ recovers $p(1+e)(1+d)$ to the rounding
of the small terms. The relative form follows changes in sign and amplitude.
A zero or subnormal result starts the next scaling with no correction.

For the longitudinal momentum, add the small change to $\delta$ with a
compensated sum. At an external boundary the change is $d(1+\delta)$.
At an accelerating station let $R=S\cos\phi$ and let
$K=S(\cos(ku+\phi)-\cos\phi)$ be the kick relative to the design gain.
The changes in time momentum and inverse speed are

$$
\Delta p_t=K+d(p_t+K),\qquad
\Delta(1/\beta_0)=d/\beta_0+(1+d)R .
$$

Since $(1+\delta)^2=1+2p_t/\beta_0+p_t^2$, subtraction at the entry
and exit gives

$$
\Delta\delta =
\frac{\Delta p_t(2/\beta'_0+p'_t+p_t)+2p_t\Delta(1/\beta_0)}
     {2+\delta'+\delta}.
$$

The ordinary exit conversion supplies $\delta'$ for the denominator and
the new longitudinal position. This avoids repeatedly rounding a conversion
back to nearly the same momentum. The ordinary loss check still applies.
The correction covers reference scaling. Errors from other maps remain.

## Two live beams

At each marker let $E_a$ be beam $a$'s local total energy, after all its
upstream stations on this turn. The [physical coupling](gaussian_subtracted_pic_solver.md)
for the kick *on* $a$ due to $b$ is
$k_{ab}=q_a q_b r_{0a} N_b m_a/E_a$, where $m_a$ is the rest energy.
The charges are signed. Exchanging the beams exchanges the mass, radius,
population and energy roles. The coupling has units of length.
At fixed species and population, $k_{ab} E_a$ is constant up to rounding.
An explicit solver override replaces the entire corresponding coupling.
Each solver applies its own slice or deposit weight afterwards, with the
original global number of macroparticles in the denominator. Neither
a change of momentum units nor a local loss changes that denominator.

The marker itself applies no reference change. The external step on a
line without stations follows its last segment. The station ratios on
the other line may already have closed its turn. The two beams can
therefore reach the marker at different fractions of their respective
energy changes. The orbital clocks and station phases are prescribed
independently. Synchronism of two physical rings is an input assumption.

## External control

In Xtrack the time coordinate zeta is $\beta_i u$. With relative time,
the RF sine takes phase minus $k u$, and the charge is an absolute value.
Use a signed voltage for the charge sign and phase $\pi/2-\phi_i$ so
that the sine equals the cosine above. Follow each kick with
ReferenceEnergyIncrease using $P_{i+1}-P_i$ in eV. Compare zeta divided
by the reference beta with $z/\beta$ at the kick, including nonzero delay,
both transverse momenta and off-momentum particles. A sign error is
invisible at zero phase or zero delay, so the comparison must use both.
