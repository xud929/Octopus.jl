"""Offline replay for the 57.8 witness. Optional argument is a fresh worker product."""
import hashlib
import math
import sys
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
BASELINE = HERE / "witness.toml"
FINGERPRINT = "8549aa996cd8cfb7e8f7838c34dacd89d08971c5364f2d53c48ea59c1375fdc2"
STARTS = {0: [], 73: [], 2**32: [], 65535: [0, 2, 5]}
MASK = 2**64 - 1
GOLDEN = 0x9E3779B97F4A7C15
FACTOR = 0xBF58476D1CE4E5B9


def require(ok, message):
    if not ok:
        raise ValueError(message)


def mix(x):
    x = (x + GOLDEN) & MASK
    x = ((x ^ (x >> 30)) * FACTOR) & MASK
    x = ((x ^ (x >> 27)) * 0x94D049BB133111EB) & MASK
    return x ^ (x >> 31)


def block(a, b, c, d, k, l):
    """Philox4x32-10, using Python full products and explicit word division."""
    for _ in range(10):
        ah, al = divmod(0xD2511F53 * a, 2**32)
        ch, cl = divmod(0xCD9E8D57 * c, 2**32)
        a, b, c, d = ch ^ b ^ k, cl, ah ^ d ^ l, al
        k, l = (k + 0x9E3779B9) % 2**32, (l + 0xBB67AE85) % 2**32
    return a, b, c, d


def word(stream, turn, particle, component, seen):
    # Seed zero, preparation epoch zero for tune draws. Turn noise uses the
    # absolute turn. Check disjoint *effective* key and counter pairs too.
    key = mix(0) ^ mix(stream + GOLDEN) ^ mix(component + FACTOR)
    cell = key, turn, particle
    require(cell not in seen, "repeated Philox cell")
    seen.add(cell)
    high, low = divmod(key, 2**32)
    a, b, _, _ = block(particle, 0, turn, 0, low, high)
    return a * 2**32 + b


def jitter(stream, turn, seen):
    # WhiteNoise lane 1 uses component 1025, the cosine of the Box-Muller pair.
    u, v = [((word(stream, turn, 0, j, seen) >> 12) + 0.5) / 2**52
            for j in (1025, 1026)]
    return 1e-3 * (math.sqrt(-2 * math.log(u)) * math.cos(math.tau * v))


def movement(traced, reused=0):
    a, b = traced["tables"]
    return max(abs(a[col][i] - b[col][i])
               for i in range(reused, 4) for col in ("final_x", "final_px")) if reused < 4 else 0.0


def check_trials(run, expected, seen):
    t = run["traced"]
    require(t["passed"] is True and (run["subsets"], run["checked"]) == (7, 9),
            "incomplete native contract")
    require(run["native_ids"] == t["ids"] == expected, "trial assignments")
    require(len(t["tables"]) == len(t["receipts"]) == 2 and len(t["samples"]) == 16,
            "missing trials or draws")
    tol = 256 * math.ulp(1.0) * .004
    require(run["tolerance"] == tol and 0 <= run["max_error"] <= tol, "rotation bound")
    for j, stream in enumerate(expected):
        tab, receipt = t["tables"][j], t["receipts"][j]
        require(receipt == dict(rng_id=stream, seed=0, rng_method="philox", epoch=0,
                               planes=["nux"], source_kinds=["distribution"], n_local=4,
                               global_n=4, index_offset=0, entry_index=1, device=-1,
                               initialization_turn=0), "trial receipt")
        require((tab["id"], tab["seed"], tab["method"], tab["epoch"]) ==
                (stream, 0, "philox", 0), "bound table identity")
        require(tab["x"] == [.002, .003, -.001, -.004] and tab["px"] == [.001, -.002, .003, .001]
                and len(tab["nux"]) == len(tab["final_x"]) == len(tab["final_px"]) == 4,
                "trial coordinates")
        for i in range(4):
            uniforms = []
            for d in range(2):
                # Julia 1.12 rand(adapter) constructs [1,2) with the LOW 52
                # mantissa bits then subtracts 1. No open-bin midpoint here.
                bits = word(stream, 0, i+1, (0x81 << 56) + d, seen)
                u = (bits % 2**52) / 2**52
                require(t["samples"][8*j + 2*i + d] == dict(id=stream, particle=i+1, seed=0,
                        mask=1, epoch=0, method=1, ordinal=d, u=u), "consumed trial draw")
                uniforms.append(u)
            mass, fraction = uniforms
            left, right = (.11, .18) if mass < .25 else (.18, .26)
            nu = (1-fraction)*left + fraction*right
            require(tab["nux"][i] == nu, "bound histogram value")
            phase = math.tau * nu
            xy = complex(tab["x"][i], tab["px"][i]) * complex(math.cos(phase), -math.sin(phase))
            require(abs(xy.real - tab["final_x"][i]) <= tol and
                    abs(xy.imag - tab["final_px"][i]) <= tol, "tracked rotation")
    require(t["movement"] == run["movement"] == movement(t) > 1e-8, "stream movement")


