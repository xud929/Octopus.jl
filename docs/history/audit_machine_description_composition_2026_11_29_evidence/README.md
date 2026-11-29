# Machine-description composition execution evidence

This directory is indexed wholesale by `docs/README.md`. The adjacent
[scoped audit](../audit_machine_description_composition_2026_11_29.md) owns
the conclusions and their limits. Unit reading reports/probes are archived
separately under `../audit_machine_description_composition_2026_11_29_unit_reports/`.

- `baseline_*` and `final_*`: original fixed-point measurements driven by
  `profiling/benchmark_machine_description.jl`. Configuration, unchanged
  driver hashes, coordinate digests and exact luminosities accompany the
  raw repeats. Printed GiB summaries are rounded.
- `matched_pic_*`: follow-up old/new/new/old source controls with 21 repeats
  per process, prompted by the seven-repeat PIC median difference. The
  output-only Julia instrument retains exact timings and allocated bytes
  after the unchanged timed region. The baseline source came from
  `git archive f20331a4509a01cdb7d0bb17d4e72eb254222d10 src profiling Project.toml Manifest.toml`.
- `runtime_parity_*`: final interleaved tuple/control/Lattice/Machine routes
  using the existing parity driver, 2000 particles, two turns, three runs
  per route, four threads on CPUs0–3. Exact route allocation counts are
  reported, including nonzero bookkeeping differences.
- `targeted_suite_4.log`: the final package checkpoint for structural core
  plus machine composition, 192 feature assertions and an explicit CUDA
  skip. The `only=` banner names the three excluded area files. Earlier
  checkpoint logs preserve intermediate failures and harness corrections;
  they are not additional final-tree passes.
- `legacy_targeted_1.log`, `legacy_followup.log`: 50 original machine and
  neighbour testsets, then 15 affected neighbours after audit fixes.
- `metadata_backend_2.log`: corrected metadata/effectiveness harness and
  backend-consistency script. CPU checks pass; the public contract's overall
  status is skipped because CUDA is unavailable. The earlier harness
  incorrectly demanded an overall pass and its failure is retained.
- `*_red.log`: negative controls. Audit probe aggregators intentionally catch
  individual failures to keep collecting leads; their exit0 never means
  green. The matching current positive assertions are in the feature suite.
- `example_script.log`, `weak_strong_script.log`,
  `example_outputs_receipt.json`: recorded CPU example settings/results and
  independently checked committed standalone/bundle output equivalence.
- `device_probe.json`, `hardware_receipt.json`, `delivery_preflight.json`:
  measured environment, authorization versus actual device visibility and
  actual SSH/HTTPS connection failures. No credentials are recorded.

## Full gate

`gate_tree.sha256` records every tracked/unignored file outside this evidence
directory before the gate. Source, tests, examples, narrative documentation
and unit reports remain frozen; only this directory receives generated gate
records. `full_gate_receipt.json` records the exact command, four-thread full
lane, exit status and a recheck of those frozen inputs. `full_gate.log` is
the raw terminal stream; `full_gate_test_summaries.txt` extracts actual test
summaries. `full_gate_skips.md` lists every summary row with Broken/skipped
checks and every skip/unrun announcement, including CUDA and opt-in tools.
Consult those receipts for the outcome; this index is written before the run
and makes no prediction of success.

Archived root command drivers and probes retain their original scratch
paths as provenance. They are not a new test interface; rerun the documented
Pkg/checkpoint commands for current validation, and write new receipts
instead of overwriting these frozen records. The full-gate collector uses
a terminal stream only to flush progress; it does not change test options.

After the gate, a commit/bundle can be made through a writable independent
git directory because the shared checkout's `.git` is read-only. Actual final
push/bundle receipts remain beside that bundle in ignored
`result/machine_description_composition_2026_11_29/`; a local commit does not
claim that the remote changed.
