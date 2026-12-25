# Label order review

The independent reader inspected the changed hunks in the initial five
analysis files and `src/contracts/analysis_effectiveness.jl` against
`9a5441b6`. They traced cluster selection, projection, covariance and
Edwards–Teng extraction. They used Python and NumPy for the rotation
examples. Julia confirmation and changes were the coordinator's work.
Locations below refer to the draft before the fixes. For the full tests
and dispositions see the [audit](../audit_coupled_6d_2026_12_25.md).

### LEAD L-1 [Major, high] src/analysis/twiss_dispersion_analysis.jl:1370

The draft passed target tunes only for the new global rule. The default
could still exchange emittances after separation. Use the study's pair
rotations with W = Q12(0.5) Q13(−0.8) Q23(1.4) at phases 0.37, 0.81,
1.27. The physical x-areas of 0.33576 and 0.29041 become 0.39425 and
0.60575 in the separated frame. Compare the physical and dispersion
tune vectors. A second witness uses angles 0.9, −0.2, 1.1, the global
rule and a longitudinal phase of 1.27. In this case form 2 has the
larger weight.

### LEAD L-2 [Major, high] src/analysis/dispersion_routes.jl:1811

The draft ranked any three returned vectors. A forced resolution of
the x–z repeated pair of phases 0.73, 1.41, 0.73 could supply an
arbitrary basis. Check `resolution_chord=Inf`, `2.0` and an explicit
singleton partition. The caller's choice can also fail inside the
Schur projector before ranking.

### LEAD L-3 [Moderate, high] src/analysis/dispersion_routes.jl:1827

The old group-area winner can differ from the per-mode area winner.
For angles 0.1, −0.5, 0.7 and an explicit union of the first two
pairs, the z-areas are 0.22985, 0.31963, 0.45053. The group-first
candidate is 2 while the largest single area belongs to 3. Test the
resolved group and document the change.

The six-permutation enumeration and eligibility rules looked sound.
No source edits or Julia executions were assigned to this review.