def check_pair(file, memory, saved, stream, bpm, seen):
    for obs, mode in ((file, "file"), (memory, "memory")):
        require((obs["noise"], obs["bpm"]) == (stream, bpm), "artifact assignments")
        require(obs["receipts"] == [dict(storage=mode, continued=bool(i), execution=i+1,
                bpm_turns=list(range(i*3, i*3+3))) for i in range(2)], "storage receipt")
    data = file["data"]
    require(data == memory["data"] == saved, "file/live/saved payload mismatch")
    require(data["bpm_id"] == bpm and data["start"] == [0, 3] and
            data["turns"] == [3, 3] and data["last"] == [2, 5] and
            data["seed"] == [0, 0] and data["method"] == ["philox"]*2, "execution ledger")
    require(len(data["windows"]) == 2, "window count")
    for i, w in enumerate(data["windows"]):
        require((w["execution"], w["start"], w["rows"], w["turns"], w["field"]) ==
                (i+1, i*3, 3, 3, "phase[1]"), "turn coverage")
        require(w["source"] == dict(id=1, beam=1, outputs=1, kind="white", name="white",
                rng_id=stream, lanes=[1], nominal=[0.], sigma=.001, seed=0, method="philox"),
                "persisted noise identity")
        require(len(w["values"]) == len(w["fields"]) == 3, "series length")
        for k, (v, f) in enumerate(zip(w["values"], w["fields"])):
            ref = jitter(stream, 3*i+k, seen)
            require(abs(v-ref) <= 8*math.ulp(ref) and f == .1+v, "keyed phase")
    for kind, names in (("moments", {"m"+s for s in ("100000", "010000", "001000",
                                                     "000100", "000010", "000001")}),
                        ("snapshot", {"particle_id", "x", "px", "y", "py", "z", "pz"}),
                        ("bpm", {"x", "y"})):
        rows = data[kind]
        n = 2 if kind == "snapshot" else 1
        require(set(rows) == names | {"turn"} and rows["turn"] == [t for t in range(6) for _ in range(n)]
                and all(len(v) == 6*n and all(map(math.isfinite, v)) for v in rows.values()),
                "observer coverage")
    require(data["snapshot"]["particle_id"] == [1, 2]*6, "snapshot particles")


def verify(record):
    require(record["julia"] == "1.12.4" and record["threads"] == 4 and
            record["method"] == "philox" and record["seed"] == 0, "probe settings")
    sources = record["sources"]
    require(str((HERE / "probe.jl").relative_to(ROOT)) in sources,
            "source coverage")
    for name, checksum in sources.items():
        source = (ROOT / name).resolve()
        require(source.is_relative_to(ROOT) and hashlib.sha256(source.read_bytes()).hexdigest() == checksum,
                "changed source " + name)
    require(block(0, 0, 0, 0, 0, 0) == (0x6627E8D5, 0xE169C58D, 0xBC57AC4C, 0x9B00DBD8),
            "Philox known answer")
    require([r["start"] for r in record["runs"]] == list(STARTS), "counter coverage")
    seen = set()
    for run in record["runs"]:
        start = run["start"]
        base = start + 1_000_000
        occupied = [base+i for i in STARTS[start]]
        require(run["occupied"] == occupied and run["stop"] == start, "registry state")
        free = [s for s in range(base, base+6+len(occupied)) if s not in occupied]
        check_trials(run, free[:2], seen)
        a, b = run["primary"], run["mirror"]
        check_pair(a["file"], b["memory"], b["saved"], *free[2:4], seen)
        check_pair(b["file"], a["memory"], a["saved"], *free[4:6], seen)
        require(a["file"]["data"]["snapshot"]["px"] != a["memory"]["data"]["snapshot"]["px"],
                "insensitive cavity")
    require(len(seen) == len(STARTS) * (16 + 2*6*2), "draw coverage")
    c = record["controls"]
    require("no unheld rng_id at or above 18446744073709551615" in c["edge"], "exhaustion")
    t = record["runs"][0]["traced"]
    ids = t["ids"]
    require(len(c["results"]) == 2, "missing reuse controls")
    for n, row in zip((3, 4), c["results"]):
        require(row["ids"] == ids and row["reused"] == n and row["passed"] is (n == 3)
                and row["movement"] == movement(t, n) and
                row["observed"] == [ids[0]]*n + [ids[1]]*(4-n), "reuse sensitivity")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        sys.exit("usage: verify.py [fresh.toml]")
    try:
        raw = Path(sys.argv[1] if len(sys.argv) == 2 else BASELINE).read_bytes()
        verify(tomllib.loads(raw.decode()))
        require(hashlib.sha256(raw).hexdigest() == FINGERPRINT, "different measurement")
    except (ValueError, KeyError, OSError, IndexError, TypeError, OverflowError) as exc:
        sys.exit(f"witness rejected: {exc}")
    print("OCT-DEPLOY-STREAMS verified")
