# TODO assessment at the start of the January 1 Claude Code campaign

Opening revision `a0b4c307`, 54 open rows. The
[approved terms](#approved-terms) are kept here because the handoff is
replaced at every transfer. The [priority guide](../guides/todo_prioritization.md)
sets the classes. Ratings come from the cited records and stored data.
Nothing was rerun before approval, so a row marked “old” needs its
number replayed before it can be relied on.

**Objective.** Decide whether the late emittance growth of the PIC
strong–strong runs comes from the mesh (63). It is the only row whose
answer can change what a published long run means.

## Why 63 is first

The [harness](../../validation/slice_interpolation_emittance_growth.jl)
has linear maps and no radiation. Its growth splits as a + b/N. The
part a does not fall with particles or with a later window
([section 11.2](../theory/slice_longitudinal_interpolation.md)). The
stored per-run files also give the proton, which that section did not
fit. Its late slope at mesh 64 is 1.75e-6 per turn at one million
particles and nearly flat from 100 thousand.

| Vertical slope per turn | PIC, mesh 64 | PIC, mesh 128 | Soft Gaussian |
|---|---:|---:|---:|
| Electron | 1.2e-6 (a, from turn 300) | 4.6e-6 (1M) | 1.06e-6 (1M) |
| Proton | 1.75e-6 (1M, from turn 300) | 1.24e-6 (1M) | 0.64e-6 (1M) |

The last two columns are the [Float32 study](float32_solver_on_float64_beams_2026_12_24.md)
with windows from turn 200 of 2000. The columns differ in window,
length and cache, so they suggest a real electron floor and a mesh
part in the proton without showing either.

The strongest alternative is 70.1. About half of an 88 ms Float32 PIC
turn lies outside traced device work. It changes speed and leaves the
result alone. The flat W regression (47) is measured at 11.05% on the
isolated lens, under 1% fused, and five repairs failed. The Float32
composite (59) is refused by name, only when a line stores its own
`numeric_type`.

Tie-break inside a class: work that unblocks other rows, then the
strength of the evidence, then age.

## Every open row

| ID and origin | Impact and confidence | Priority | Dependency or hold | Next outcome and estimate | Rank and decision |
|---|---|---|---|---|---|
| 63, opening | Growth floor of unknown origin in every long PIC run, 64 stored runs | P1 | GPU | Control, grid scan, verdict, 5–7.5 h | 1, select |
| 70.1, opening | Half the Float32 PIC turn is off the device, measured twice | P2 | GPU, 63 first | Account for the turn on both beams, 2–3 h | 2, select |
| OCT-DUAL-BEAM, opening | Derivatives fail through a referenced beam, reproduced | P2 | None | Preserve or refuse early, 1 h | 3, select |
| OCT-DUAL-REFERENCE-CHAIN, opening | Derivatives fail across two cavities, reproduced | P2 | None | Preserve or refuse early, 1 h | 4, select |
| 70.2, opening | Float32 py and pz error grows with the mesh, measured | P2 | GPU, mesh verdict of 63 | Centred transform against Float64 | 5, next |
| 47, opening | 11.05% on the isolated flat lens, measured | P2 | GPU | A layout that keeps the round inputs | 6, later |
| 50.6, opening | Contract failures with no named class, old | P2 | GPU | Replay and trace each | 7, later |
| 66, opening | An unproved LAPACK bound under the dispersion verdicts | P2 | None | Higher-precision SVD on the census | 8, later |
| 76, opening | MPI with more ranks than slices is slow, measured | P2 | Cluster, FFTW reproducibility | Recount all-sums | 9, later |
| 58.3, opening | 3 ms host delay on one slice, not reproduced lately | P2 | GPU, quiet host | Catch one occurrence | 10, later |
| 59, opening | A typed composite is refused on CUDA, remedy exists | P2 | GPU | Refusal naming the task route | 11, later |
| 61, opening | No helper converts a built beam | P2 | None | Converter with rebuilt control | 12, later |
| 72, opening | Strong-beam analysis needs a tracked beam | P2 | None | Explicit factors | 13, later |
| OCT-PARTICLE-TUNE-METHOD, opening | A refused map keeps its stream claim, reproduced | P2 | None | Refuse before the claim | 14, later |
| 82.3, opening | No guidance on nst against the exact body | P2 | None | Accuracy and cost table | 15, later |
| 80, opening | CPU threads idle at 64, old | P2 | Quiet host | In-process concurrency | 16, later |
| 50.5, opening | MPI launch weight is a product, unmeasured | P2 | Cluster | Load measurement | 17, later |
| 62, opening | SAD body shortening, 3.7e-8 at beam amplitude | P2 | None | Compare with BBSCL | 18, later |
| OCT-GRAPH, opening | Knowledge graph beyond the pilot, owner accepted | P2 | Exceeds this budget | Own campaign | 19, later |
| 77, opening | No live text, unbounded memory image | P2 | None | Mirror and cap | 20, later |
| 79, opening | Misleading keywords could pass the checks | P2 | None | Per-kind cross-check | 21, later |
| 49, opening | Cancellations inside declared bounds | P2 | Protected title, decisions 56.2–56.7 | Owner's choice | Hold |
| 52, opening | Step rounding inside guards | P2 | Protected title | Manual review | Hold |
| 53, opening | Curved frame change beyond the exact bound | P2 | Protected title, decision 56.5 | 58.1, then owner's choice | Hold |
| 54, opening | Patch offsets beyond the exact bound | P2 | Protected title | Manual review | Hold |
| 55, opening | Skew kick beyond the exact bound | P2 | Protected title | Manual review | Hold |
| OCT-SUITE-BINDINGS, opening | Layout check misses typed bindings across files | P3 | None | Name checks | Later |
| OCT-CLIENTS, opening | Worker interface untried in Claude Code | P3 | Second JSON worker | Bounded trial | Later |
| OCT-RBEND-CHORD, opening | Chord at the smallest Float64 angle | P3 | None | Both signs | Later |
| OCT-RADIATION-EXCITATION-RANGE, opening | Excitation vanishes near 2^-540 | P3 | None | Factor first | Later |
| OCT-RADIATION-PLACEMENT-HINT, opening | A correct refusal advises from the wrong beta | P3 | None | Effective beta | Later |
| OCT-FRAME-PRECISION, opening | BigFloat frame on a Float64 magnet admitted | P3 | None | Wrapper type | Later |
| 50.7, opening | Fused z differs inside its envelope | P3 | GPU | Replay two builds | Later |
| 51.1, opening | h1 and h2 maps unmeasured separately | P3 | None | Matched faces | Later |
| 51.2, opening | 3.2e-8 between two dipole spellings | P3 | None | Explain | Later |
| 51.6, opening | Patch readings at 20–100 passes | P3 | 54 | Explain | Later |
| 57.1, opening | Tilted marker residual | P3 | None | Exact identity | Later |
| 57.2, opening | Zero-field wrap moves x | P3 | None | Explain | Later |
| 58.1, opening | Guard loose by about 1900 | P3 | Informs 53 | Both precisions | Later |
| 58.6, opening | Spurious girder pitch of 2.8e-17 | P3 | None | Classification | Later |
| 58.7, opening | CUDA census not repeated | P3 | GPU | Repeat scans | Later |
| 60.1, opening | 24 B spill despite a speedup | P3 | GPU | Timing | Later |
| 60.2, opening | Stale design after a live redefinition | P3 | None | Trace the counter | Later |
| 68.5, opening | Lock checks skip without namespaces | P3 | Host policy | Visible skip | Later |
| 71.7, opening | Last-bit static and live differences | P3 | None | Explain | Later |
| 78, opening | Sentinel defaults unaudited | P3 | None | Schema audit | Later |
| OCT-LOOP and its seven children, opening | Campaign tooling | P2 | Separate plan under **Start the handoff** | That plan's order | Hold, 8 rows |

The five protected titles were counted as eligible P2 in the startup
interview. The queue refuses them without manual review, so they are
holds. The selection is unaffected. The [nine pending decisions](../decisions.md)
and [ten deferred items](../deferred.md) keep their own conditions.

## Approved terms

The owner answered in three replies on January 1, 2027. The first asked
for automatic successor sessions. The second set the delivery rule.

- **Decision rule for 63, fixed before the runs.** Fit a + b/N from
  turn 300 for both beams. The floor is a mesh effect only if a moves
  steadily with cell size by more than three combined standard errors.
  It is independent of the mesh only if every mesh agrees with the soft
  Gaussian within three. Otherwise the row stays open. Guidance may be
  documented. A change of solver defaults waits for the owner.
- **Sessions.** One automatic launch per verified transfer, in auto
  mode without a permission bypass. No relaunch after an uncertain one.
- **Delivery.** Three to five substantive local commits trigger a push
  by the attended session, after a passing full CUDA gate on that exact
  tree and against an unchanged upstream. There is no limit on the
  number of pushes. Work continues during CI, which is watched through
  the join. A red run is repaired before the next push. The job logs
  need a login, so CI is recorded as job results with the logs not
  inspected.
- **Subagents.** Added by the owner during the run. Any coordinator may
  fan out its own subagents for as long as the work needs them. Each
  works in its own clone and one coordinator integrates.
- **Work.** One writer, two read-only reviewers per row, one GPU
  workload and one suite at a time, one retry per task, a stop after two
  consecutive attempts without progress. Numerical tolerances stay.

## Limits at the start

| Quantity | Value |
|---|---|
| Start and expiry | 1798855245, 1798941645 |
| Reserve | 5 h |
| Engineering targets | P0 and P1 first, P2 up to 5 h once P1 is done, P3 5% |
| Coordinator sessions | 1 of 6 used |
| Automatic launches | 0 of 5 used, plus one test launch |
| Deliveries | No count limit, one passing gate each |

## Corrections during the run

The opening table suggested a mesh part in the proton's growth. That was
wrong. The stored runs at mesh 64 show its rate falling at every particle
count, at one million from 8.6e-6 per turn over turns 1 to 100 to 0.7e-6
over turns 1200 to 1500. The 1.75e-6 is the mean of a relaxation that
1500 turns do not outlast. The electron is flat from turn 300. Runs of
6000 turns were added. The decision rule is unchanged, and its result
will be reported beside the slopes per window.

The two columns from the Float32 study used a script that subtracted the
centroid twice. The effect on a slope is below 1e-9 per turn.
