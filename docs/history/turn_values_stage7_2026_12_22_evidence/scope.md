# Stage 7 review scope

Target the stage 7 diff from d591557f. Check D7 and D16 against T6,
the reference energy and momentum at each collision and at the end
of the turn, the kick for each species, explicit overrides, loss
normalisation, generator commits and recorded data. Revisit the
single-beam and static collision paths. Follow the cross-file calls
in tasks/strongstrong/interface.jl, the solver scale readers,
reference_program.jl, Tasks.jl, the turn plan, buffer, record, segments,
RunArtifact.jl, the public configuration contract and relevant tests.
The coordinator owns the integration, calculations, execution, changes
and verification. Request independent line-by-line readings of the
changed admission and commit, local references and scales, and their
tests. Keep separate the reviewers' source leads and verified results.

Use the targeted neighbour procedure in the audit protocol. Include
the public options and metadata, solver routes, both precisions and
backends, MPI, timing, preservation and the final package gate.
The solver field algorithms themselves, unrelated elements, survey
questions and stage 8 work are outside the changed surface.
