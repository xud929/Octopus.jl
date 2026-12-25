# Following an invariant plane through a mode exchange

**Main result.** In a matched double-bend achromat model the local
longitudinal label changes between RF strengths 0.36175 and 0.36200.
The two underlying eigenplanes remain separated. At the end of the scan
the continued plane carries only 0.001262 of signed longitudinal area,
while the locally selected one carries 0.998738. A separate crossing
with an unresolved group shows why an individual label can be lost.

[Download the six-panel figure](../../validation/reference/coupled_6d/ring.pdf)
or read its [source data](../../validation/reference/coupled_6d/ring.tsv).
The [reproduction record](../history/audit_coupled_6d_2026_12_25.md)
includes software versions, checks and limitations.

## Matching at one observation point

Use the same canonical coordinates and observation point at all settings.
For the convention $u^\dagger S u=-2i$ the absolute symplectic overlap

$$
O_{ij}=\tfrac12 |u_i^\dagger S v_j|
$$

equals one for the same mode up to phase and vanishes between distinct
orthogonal modes. Apply the [six-permutation search](coupled_6d_assignment.md)
to $O$ between successive settings. The gap compares two sums of overlaps.
It is a diagnostic of the discretized matching rule. The entries can
exceed one.

When a target cluster is unresolved, replace its individual columns by
the frame $V$. For each previous frame $U$ of dimension $m$ use

$$
O(U,V)=\frac{\|U^\dagger S V\|_F}{2\sqrt m}.
$$

The Frobenius norm is invariant under unitary changes of either basis.
Each target group has as many slots as complex dimensions. Count a
permutation of identical slots only once. On entering an unresolved
doublet, keep the group in both slots. Following a split, two assignments
of its individual members get equal scores. Report the ambiguity and
continue the group. Recovering a unique member requires another physical
constraint. This experiment covers definite groups.

For a concatenated real basis $A=[\Re V,-\Im V]$ compute
$P=A(A^TSA)^{-1}A^TS$. Inverting this small Gram matrix retains the
cross terms that close, separately computed eigenvectors can lose.
Compare to the manufactured group projector in the original coordinates.

## Unresolved crossing control

Use $W_i=Q_{23}(0.02i) Q_{13}(0.1i)$ with the pair rotations of the
[assignment note](coupled_6d_assignment.md), $i=1,\ldots,7$. The three
phases in the manufacturing frame are $(0.73+\delta,1.41,0.73)$ rad/turn.
The [seven settings](../../validation/reference/coupled_6d/passage.tsv)
use $\delta=-10^{-2},-10^{-5},-10^{-13},0,10^{-13},10^{-5},10^{-2}$.
The two close modes form one unresolved group in the middle three
samples. The 1.41 spectator remains isolated. The group projector differs
from the known rank-four projector by at most $1.50\,10^{-15}$ in
Frobenius norm, against $10^{-11}$. The two recovery scores differ by
$4.44\,10^{-16}$ at the first split and zero at the last sample, both
below $10^{-11}$. The group stays identifiable while the individual
continued label remains unknown.

## Ring construction

This is a linear optics experiment. All element blocks come from
`one_turn_matrix` at the on-axis fixed point. Products act from the right.
Eight symmetric cells of length 7.4 m close the ring with sixteen sector
bends of length 1 m and angle $\pi/8$. Use eight slices, fourth order,
and $b_0=h_{\rm bend}$. Let $B$ denote a bend, $D(l)$ a drift and $Q(k)$
a thin normal quadrupole of integrated strength $k$ in inverse metres.
For $H=D(1)B$, choose the central quadrupole

$$
k_c=2H_{26}/H_{16}=1.3275574105622008\ {\rm m}^{-1}.
$$

This reverses the dispersive angle at the symmetry plane. The mirror
half cancels the dispersion. The script checks
$\|(B D(1) Q(k_c) H)_{r,6}\|<10^{-12}$ and the unperturbed ring
dispersion column below $10^{-11}$. Use SI numerical coordinates for
these checks. Precede the double bend by the following entrance sequence
and append its reverse.

$$
Q(0.11),D(0.45),Q(0.46),D(0.9),Q(-0.78),D(0.35).
$$

Place thin skew quadrupoles of $+0.001$ and $-0.001$ inverse metres
after cells 3 and 8. Apply a horizontal thin crab kick with
`strengthX=(-0.001,)`, the linear velocity slip $C/\gamma_0^2$ in
entry $(5,6)$ and the RF kick, in that order. Observe immediately
after RF. The bare cavity omits slip, so it enters once through the
explicit shear. See [the velocity derivation](arc_survey_and_velocity_slip.md).
At $\gamma_0=6000$ and circumference 59.2 m, harmonic 72 gives
364.612443855 MHz. The RF control is $qV/(P_0 c)$, sampled from 0.33
to 0.39 in steps of 0.00025. These strengths place a crossing in a
compact test lattice. They are not an operating proposal.

## Reading the figure

The first point uses global signed areas at weak mixing
($h=0.999016$). The smallest sampled circular phase separation is
0.00347480 rad/turn at 0.36175. The local assignment gap reaches
0.114623 there, while the smallest successive overlap gap is 1.87151.
No exact score tie is sampled. Local and continued labels agree on
128 points and disagree on the last 113. Across the switch the local
$\eta_x$ goes from $+6.281$ to $-6.277$ micrometres. The continued
projector yields a smooth positive branch.

At the last point the continued longitudinal projection has
$\sigma_{\min}=0.01981$ and condition number 3.2144. A ratio of
singular values alone misses the shrinking absolute projection.
Report both in the common coordinate system. The continued dispersion
is the projector column $(P_s)_{r,6}$, which stays defined even when
a graph is numerically delicate. The [separate reconstruction checks](../../validation/reference/coupled_6d/continued_checks.tsv)
give the verdict of explicitly selecting this mode and reconstructing
the entire optics. Use the [record](../history/audit_coupled_6d_2026_12_25.md)
for the scope of that comparison.

Reproduce from the repository root with `julia --project=. validation/twiss_coupled_study.jl`
and `python validation/plot_twiss_coupled.py`. The plot breaks the local
curve at the change of mode. The dotted line is the first disagreeing
sample. The scan tests parameter continuation at one station only.

## Checking the full optics near a small projection

For the assigned modes write the separation as $M=T\bar M T^{-1}$.
The barred transverse block can be poorly scaled when $h$ is small.
At RF strength 0.39 its largest entry in magnitude is about 18,935.
The independent transverse eigensolve is retained. If its normalized
invariance residual exceeds $64\rho_{M1}$, (K9) gives an alternative
basis from the selected full-map eigenvectors,

$$
\bar u_{j,\beta}=(T^{-1} u_j)_{1:4},\qquad
\bar M_\beta\bar u_{j,\beta}=e^{-i\mu_j}\bar u_{j,\beta}.
$$

Apply the same phase convention and the same reconstruction and
symplecticity checks to this basis. Check the physical normalizer using
the original $M$. Reconstructing a reference matrix from $T$, $\bar M$
and $T^{-1}$ introduces extra rounding in the test itself.

Using the separated solve alone and a reconstructed reference gave
[52 failures](../../validation/reference/coupled_6d/before_projection.tsv)
in the 113 explicitly continued cases. With the conditional recovery and
original reference all [113 pass](../../validation/reference/coupled_6d/continued_checks.tsv).
The largest Euclidean difference between the projector and graph
momentum dispersions was $1.16\times10^{-16}$ in the numerical coordinates
of the scan. This measures internal consistency on one modeled ring.
