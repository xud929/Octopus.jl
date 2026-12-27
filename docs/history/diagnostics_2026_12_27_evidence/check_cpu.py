"""PYTHONPATH=validation python3 -B check_cpu.py CAPTURE REPORT

The historical reader checks settings, the full roster, controls, receipts,
hashes and exact CPU agreement. Also compare every artifact with the frozen
pre-fix inputs. Only the six means may change relative to that old archive.
"""
import csv
from copy import deepcopy
from contextlib import ExitStack
from pathlib import Path
import sys

import api_migration_compare as api
import turn_value_distances as distance
import turn_value_preservation as tv

MEANS = ("requested_cell_x", "requested_cell_y", "effective_cell_x",
         "effective_cell_y", "ratio_x_mean", "ratio_y_mean")


def unchanged(data):
    physics = deepcopy(api.physical(data))
    mesh = physics.get("outputs", {}).get("pic_mesh_cells")
    if mesh is not None:
        for column in MEANS:
            assert len(mesh.pop(column)) == 2
    return physics


def main(root, dest):
    dest.mkdir()
    with ExitStack() as files:
        def writer(name, columns):
            w = csv.writer(files.enter_context((dest / name).open("x")), delimiter="\t", lineterminator="\n")
            w.writerow(columns.split())
            return w

        cases = writer("cases.tsv", "arm backend record endpoint_max_abs bound compiled configuration exact accepted")
        misses = writer("misses.tsv", "arm backend record output max_abs first_floor second_floor bound")
        draws = writer("draws.tsv", "arm backend record beam element rng_id sigma max_abs")
        old = Path("result/evidence_store/numerical_2026_12_26/capture")
        before = [old / p / "cpu/api" for p in tv.PASSES]
        after = [root / p / "api" for p in tv.PASSES]
        captures = {}
        for folder in before + after:
            log = (folder.parent / "api.log").read_text()
            assert log.count("API-PRESERVATION COMPLETE backend=cpu rank=0") == 1
            captures[folder] = tv.api_records(folder, "cpu")
        assert not distance.compare_api(*before, "original", "cpu", cases, misses, draws)
        assert distance.compare_api(*after, "fixed", "cpu", cases, misses, draws)
        # Report every change, including expected differences in mesh means.
        distance.compare_api(before[0], after[0], "across", "cpu", cases, misses, draws)
        for folder in after:
            count = 0
            for name, (_, data) in captures[folder].items():
                original = captures[before[0]][name][1]
                assert original["final_hashes"] == data["final_hashes"], name
                assert api.same(unchanged(original), unchanged(data)), name
                if "pic_mesh_cells" not in api.physics_outputs(data):
                    continue
                count += 1
                mesh = data["outputs"]["pic_mesh_cells"]
                assert mesh["solves"] == [27, 27] and mesh["source_beam"] == [1, 2]
                full = [c for c in data["controls"] if not c["split"]]
                assert len(full) == 3
                assert all(api.same(c["outputs"]["pic_mesh_cells"], mesh) for c in full), name
            assert count == 8
    with (dest / "misses.tsv").open() as f:
        rows = list(csv.DictReader(f, delimiter="\t"))
    means = {f"/pic_mesh_cells/{key}" for key in MEANS}
    assert all(r["output"] in means and r["arm"] in ("original", "across") for r in rows)
    assert sum(r["arm"] == "original" for r in rows) == 11
    print("Only mesh means moved relative to the old CPU capture.")
    with (dest / "cases.tsv").open() as f:
        rows = list(csv.DictReader(f, delimiter="\t"))
    assert len(rows) == 120
    assert all(float(r["endpoint_max_abs"]) == 0 and r["compiled"] == "True" and
               r["configuration"] == "equal" for r in rows)
    print("All endpoint differences zero. Compiled projections and receipts agree.")


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
