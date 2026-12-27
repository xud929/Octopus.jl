## U2 follow-up, trajectory and timing instrumentation

I read every line of `route.jl` and `trajectory.jl` in the new evidence
directory and traced calls through `src/tasks/strongstrong/spectral_cuda.jl:630–681,797–983`.
I also read `integer.jl:1–85` and the previous `probe.jl:69–149` for
scratch ownership. This review was by source inspection. The coordinator
checks numerical outputs and runtime receipts.

The two field directions each launch two deposits per pair, once per
longitudinal plane. The separate midpoint overlap computes luminosity
from two more deposits, one per beam, followed by a dot product. For
three turns of nine populated pairs, the expected counts in the four
slots are 54, 54, 27 and 27. Compare the source call sites at lines
803–806, 825–830, 890–895 and 949–976 with `route.jl:55–98` and the
`window` and `warm` rows. The dispatch at lines 18–52 changes only
the field slots in the field-only control. Comparing that control
with the all-fixed run separates changes to luminosity from changes
to the tracked coordinates.

The small study saves each split file before reopening it and hashes
the two beams at the end of each window against their observer inputs
(`trajectory.jl:33–79`). Its four whole and two split runs per case
and arm measure direct repeatability. They do not by themselves
implement the migration comparison's seven-control rule. Check all
six coordinate arrays, logged particle identities, source IDs,
finite luminosities and replayed observer rows in the saved data.

The timing loop (`trajectory.jl:81–150`) includes three complete
turns and synchronization after identical state restores. It cycles
through all six orders twice and checks all four deposit counts for
each measurement. The measurement includes the instrumented dispatch,
scratch lookup and original mesh clears. It excludes fixture setup,
restoration, compilation warm-up and the final host copies. The
quiet fixture (`validation/api_migration_preservation.jl:273–280,548–550`)
omits the scraper, observer and artifact. It provides final coordinate
digests and proves the luminosity deposits ran. Per-turn coordinate
and luminosity comparisons belong to the smaller runs.

I found no additional lead in the inspected call routing. I did not
evaluate another stream, GPU, rank layout or mixed precision.
