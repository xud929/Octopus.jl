# U3. CUDA moments and source coordinates

The independent reviewer read the stage 8 preservation and comparison
scripts, their active Julia and Python consumers, the spectral CUDA
implementation and the moment observer's reduction and recording paths.
The reviewer ran Python 3.11 on the existing stage 0, 7 and 8 archives
at ae4ecf99. The coordinator independently ran the replay in
`compare.py` and the additional GPU controls in `spectral.jl`.

### LEAD U3-1 [Moderate, confidence high] src/tasks/strongstrong/spectral_cuda.jl:537

Both gathers and indexed source slices deposit with atomic additions
(lines 524–585, 630–680 and 949–975). Changes to the resulting fields
can move the coordinates seen by the fixed-order observer.
`src/tasks/BeamObservers.jl` 1546–1597, 1606–1619 and 1651–1698 give the
reduction. Reconstruct all 27 order-one and order-two moments from
the archived final arrays using `compare.py`. Live slots contribute
Float64 coordinates, dead slots zeros. Reduce by shared-memory strides
128 through 1, then accumulate the five partials in block order, divide
by the number live, center and repeat for products.

All 27 columns on each side of the eleven historical CUDA exceptions
matched exactly at the final turn. For the stage 8 explicit Float32
case, both first-beam records had 952 survivors. Of these, 27 x
and 51 y coordinates changed. The final m101000 difference was
8.787283973624091e-16 against 7.183648706227789e-16. The stage 7
m100010 difference was 3.1202205617565865e-16 against
1.8763547962960146e-16. Both peaks were at absolute turn 2.
Replaying with math.fsum left the first unchanged and gave
3.1202195029654024e-16 for the second. The archives cannot identify
the first deposit that differs.

### LEAD U3-2 [Moderate, confidence high] validation/api_migration_preservation.jl:493

Only the main run's initial and final coordinates are stored. Two
historical peaks occurred at turn 1. Stage 7 baseline against stage 8
repeat, explicit Float64 beam 2 m100000, peaked at 4.129285617864714e-21
against 2.329340604949326e-21, with a final difference of
6.352747104407253e-22. Stage 0 explicit Float32 beam 1 m110000 peaked
at 8.036965322733542e-16 against 7.6314243358132e-16, with a final
difference of 5.878499379114429e-16. Compare the peak and final columns
in `moments.tsv`. Record each turn in fresh diagnostic runs.

The reviewer checked the initial digests, survivor masks, configuration
and eleven bounds. The original CUDA endpoint rule uses all seven
controls. Output floors use whole windows 2, 4 and 6. A recorded
128-thread tracking launch does not set the separate 256-thread
observer and deposit kernels. No independent Julia or GPU run was made.
