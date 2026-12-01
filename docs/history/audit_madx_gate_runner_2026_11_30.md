# MAD-X final gate: interrupted attached runner

Execution follow-up, 2026-11-30. This adds to the frozen
[integration record](audit_madx_gate_integration_2026_11_30.md); it changes
the final gate authority to gate_02 below. No physics, runtime, parser or
test source changed after checkpoint_02 passed.

## Interruption evidence

gate_01's attached tool session83364 returned exit143 (SIGTERM), leaving its
receipt incomplete. Its last output was295.910311s after the recorded
start, during the identity-contract section. No Test Failed or Error During
Test appeared. All fingerprinted inputs still matched when the interrupted
run was inspected. The original receipt and transcript are preserved;
[interruption.json](audit_madx_translation_2026_11_29_evidence/gate_01/interruption.json)
adds the observed tool status without rewriting them. This is an incomplete
gate, never a software pass or a confirmed physics failure.

The approximately300s lifetime suggests an attached-command execution
limit; that cause is an inference, not an error the tool explicitly
reported. A detached session launches the same full-gate runner and command,
with standard input closed and output retained in files. It allows the
authorized long test to continue independently of an attached tool session.
It changes no tests, bounds, lane, thread count or CUDA requirement.

During investigation, an unrelated Julia service in another project was
observed with compiled-modules=existing and pkgimages=existing. It was not
stopped or modified. The earlier reports' statements about avoiding other
Julia jobs describe this campaign's controlled processes; they cannot
certify all independent sessions on the host. No second campaign test,
launcher, precompile or probe is started while a gate owns the depot.

## Final acceptance authority

The [replacement gate receipt](audit_madx_translation_2026_11_29_evidence/gate_02/receipt.json),
[transcript](audit_madx_translation_2026_11_29_evidence/gate_02/transcript.txt)
and [input fingerprint](audit_madx_translation_2026_11_29_evidence/gate_02/input_fingerprint.json)
supersede the gate_01 pointers in the frozen reports. The
[launcher](audit_madx_translation_2026_11_29_evidence/launch_full_gate.py)
records its PID and command. The original runner still checks successful
CUDA preflight, full Pkg.test exit0, the executed CUDA arm and pass banner,
unchanged input files and unchanged runner. Every observed skip/broken
check remains in its receipt and full transcript.

This note is written before that run. Acceptance requires its completed
passed receipt; an incomplete or failed run leaves final verification owed.
The [source/physics](audit_madx_translation_2026_11_29.md),
[runtime](audit_madx_runtime_2026_11_30.md) and checkpoint records retain
their numerical authority and limitations. No new scientific claim or
performance result is introduced here. No push is authorized or claimed.
