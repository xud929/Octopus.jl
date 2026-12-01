# MAD-X translation integration review

Unit U4 independently reviews the parser/converter boundary, explicit
refusals and untranslated-command diagnostics, safe native Julia emission,
knob transactions, geometry forwarding and the independent PTC validation
instrument. It follows the bounded neighbour-audit protocol in
`docs/comprehensive_audit.md` and the campaign scope in
`madx_translation_campaign.md`.

Review combines source inspection with small, independent witnesses against
MAD-X 5.09.03 and native Julia. It checks that accepted source fields reach
their runtime consumer, missing computation outputs cannot become implicit
zeroes, edited knobs remain effective, and comparisons require complete,
finite data. PTC and generated Julia must supply independent results rather
than compare shared conversion code with itself.

Confirmed defects are sent to their owners with runnable source witnesses.
The BEAM reference subtask is specified separately in
`madx_reference_translation.md`. The final frozen U4 report distinguishes
inspection from execution, records corrected leads, and states the parts
that were not exercised. The root campaign owns all full-suite and active
CUDA gates; this unit runs no competing gate or precompile.
