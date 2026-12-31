"""Verify the archived 57.5 sweep or a new trace from probe.jl (Python >=3.11)."""
import hashlib
import math
import sys
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
# Fixed experiment design. "faces" is the spelling in F5/probes/cost5.jl.
EDGE = (2, 60, 61, 62, 63, 64)
GRID = {"arc": range(1, 66), "faces": EDGE, "chord": EDGE,
        "sector": range(1, 6), "fourth": (*range(1, 14), *range(61, 65)),
        "short": range(59, 66), "cap": range(59, 66), "above": range(59, 66)}


def require(ok, why):
    if not ok:
        raise ValueError(why)


def same(actual, expected, where):
    require(type(actual) is type(expected), f"{where}: wrong type")
    if isinstance(expected, dict):
        require(actual.keys() == expected.keys(), f"{where}: unexpected fields")
        for key in expected:
            same(actual[key], expected[key], f"{where}.{key}")
    elif isinstance(expected, list):
        require(len(actual) == len(expected), f"{where}: wrong length")
        for i, value in enumerate(expected):
            same(actual[i], value, f"{where}[{i}]")
    else:
        require(actual == expected, f"{where}: got {actual!r}, expected {expected!r}")


def loss(values, where, limit=0.1):
    """Exit maxima stop at the first crossing or after 100 complete passes."""
    require(isinstance(values, list) and 1 <= len(values) <= 100, f"{where}: exit count")
    for k, a in enumerate(values, 1):
        require(type(a) is float and a >= 0, f"{where}: bad exit")
        if a > limit:  # +inf denotes a nonfinite coordinate
            require(k == len(values), f"{where}: exit after loss")
            return k
    require(len(values) == 100, f"{where}: incomplete survivor")
    return 0


def check_group(group, shape, counts):
    length = 1.9 if shape == "short" else 2.0
    angle = {"cap": 1.53, "above": 1.55}.get(shape, 1.5)
    order = 4 if shape == "fourth" else 2
    face = 0.0 if shape == "sector" else angle / 2
    rows = group["rows"]
    same([r["compiled"]["nst"] for r in rows], list(counts), shape)
    twin = loss(group["twin_exits"], shape + " exact")
    require(twin == 0, f"{shape}: pure exact bend lost the probe")
    first = {n: loss(r["exits"], f"{shape} {n}") for n, r in zip(counts, rows, strict=True)}
    warned = {n for n, k in first.items() if 0 < k <= 30 and (not twin or twin >= 2*k)}
    for n, r in zip(counts, rows, strict=True):
        label = f"{shape} {n}"
        base = dict(L=length, h=angle/length, nst=n, order=order, bits=12,
                    faces=[face, face], curved=True)
        same(r["compiled"], dict(base, b0=0., kn=[angle/length],
                                 route="false" if n == 1 else "drift_kick"), label)
        same(r["exact"], dict(base, b0=angle/length, kn=[], route="true"), label + " twin")
        same(r["step"], length/n, label + " step")
        logs = r["warnings"]
        same(len(logs), int(n in warned), label + " warnings")
        if n not in warned:
            continue
        # Require a measured verdict for every candidate up to the remedy.
        # Make no assumption that silence is monotone or that 65 is searchable.
        remedy = "none"
        for candidate in range(n + 1, 65):
            require(candidate in first, label + " missing search candidate")
            if candidate not in warned:
                remedy = candidate
                break
        fields = logs[0].copy()
        message = fields.pop("message")
        same(fields, dict(kind="sbend", L=length, h=angle/length, b0=0., K0=angle/length,
                          nst=n, integrator_order=order, lost_pass=first[n], twin_pass=twin,
                          nst_needed=remedy, maxlog=1), label + " log")
        ending = ("No nst up to 64 silences it: set bend_model = :exact." if remedy == "none" else
                  f"Set nst >= {remedy} (the smallest step count at which the criterion is silent), "
                  "or bend_model = :exact.")
        require(message.endswith(ending) and
                f"nst = {n}, integrator_order = {order})" in message and
                f"0.0001 m off the axis in x and y at pass {first[n]}," in message and
                "keeps it through pass 100" in message and
                "lost within 30 passes, lost meaning beyond 0.1 m in x or y or not finite" in message and
                "at least 2 times as long" in message, label + " message")
    return first


def historical():
    data = tomllib.loads((HERE / "historical.toml").read_text())
    same(data["source"], "274e8edb23a140186ec116bbf1c441cb7adad44e520055cfbb1a7fb1aab40e8f",
         "df4f7f0 magnet source")
    same(data["driver"], hashlib.sha256((HERE / "historical.jl").read_bytes()).hexdigest(),
         "archived source driver")
    same(data["threads"], 4, "historical threads")
    rows = data["rows"]
    same([r["nst"] for r in rows], list(range(1, 17)), "historical grid")
    passes = [loss(r["exits"], "historical", 1.) for r in rows]
    silent = next(n for n, k in enumerate(passes, 1) if not k or k > 30)
    for r, k in zip(rows, passes, strict=True):
        require(0.0 < r["twin_max"] <= 1., "historical exact twin")
        same(r["warned"], 0 < k <= 30, "historical warning")
        if r["warned"]:
            same([r["lost"], r["twin"], r["needed"]], [k, 0, silent], "historical fields")
    source = (ROOT / "src/elements/lattice_magnets.jl").read_text()
    require(f"1.5 rad at L 2 names 62, {silent} at 1 m" in source,
            f"docstring disagrees with first silent nst {silent} at 1 m")


def check(d):
    paths = ("Project.toml", "Manifest.toml", "src/elements/lattice_magnets.jl",
             "src/knobs/Knobs.jl", str((HERE / "probe.jl").relative_to(ROOT)))
    same(d["sources"], {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in paths},
         "sources")
    same(d["threads"], 4, "threads")
    require(d["julia"].startswith("1.12.") and d["cpu"], "missing runtime")
    same(d["start"], [1e-4, 0., 1e-4, 0., 0., 0.], "probe")
    same(d["lost"], [False, False, True]*4 + [True]*18 + [False]*4, "boundary")
    same(d["shared_logger"], [61, 60], "same logger")
    same(d["fresh_logger"], [61], "fresh logger")
    first = {key: check_group(d[key], key, counts) for key, counts in GRID.items() if key not in ("faces", "chord")}
    same([first["arc"][n] for n in range(60, 66)], [30, 30, 31, 31, 32, 32], "pass edge")
    same([first["arc"][n] for n in (19, 20, 21)], [10, 10, 11], "length control")
    for key, expected in dict(arc=62, sector=4, fourth=12, short=61, cap=64, above=65).items():
        silent = [n for n, k in first[key].items() if not k or k > 30]
        same(min(silent), expected, key + " first sampled silence")
    for key in ("faces", "chord"):
        same(d[key]["twin_exits"], d["arc"]["twin_exits"], key + " twin exits")
        same(d[key]["rows"], [d["arc"]["rows"][n-1] for n in EDGE], key)
    for n, k in ((2, 3), (3, 6)):
        row = d["arc"]["rows"][n-1]
        same(loss(row["old_exits"], "1 m", 1.), k, "old crossing")
        same(row["old_exits"][:len(row["exits"])], row["exits"], "repeated prefix")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        raise SystemExit("usage: verify.py [trace.toml]")
    path = Path(sys.argv[1]) if len(sys.argv) == 2 else HERE / "trace.toml"
    historical()
    check(tomllib.loads(path.read_text(encoding="utf-8")))
    print("57.5 verified")
