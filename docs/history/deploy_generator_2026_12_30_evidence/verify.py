"""Replay both 71.8 traces offline. An optional path checks a new post-fix trace."""
import hashlib
import itertools
import sys
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
BEFORE = "e00c5c9b3746b06ea8cc5bb5c8e00cafe7a909f5d8d6dd433d6db457e6562c28"
FOREIGN = "generator steps already belongs to another task. Construct a new generator."


def order(expected, got):
    return (f"generator steps runs in order, expected start_turn={expected}, got {got}. "
            "Restarting from a saved state is not supported.")


def same(value, expected, where):
    """Strict comparison so e.g. a boolean cannot stand in for a turn number."""
    if type(value) is not type(expected):
        raise ValueError(f"{where} has type {type(value).__name__}")
    if isinstance(expected, dict):
        if value.keys() != expected.keys():
            raise ValueError(f"{where} has different fields")
        for key in expected:
            same(value[key], expected[key], f"{where}.{key}")
    elif isinstance(expected, list):
        if len(value) != len(expected):
            raise ValueError(f"{where} has {len(value)} entries, expected {len(expected)}")
        for i, (actual, want) in enumerate(zip(value, expected, strict=True)):
            same(actual, want, f"{where}[{i}]")
    elif value != expected:
        raise ValueError(f"{where} got {value!r}, expected {expected!r}")


def snapshot(n, beams, *, declared=True, owns=True, bound=True):
    # Closed sums of the kicks on turns 0..n-1, including the extra unit
    # of gain from turn 5. Lag two gives a triangular sum ending at n-2.
    total = n * (n + 1) // 2
    px = (total + max(0, total - 15)) / 1024
    py = (n - 2) * (n - 1) / 2048
    ring = [0.0] * 3
    for turn in range(n - 3, n):
        ring[turn % 3] = (turn + 1) / 1024
    return dict(cursor=n, position=n, state=n, ring=ring, clean=True, key_matches=True,
                declared=declared, owns=owns, bound=2 * beams if bound else 0,
                inputs=2 * beams, phase=[[0.0, px, 0.0, py, 0.0, 0.0]] * beams)


def scenario(paired, buffer, copy_first, fixed):
    beams = 2 if paired else 1
    live = clone = 3
    rebuilt = False

    def pair():
        return dict(live=snapshot(live, beams),
                    copy=snapshot(clone, beams, declared=fixed, owns=not fixed,
                                  bound=fixed or rebuilt),
                    separate=True, original_claim=True)

    def observed(first, count):
        width = min(count, buffer)
        fills = (count - 1) // max(1, width) + 1
        return [[i, first, count, buffer, width, fills] for i in range(1, beams + 1)]

    events = []
    initial = pair()
    actors = [copy_first, not copy_first] * 2 + [True, True, False]
    for i, copy in enumerate(actors):
        first = clone if copy else live
        turns = 2 if i < 2 else 1
        replace = i in (2, 3)
        if copy and replace:
            rebuilt = True
        if i == 5:  # request an explicit rewind after the refused continuation
            verdict = order(3, 0) if fixed else FOREIGN
        elif copy and fixed:
            verdict = FOREIGN
        elif copy and rebuilt:
            verdict = order(0, 5)
        else:
            verdict = "ok"
            if copy:
                clone += turns
            else:
                live += turns
        events.append(dict(actor_is_copy=copy, replaced=[replace] * beams, verdict=verdict,
                           observed=observed(first, turns) if verdict == "ok" else [], **pair()))
    return dict(paired=paired, buffer=buffer, copy_first=copy_first, initial=initial,
                entrance=dict(verdict="ok", observed=observed(0, 3)), events=events)


def verify(record, sources, fixed):
    flags = [True, True, fixed] * 2
    grid = itertools.product((False, True), (0, 2), (False, True))
    expected = dict(julia="1.12.4", threads=4, iterator=flags, walk=flags, ou=flags,
                    probe=hashlib.sha256((HERE / "probe.jl").read_bytes()).hexdigest(),
                    sources=sources, runs=[scenario(*case, fixed) for case in grid])
    same(record, expected, "after" if fixed else "before")


def check(path):
    raw = (HERE / "before.toml").read_bytes()
    same(hashlib.sha256(raw).hexdigest(), BEFORE, "baseline digest")
    before = tomllib.loads(raw.decode())
    verify(before, before["sources"], False)
    sources = {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest()
               for name in before["sources"]}
    verify(tomllib.loads(path.read_text(encoding="utf-8")), sources, True)


if __name__ == "__main__":
    if len(sys.argv) > 2:
        sys.exit("usage: verify.py [fresh.toml]")
    try:
        check(Path(sys.argv[1]) if len(sys.argv) == 2 else HERE / "after.toml")
    except (ValueError, OSError) as error:
        sys.exit(str(error))
    print("71.8 verified")
