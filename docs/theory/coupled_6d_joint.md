# Joint ambiguity of momentum dispersion, crab dispersion and longitudinal area

**Main result.** A definite repeated pair determines an affine image of
one unit sphere in three real dimensions. Every point gives nine numbers
$(\eta,h\zeta,h)$ from the **same** plane. The graph is defined on the
part with $h\ne0$. Optimizing the nine coordinates separately can produce
a combination that no invariant plane realizes.

For conventions and the momentum marginal see [equations (D8), (D12)
and (N10)–(N14)](twiss_dispersion.md). For numerical evidence see the
[study record](../history/audit_coupled_6d_2026_12_25.md). This derivation
and its calculation are research material. The public ambiguity API
continues to expose the momentum marginal.

## One selector for all components

Let $U$ be a $6\times2$ complex basis of the repeated oriented eigenspace,
$U^\dagger S U=-2iI$ and $U^TSU=0$. The group must be semisimple and
definite. A unit vector $c\in\mathbb C^2$ chooses a plane, with
$u=Uc$. Overall phase has no effect. Define the real linear map on
Hermitian matrices

$$
P(C)=-\Im(U C U^\dagger)S,\qquad
L(C)=\big(P(C)_{r,6},P(C)_{r,5},P(C)_{5,5}\big),
\quad r=1{:}4 .
$$

For $C=cc^\dagger$, writing $A=[\Re u,-\Im u]$ gives
$P=A(A^TSA)^{-1}A^TS$. In particular $P$ is idempotent and commutes with
the map. Its longitudinal diagonal block is $hI_2$ because the
corresponding two by two block $B$ of $A$ satisfies $BJB^T=hJ$.
For invertible $B$, the graph is $D=A_r B^{-1}$ and
$P_{r,5:6}=hD=[h\zeta,\eta]$. The projector remains meaningful even
when the graph is singular.

Take the Pauli matrices in the order

$$
\sigma_1=\begin{pmatrix}0&1\\1&0\end{pmatrix},\quad
\sigma_2=\begin{pmatrix}0&-i\\i&0\end{pmatrix},\quad
\sigma_3=\begin{pmatrix}1&0\\0&-1\end{pmatrix}.
$$

A trace-one Hermitian $C$ has the expansion
$C=(I+\sum_j n_j\sigma_j)/2$. Its eigenvalues are
$(1\pm\|n\|)/2$, so the rank-one projectors correspond exactly to
$\|n\|=1$. Conversely a normalized eigenvector of $C$ at eigenvalue one
recovers a selector. Thus the complete joint set is

$$
\boxed{v=b+Fn,\quad b=L(I/2),\quad F_{\cdot j}=L(\sigma_j/2),
       \quad n^Tn=1.}
$$

A unitary change $U\mapsto UV$ conjugates the selector by $V^\dagger$.
Conjugation acts orthogonally on traceless Hermitian matrices under
$\mathrm{tr}(AB)/2$. Hence $b$, $FF^T$ and the joint set are basis
invariant. The first four rows give $b_\eta$ and
$F_\eta F_\eta^T=\mathcal A_\eta$ of (N11).

## Membership, support and reachable boundaries

For a putative $v$ let $n_0=F^+(v-b)$. Require $Fn_0=v-b$.
At rank three also require $\|n_0\|=1$. At lower rank $\|n_0\|\le1$
suffices because one can add a null vector of the missing length.
At rank three the midpoint fails the test. The same argument works for
any linear projection of the joint vector, with the corresponding rows
of $b,F$.

For direction $d$ the endpoints are $d^Tb\pm\|F^Td\|$. If $F^Td\ne0$
the maximizing and minimizing selectors are uniquely
$\pm F^Td/\|F^Td\|$. Each endpoint is attained by a regular plane exactly
when its selector gives $h=b_9+F_{9,:}n\ne0$. A zero support width makes
every selector extremal. If the other eight components are specified,
write their solution as $n=n_0+Nw$, with orthonormal kernel basis $N$ and
$\|w\|^2=1-\|n_0\|^2$. The remaining area varies as
$b_9+F_{9,:}n_0+F_{9,:}Nw$. A one-dimensional kernel permits only the
two endpoints, while a higher-dimensional kernel fills the interval.
This gives an explicit test for a regular lift of a marginal value.

The singular locus on the sphere is a plane section, possibly tangent,
empty or the entire sphere. For a two-mode group a selector orthogonal
to $U^\dagger e_z$ always exists, so at least one singular member occurs.
If $h$ is not identically zero, regular selectors are dense. A singular
endpoint may therefore belong only to the closure of the regular set.

## Numerical check and singular limit

Run `julia --project=. validation/twiss_coupled_study.jl`. In
[joint.tsv](../../validation/reference/coupled_6d/joint.tsv) each row
uses 128 complex unit vectors and independent random unitary basis
changes (Mersenne Twister, seed 20261225). The three normalizers are the
identity, a 0.4 rad y–z rotation, and that rotation followed by the
canonical transformation (D3) with
$\zeta=(0.2,0.1,0,0)$ and $\eta=(0,0.3,0.1,0)$.
The repeated x–z phase is 0.73 and the spectator phase 1.41 rad/turn.

| Case | Rank of $F$ | Rank of $F_\eta$ | Range of $h$ | Largest residual |
|---|---:|---:|---:|---:|
| Identity | 3 | 2 | 0 to 1 | $1.38\,10^{-15}$ |
| Rotation | 3 | 3 | 0 to 0.848353 | $1.81\,10^{-15}$ |
| Canonical coupling | 3 | 3 | −0.003554 to 0.861006 | $1.28\,10^{-13}$ |

The residual takes the largest norm across the real-plane construction,
commutation, basis changes, affine readout, comparison with the graph
and support endpoints computed by Hermitian polarization. The acceptance
limit is $10^{-11}$ in normalized coordinates. Division requires both
$|h|$ and $\sigma_{\min}(B)$ above $\sqrt{\epsilon_{64}}$ in this
experiment. This scale is specific to these normalized fixtures.

With the identity basis and $c=(\sqrt{1-t^2},t)$,
$h=t^2$, $\eta_{p_x}=h\zeta_x=t\sqrt{1-t^2}$ and
$\zeta_x=\sqrt{1-t^2}/t$ for $t>0$. At $t=10^{-3}$ the slope is
999.9995. The [limit sweep](../../validation/reference/coupled_6d/limits.tsv)
withholds it at $10^{-4},10^{-6},0$ while the joint vector stays finite.
For a split unresolved group this sphere bounds possible orientations.
Its mixed planes need not be invariant under the split map.
