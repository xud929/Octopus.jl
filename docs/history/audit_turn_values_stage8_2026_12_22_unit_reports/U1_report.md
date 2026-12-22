# U1. Turn records, sharing and machine snapshots

Independent static review of b0d11cf0 and the [review patch](../turn_values_stage8_2026_12_22_evidence/review.patch.gz)
over 1b326b20. I read src/tasks/turn_record.jl in full, the
turn-value schema, preparation, append, flush and reader in
src/tasks/RunArtifact.jl, and the table codec at src/lattice/toml.jl
628–709 and 986–1151. I compared the receipts and keys with
src/knobs/turn_noise.jl, turn_values.jl and src/tasks/turn_plan.jl.
The coordinator's audit records the Julia reproductions.

### LEAD U1-1 [Moderate, confidence med] src/tasks/turn_record.jl:232

Claim: At baseline a differently delayed view could escape the two-seed refusal.

Mechanism: The owner lookup compared the full view, then the next comparison skipped identical base sources. Public reachability depends on paired recompilation.

Repro: Use the two rows in “Spectral admission checks the result before warning and keeps valid provenance” at 1b326b20. They have distinct digests and the check returns normally. The patch checks seeds by base identity before warning.

### LEAD U1-2 [Minor, confidence high] src/tasks/RunArtifact.jl:2844

Claim: At baseline the validator admitted impossible bands, frequency scales and empty labels.

Mechanism: The three fields only had to be present.

Repro: Merge `(band=(-1.,.5),spectrum="",f_rev=-1.)` into the previous positive-band record of the same test. Pass the result to Octopus._ra_tv_source. Expect acceptance at baseline.

### LEAD U1-3 [Moderate, confidence high] src/lattice/toml.jl:1079

Claim: The intermediate writer cannot serialize an offline spectral table.

Mechanism: _TomlTable stores ordered pairs and has no indexed assignment method.

Repro: On the review patch pass a 128-turn pink offline table starting at zero to _toml_expression_tree. Expect a setindex! error.

### LEAD U1-4 [Minor, confidence high] src/tasks/RunArtifact.jl:2803

Claim: Impossible delay and joint preset metadata can still pass producer validation.

Mechanism: Only generator delays are checked. A matrix can claim a scalar preset. The marker separately protects edits after a normal write.

Repro: In “Spectral cache and admission distinguish shape and storage” try the two foreign descriptors with delay −1 and two outputs under the flat preset. Expect two acceptances on the patch.

## Other checks

_turn_layout assigns IDs by identity and records every channel once
per shared view. The overlap paths intersect lanes and separate DC from
positive-bin draws. The decoder verifies sidecar data, restores original
precision and reshapes in column order. The structural key for reused
machine sources includes DC status. Prior slots pass the same reader
before append. I did not run CPU, GPU, MPI or file round trips.
