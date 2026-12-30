"""PYTHONPATH=tools/harness python3 -B ledger_controls.py from the trial checkout."""
from unittest.mock import patch
import test_workflow as test

actual = test.markdown()
migration = test.markdown("a6cbcc27")
path = "docs/history/audit_survival_2026_12_30.md"
row, = [line for line in actual[path].splitlines() if line.startswith("| Wrapped line survival |")]
for name, edited in (("drop", ""), ("repeat", row + "\n" + row),
                     ("rename", row.replace("Wrapped", "Unwrapped")),
                     ("reopen", row.replace("| Closed |", "| Open |"))):
    modified = {**actual, path: actual[path].replace(row, edited)}
    with patch("test_workflow.markdown", side_effect=lambda *a: migration if a else modified):
        try:
            test.Records("test_declarations_and_item_coverage").test_declarations_and_item_coverage()
        except AssertionError as exc:
            print(name, "rejected", str(exc).splitlines()[0])
        else:
            raise AssertionError(name)
