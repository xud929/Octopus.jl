"""Contrary controls for the public handoff projection. Run beside verify.py."""
import json
from verify import HERE, verify


def reuse_thread(rows):
    rows[2]["thread_sha256"] = rows[1]["thread_sha256"]


for change in (
        reuse_thread, lambda rows: rows[-1]["checks"].pop(), lambda rows: rows[-1]["jobs"].pop(),
        lambda rows: rows[-1]["checks"][1].update(stdout=""),
        lambda rows: rows[-1].update(claimed=rows[1]["claimed"])):
    altered = json.loads((HERE / "rounds.json").read_text())
    change(altered["rounds"])
    try:
        verify(altered)
    except ValueError as exc:
        print("Rejected", exc)
    else:
        raise SystemExit("accepted an altered transfer")
