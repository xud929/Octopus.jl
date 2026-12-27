# U2. Coordinate captures, observers and CUDA comparison

I examined whether identical observables establish identical three-turn
trajectories. I read the complete archived `spectral.jl` and `compare.py`
under `docs/history/numerical_2026_12_26_evidence/`, the complete
`validation/api_migration_preservation.jl`, `turn_value_distances.py` and
`api_migration_compare.py` at 0e66dad0, and the related checks at
`validation/turn_value_preservation.py:179–298`. I used the CUDA comparison
rules in `docs/design/api_reference_and_task_interfaces.md:1041–1051,1123–1137`.
This was a CPU replay of saved measurements. The coordinator runs the
CUDA experiments and the suite.

## Checked on the archived runs

The moment hook at `spectral.jl:7–12,63–96` saves all six coordinates
after each collision. The fixture at `api_migration_preservation.jl:273–308`
uses unequal beams, two scale spellings, a scraper on beam 1, three
slices and an observer after the collision on each line. The launch
checks at lines 322–344 alone cannot establish a substitute deposit's
launch shape. The scheduled CUDA pair path recorded nine sequential
pairs per turn even though the solver requested a wavefront.

I verified all 1,160 hashes using the command in the earlier
`README.md:136–139`. Running `PYTHONPATH=validation python3 -B replay.py`
from the repository root with the path to the unit script, Python 3.11,
NumPy and h5py checked 96 coordinate and 96 observer digests. All
2,592 moment values matched the binary reduction replay from
`compare.py:18–47` exactly. On each turn every dead particle matched
a logged identity. Beam 1 had 55, 59 and 75 cumulative losses with
derived scales and 55, 59 and 73 with explicit scales. Beam 2 lost none.
The turn-value draws and fields matched the corresponding baseline.

One example shows why the coordinates matter. For Float64, derived
scales, beam 1, the four repeats gave three distinct coordinate hashes
at turn 1 and four at turn 2, with one moment digest at each turn.
All four luminosity series were identical. These traces are separate
draws from the two API captures. They cannot fill missing intermediate
states in an earlier run.

The two archived CUDA API captures supplied eight spectral artifacts.
All 24 whole-window controls had corresponding numeric leaves and
finite distances. All 32 split controls had moment and luminosity rows
for turns 1 and 2 only, as expected for `append=false` at lines 280 and
513–526. The endpoint floor uses every control. Only whole-window
records contribute to the output floors. Preserve the factor of two
and the exact comparison at zero endpoint floor.

## Leads for a separate reader check

Each injection below uses a fresh temporary copy of the archived
explicit Float32 artifact. Neither defect was present in these eight
archived records. Run the commands from the repository root with the
unit scripts' paths.

### LEAD U2-1 [Moderate, confidence high] validation/api_migration_compare.py:543

Claim: The standalone comparison with device floors can accept a different number of final beam digests.
Mechanism: Lines 543–546 emit only a mismatch tagged `all`. At lines 503–506 the initial test passes on an empty list and the final maximum defaults to zero. The study's extra checks at `turn_value_distances.py:218–225` and `turn_value_preservation.py:213–220` reject the malformed record.
Repro: `PYTHONPATH=validation python3 -B receipt_control.py` drops the second of two final hashes. The standalone verdict changes from `different` without floors to `within_device_floors` with floors.

### LEAD U2-2 [Minor, confidence high] validation/api_migration_compare.py:484

Claim: A missing series in a whole-window control can silently reduce the measured output floor.
Mechanism: A length mismatch returns infinity at lines 462–466 and disappears at lines 484–486. The comparison of the main records cannot see it. The collector checks the phase series at `turn_value_preservation.py:258–283` but leaves moment shapes unchecked.
Repro: `PYTHONPATH=validation python3 -B receipt_control.py` removes all three samples of beam 1's `m100000` from control 6. Both main records remain identical and the comparison reports `exact`. The affected control floor falls from 3.1741556133719e-13 to 8.286723053357783e-14.
