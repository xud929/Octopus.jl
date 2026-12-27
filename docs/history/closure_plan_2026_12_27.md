# Three closure decisions, 2026-12-27

The owner approved this plan at 2edf9fd2. A targeted audit follows each
change. The coordinator owns fixes, reproduction, the checks across modules
and the gate. Three reading units independently check the readers (U1),
the charge algorithm (U2) and the sector derivative (U3). Earlier work and
the detached paper checkout stay intact.

1. Reproduce both failures from the [previous audit](audit_trajectory_2026_12_27.md).
   Review the complete device comparison rules in the migration comparator
   and the corresponding turn-value readers. Check the producer, callers,
   neighbouring paths and archived inputs. Require complete stage and
   beam comparisons, matching finite output series and valid split
   suffixes. Keep all numerical rules.
2. Check the 6D CUDA spectral field and luminosity deposits on indexed and
   gathered sources against the CPU charge law and atomic and sorted
   controls. Adoption requires resolving bias and the 511/512 discontinuity,
   correct clipping, repeatable per-turn coordinates, moments and luminosity
   in Float32 and Float64 within existing accuracy rules, and paired
   whole-window overhead at most 10% over atomics.
3. Compare the shipped and compensated momentum product of the exact
   sector map on the order-four eight-cell ring. Check signed steps,
   offsets, coupling, parameter derivatives and the five larger entry
   errors with independent high-precision references. Require accuracy in
   both precisions, existing 4D and 6D symplecticity limits, no worse
   worst-case derivative accuracy and GPU overhead at most 10%.

The two production decisions are independent. If a complete investigation
demonstrates a limitation, the owner accepts documented diagnostic closure.
Insufficient evidence keeps a row open. No new public option, threshold
change or reference tune. No cluster, multi-GPU or long-term study.
Use one local suite, a private first depot, four Julia threads and a quiet
RTX 4500 Ada for timing. Append dated closures to the frozen TODO archive.
Fast-forward main after checking CI 555 and passing the full CUDA gate
on the final tree, then verify push CI.
