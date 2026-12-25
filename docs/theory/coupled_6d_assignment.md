# Signed-area assignment of three resolved modes

**Main result.** The best assignment of three planes can require a cyclic
exchange even when every two-plane exchange lowers the score. A weighting
that depends on the tune gaps can change the labels while the eigenplanes
stay fixed. These two effects have different experimental controls below.

The conventions are those of [coupled Twiss and dispersion](twiss_dispersion.md),
equations (E3), (K12) and (F8). The
[reproduction record](../history/audit_coupled_6d_2026_12_25.md)
links the scripts, inputs and tables.

## What the map determines

Work at one observation point in canonical pairs $(x,p_x,y,p_y,z,p_z)$.
Let $S=I_3\otimes J$ with $J_{12}=1$, $J_{21}=-1$ and zero diagonal.
For three isolated elliptic modes choose the orientations
$u_j^\dagger S u_j=-2i$ and write
$U_j=[\Re u_j,-\Im u_j]$. Let $U_{ij}$ be the two rows of $U_j$
in physical plane $i$. Then

$$
K_{ij}=\det U_{ij}
=-\Im(\bar u_{2i-1,j}u_{2i,j}),\qquad
P_j=-\Im(u_j u_j^\dagger) S .
$$

In code the entry is `signed_areas[j,i]`. A rephasing right-multiplies
$U_{ij}$ by a rotation of determinant one. A canonical change within a
physical pair also has determinant one. Since $B^TJB=(\det B)J$ for a
two by two block, the diagonal blocks of $U^TSU=S$ and $USU^T=S$ give
unit column and row sums of $K$. A negative entry is allowed. In
particular $K_{3j}=(P_j)_{55}=h_j$ can exceed one.

## What the labels impose

A permutation $p$ maps physical planes to **input rows**, in the order
of resolved modes traversing the clusters. This reference order is local
to the map. Its identity, swaps and three-cycles have three, one and zero
fixed points, respectively. It does not track a physical mode across a scan.

The sequential convention takes the maximum signed z-area, then the
larger remaining x-area. Global selection maximizes

$$
S(p)=\sum_i K_{i,p(i)},\qquad
\Delta S=S(p_1)-S(p_2)
$$

over all six permutations in descending score order. If the caller
identifies the longitudinal plane, only the two compatible permutations
compete. For remaining modes $a,b$ their score difference is
$K_{xa}-K_{xb}+K_{yb}-K_{ya}$. Because their z-areas can differ, this
can disagree with comparing just the two x-areas. Matching the separated
eigenvalues back to the assigned phases keeps the same labels on Twiss
rows, projectors and emittances.

Use the reported tolerance $64\epsilon\max(1,\kappa_{\rm frame})$
with the largest cluster frame condition. A competing assignment within
tolerance that changes $p(3)$ makes the longitudinal choice ambiguous.
An exchange of the two other rows at the winning $p(3)$ is a transverse
tie. These are comparisons of computed scores. Neither a small residual
nor a large margin establishes the physical identity of a mode.
[Degeneracy](coupled_6d_degeneracy.md) and
[continuation](coupled_6d_continuation.md) address the additional questions.

## Why the weighted comparison changes

Let $Z=M+M^{-1}$ and $t_j=2\cos\mu_j$. On the real two-plane of
mode $j$, $Z$ acts as $t_j I_2$. Its diagonal blocks are
$b_i I_2$ with $b_i=\mathrm{tr} M_{ii}$, and the two cross blocks
$Z_{ab},Z_{ba}$ are adjugates. For simple distinct traces the spectral
projector is $(Z-t_k I)(Z-t_l I)/[(t_j-t_k)(t_j-t_l)]$. Taking its
$i$th diagonal block and using the trace and trace-square identities
for $Z$ gives, with $a,b$ the other physical planes,

$$
C_{ij}=(b_a-t_j)(b_b-t_j)-\det Z_{ab}
=K_{ij}(t_j-t_k)(t_j-t_l).
$$

For example the constant term follows from
$\sum_{k<l}t_k t_l=\sum_{a<b}(b_a b_b-\det Z_{ab})$.
The [Glukhov sorting routine](https://github.com/glukhovsergei/Parameterization/blob/7083d4c5c81d1d18e41715fa16a570bfa2e1d4e0/Parameterization_v1.py#L191-L248)
uses $\sum_i |C_{i,p(i)}|$. Normalizing by each signed column sum
before taking absolute values gives $\sum_i |K_{i,p(i)}|$. The
comparison script computes the cofactors from $Z$ and independently
checks their relation to the signed areas with Frobenius tolerance
$10^{-11}$. At coincident traces the denominator vanishes.

## Numerical controls

Run `julia --project=. validation/twiss_coupled_study.jl` and read
[assignments.tsv](../../validation/reference/coupled_6d/assignments.tsv).
The manufacturing map is $W\,\mathrm{diag}(R_{\mu_j})W^{-1}$,
$R_\mu=\exp(\mu J)$. For the first two cases the phases are
$(0.37,0.81,1.27)$ radians per turn.

* **Cycle.** Rotate the three pairs about $(1,1,1)/\sqrt3$ by 1.12 rad.
  The identity scores 1.167336. Each swap scores 1.000000 and the cycle
  312 scores 1.502854. A search restricted to improving swaps stops early.
* **Negative areas.** A symplectic squeeze of the first two pairs with
  diagonal blocks $\cosh(0.8)I_2$ and off-diagonal blocks
  $\sinh(0.8)\,\mathrm{diag}(1,-1)$ has minimum area −0.788732.
  For permutation 213 the signed and absolute scores are −0.577464 and
  2.577464. Both conventions still choose 123 on this example.
* **Fixed eigenplanes.** Write $Q_{ij}(a)$ for a rotation with
  off-diagonal entries $(-\sin a,\sin a)$ on pair indices $i,j$.
  Fix $W=Q_{12}(1.1) Q_{13}(-0.7) Q_{23}(0.8)$ and vary only the middle
  phase from 0.45 to 1.18 at 31 evenly spaced settings. Sequential,
  signed and normalized absolute labels stay 321. Weighted absolute
  changes from 321 to 312 between the samples 1.107 and 1.131333.
  This brackets the switch, without locating the tie itself.
