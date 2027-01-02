# TODO reassessment after the first two closures

Revision `40e14401`, January 2, 2027, at 07:35 UTC. It follows the
[opening assessment](todo_assessment_2027_01_01.md) and keeps its
baseline, limits and approved terms.

| ID and origin | What changed | Priority | Decision |
|---|---|---|---|
| 63, opening | Meshes 64, 128 and 256 give the same growth within 0.06e-6 per turn for the electron and 0.01e-6 for the proton, two seeds. PIC and the soft Gaussian still differ. | P1 | Continue with 6000 turns at 10 million particles |
| 70.1, opening | Two host costs found. A candidate takes the Float32 turn from 85.3 to 60.8 ms. | P2 | Next coordinator |
| OCT-DUAL-REFERENCE-CHAIN, opening | Closed in `d8c79fe5`. A later review found a wrong derivative accepted by its agreement rule. | P1 until repaired | Attended session, before any push |
| OCT-DUAL-BEAM, opening | Closed in `40e14401` | | Done |
| OCT-COORDINATE-RECORD, discovery | A failed coordinate write makes the next good record read as garbage. It needs a conversion failure, and no example or study writes such records. | P2 | Next campaign, first among the discoveries |
| OCT-DUAL-OBSERVERS, OCT-DUAL-STRONG-STRONG, discovery | Derivatives stop in a bare error after particles moved | P2 | Later |
| OCT-DUAL-REFERENCE-INPUT, OCT-DUAL-EMPTY, OCT-COMPLEX-CAVITY, OCT-CHAIN-RESIDUE, OCT-CHAIN-ALLOCATION, discovery | Bare errors, one false refusal and an allocation beyond 32 cavities, all loud or small | P3 | Later. The rule replacement may settle OCT-CHAIN-RESIDUE |

The agreement rule is an in-scope regression, so it is repaired now under
the [discovery rules](../guides/todo_prioritization.md#handle-discoveries).
Before the campaign such a line stopped in an error.

Sessions used are three of six, automatic launches two of five, and one
test launch. The other open rows keep their ranks.
