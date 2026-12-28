# Beam swap ownership

The independent reviewer read the initial working diff, the admission
and hook paths and the coordinator's unfixed log. No Julia process
was launched by the reviewer.

* **U3-1.** In the initial `test/suite/task_selection.jl` 527–530,
  `AtTurns([1])` missed a one-turn run starting at zero, and the previous
  copy had already made the arrays equal. The warning explicitly named
  the inactive hook. Change the first destination value and select turn
  zero to make the test depend on the action.
* **U3-2.** In `src/tasks/BeamObservers.jl` 1018 and 1157 the proposed
  wording implied destination protection on standalone calls.
  `apply_action!(BeamSwapAction(() -> r), TrackingContext(), r)` has no
  enclosing execution. Direct callers must manage their destination.
  The source reservation concerns the provider's return and the copy.

Both task types use the same identity table and lock at
`src/tasks/Tasks.jl` 1528–1599, `src/tasks/strongstrong/interface.jl`
4287–4322 and `src/lattice/Lattice.jl` 187–207. Admission tests for a
conflict before insertion and release checks the token. The reservation
covers recipe preparation and coordinate reads. Ramp reset and recording
use only the destination and the prepared entry. The second gate in
`task_selection.jl` 474–525 stops the first read of the sixth array.
Artifact and ramp siblings are at `artifact_observers.jl` 6159–6181
and `reference_preparation.jl` 2996–3049. GPU completion, failure paths
and the corrected schedule remain for the coordinator to test.
