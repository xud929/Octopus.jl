"""Each mutation must fail for the named reason. Leave the archived inputs intact."""
import copy
import tomllib
from verify import HERE, check

original = tomllib.loads((HERE / "trace.toml").read_text())
check(original)


def reject(reason, path, value):
    sample = copy.deepcopy(original)
    parent = sample
    for key in path[:-1]:
        parent = parent[key]
    parent[path[-1]] = value
    try:
        check(sample)
    except ValueError as exc:
        if reason not in str(exc):
            raise
        print(f"rejected {path}: {exc}")
        return
    raise RuntimeError(f"accepted {path}")


def row(n, *path, shape="arc"):
    return (shape, "rows", n - (59 if shape in ("above", "cap") else 1), *path)


reject("arc: wrong length", ("arc", "rows"), original["arc"]["rows"][:-1])
reject("arc[61]", row(62, "compiled", "nst"), 61)
reject("arc 61 step", row(61, "step"), 0.1)
reject("arc 61 warnings", row(61, "warnings"), [])
reject("arc 62 warnings", row(62, "warnings"), original["arc"]["rows"][60]["warnings"])
reject("arc 61: incomplete survivor", row(61, "exits", -1), 0.1)
reject("arc 62: exit after loss", row(62, "exits", 29), 0.101)
reject("arc exact: exit after loss", ("arc", "twin_exits", 2), 0.2)
reject("log.lost_pass", row(61, "warnings", 0, "lost_pass"), 29)
reject("log.twin_pass", row(61, "warnings", 0, "twin_pass"), 60)
reject("log.nst_needed", row(2, "warnings", 0, "nst_needed"), 63)
reject("log.nst_needed", row(63, "warnings", 0, "nst_needed", shape="cap"), "none")
reject("log.nst_needed", row(64, "warnings", 0, "nst_needed", shape="above"), 65)
reject("message", row(2, "warnings", 0, "message"), "Set nst >= 3")
reject("boundary", ("lost", 1), True)
reject("same logger", ("shared_logger",), [61, 61, 60])
reject("fresh logger", ("fresh_logger",), [])
reject("chord", ("chord", "rows", 0, "compiled", "L"), 1.8177033600622243)
reject("sources", ("sources", "src/elements/lattice_magnets.jl"), "0" * 64)
