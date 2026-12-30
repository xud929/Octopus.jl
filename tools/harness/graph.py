"""Typed edges. Keep the recorded run, the proposal and its disposition distinct."""
import json
import re
import statistics
import tomllib
from pathlib import Path

from catalog import digest, headings, read, require, tracked

REGISTRY = "docs/registry_snapshot.md"
PILOT = "tools/harness/gaussian.toml"


class Graph:
    def __init__(self):
        self.nodes = {}
        self.edges = set()

    def add(self, key, kind, title, source, **details):
        node = dict(kind=kind, title=title, source=source, **details)
        require(key not in self.nodes or self.nodes[key] == node, f"duplicate ID {key}")
        self.nodes[key] = node
        return key

    def link(self, src, relation, dst):
        require(src in self.nodes and dst in self.nodes, f"dangling {relation}: {src} → {dst}")
        self.edges.add((src, relation, dst))

    def export(self):
        # Predicates are IRIs and objects are references, not string literals.
        records = {k: {"@id": f"urn:octopus:{k}", **node} for k, node in self.nodes.items()}
        for a, rel, b in sorted(self.edges):
            records[a].setdefault(rel, []).append({"@id": records[b]["@id"]})
        return json.dumps(
            {
                "@context": {"@vocab": "urn:octopus:term:"},
                "@graph": [records[k] for k in sorted(records)],
            },
            ensure_ascii=False,
            indent=2,
            sort_keys=True,
        )


def site(path, needle):
    line = next((n for n, s in enumerate(read(path).splitlines(), 1) if needle in s), None)
    require(line, f"{path} lost {needle}")
    return f"{path}#L{line}"


def measurements(tsv, receipt):
    lines = tsv.splitlines()
    require(receipt.splitlines()[-1] == "exit 0" and lines[-1] == "# U2 completed", "unfinished run")
    results = {}
    inputs, outputs = {}, {}
    for line in lines:
        if line.startswith("# case "):
            fixture, fingerprint = line.split()[2:4]
            require(fixture not in inputs, "duplicate input")
            inputs[fixture] = fingerprint
        elif line.startswith("# control (false, false)"):
            require(" lost=0 " in line and "slices=7 " in line, "control mismatch")
            outputs[fixture] = line.split(" digest=")[1]
        elif line.startswith("W/"):
            key, method, path, n, turns, _, device, _, _, times, _ = line.split("\t")
            if (method, path) != ("standard", "isolated") or not key.endswith("/Float64"):
                continue
            samples = list(map(float, times.split(",")))
            require(
                key not in results
                and len(samples) == 9
                and statistics.median(samples) == float(device)
                and n == "131072"
                and turns == "3",
                f"invalid measurement {key}",
            )
            results[key] = (float(device), inputs[key], outputs[key])
    expected = {
        f"W/{shape}/cross/{order}/Float64"
        for shape in ("flat", "round")
        for order in ("mixed", "sorted")
    }
    require(results.keys() == expected, "missing or unexpected flat/round control")
    return results, " ".join(s[2:] for s in lines[1:3])


def argument(g, spec, cfg, environment=None):
    c = cfg["compact"]
    folder = cfg["evidence"] + "/"
    require((c.get("supports"), c.get("contradicts")) == ("flat", "round"), "missing contrary evidence")
    path, anchor = c["record"].split("#")
    require(anchor in {h[3] for h in headings(read(path))}, "decision record missing")
    variant = folder + c["variant"]
    require(variant in tracked() and cfg["kernel"] in read(variant), "unverified experiment source")
    decision = g.add(c["id"], "decision", c["decision"], c["record"])
    claim = g.add(
        "claim:compact-call", "proposal", c["question"], folder + c["variant"], domain=c["domain"]
    )
    g.link(spec, "hasDecision", decision)
    g.link(decision, "rejects", claim)
    runs, readings = [], []
    for arm in c["arms"]:
        src = folder + arm
        values, settings = measurements(read(src + ".tsv"), read(src + ".run"))
        if readings:
            require(settings == observed, "environment mismatch between arms")
        observed = settings
        readings.append(values)
        review = []
        if digest(read(cfg["kernel"])) != c["kernel_sha256"]:
            review.append("kernel")
        (expected,) = re.findall(r"candidate_sha256=([0-9a-f]{64})", observed)
        if digest(read(cfg["quadrature"])) != expected:
            review.append("quadrature")
        if digest(read("Manifest.toml")) != c["manifest_sha256"] or (
            environment is not None and environment != observed
        ):
            review.append("environment")
        code = c["baseline"] + (" + " + c["variant"] if runs else "")
        runs.append(
            g.add(
                "run:" + arm,
                "run",
                code,
                src + ".tsv",
                receipt=src + ".run",
                environment=observed,
                review=review,
                provenance=folder + "README.md",
            )
        )
    start, trial = readings
    for key in sorted(start):
        _, shape, _, order, _ = key.split("/")
        before, after = start[key][0], trial[key][0]
        require(
            start[key][1:] == trial[key][1:]
            and (0 < after < before if shape == c["supports"] else 0 < before < after),
            "input, output or argument direction changed",
        )
        reading = g.add(
            f"measure:{shape}-{order}",
            "measurement",
            f"{shape} {order} {before:.3f} → {after:.3f} ({100*(after/before-1):+.2f}%)",
            c["record"],
            domain=c["domain"],
        )
        g.link(claim, "supportedBy" if shape == c["supports"] else "contradictedBy", reading)
        for run in runs:
            g.link(reading, "measuredIn", run)


def pilot(environment=None):
    cfg = tomllib.loads(read(PILOT))
    g = Graph()
    name = cfg["subject"]
    snapshot = read(REGISTRY)
    spec = g.add(
        "spec:" + name, "spec", name, site(cfg["declaration"], "friendly_constructor = " + name)
    )
    (block,) = [
        p
        for p in snapshot.split("\n\n")
        if p.split("\n")[0].endswith(" via " + chr(96) + name + chr(96))
    ]

    def fields(label):
        (row,) = [s for s in block.splitlines() if s.startswith("  - " + label + ":")]
        names = re.findall(r"\x60([^\x60]+)\x60", row)
        require(names, "registry field empty")
        return names

    registry = site(REGISTRY, block.splitlines()[0])
    for method in fields("Supported tracking methods"):
        g.link(spec, "declaresMethod", g.add("method:" + method, "method", method, registry))
    for mapping in fields("Runtime mappings"):
        method, runtime = mapping.split(" => ")
        rt = g.add("runtime:" + runtime, "runtime", runtime, site(cfg["kernel"], "elem::" + runtime))
        g.link("method:" + method, "mapsTo", rt)
    for contract in fields("Required contracts"):
        con = g.add(
            "contract:" + contract,
            "contract",
            contract,
            site("src/contracts/Contracts.jl", "struct " + contract),
        )
        g.link(spec, "requires", con)
        driver = g.add(
            "check:backend", "validation", cfg["validation"], site(cfg["validation"], contract + "(;")
        )
        g.link(con, "checkedBy", driver)
        log = cfg["evidence"] + "/single-output"
        text = read(log)
        require(
            "CPU/GPU tracking backend consistency\n  status = passed" in text
            and text.strip().endswith("tracking backend consistency validation complete")
            and read(cfg["evidence"] + "/single-timing").strip().endswith("exit 0"),
            "missing completed backend run",
        )
        g.link(
            driver,
            "hasRun",
            g.add("run:tracking", "run", "CPU/GPU tracking consistency, mixed line", log),
        )
    for path in cfg["physics"]:
        g.link(
            spec,
            "derivedFrom",
            g.add("physics:" + Path(path).stem, "theory", next(headings(read(path)))[2], path),
        )
    examples = snapshot.split("## Examples\n")[1].split("\n## ")[0]
    for script, objects in re.findall(r"- \x60([^`]+)\x60 .*\n  - Objects: (.*)", examples):
        if name in re.findall(r"\x60([^\x60]+)\x60", objects):
            g.link(
                spec,
                "listedBy",
                g.add("example:" + Path(script).stem, "example", script, site(script, name)),
            )
    g.link(
        spec,
        "testedBy",
        g.add(
            "check:evaluator",
            "test",
            "Evaluator and continuation",
            site(cfg["test"], "Gaussian field evaluator selection"),
        ),
    )
    argument(g, spec, cfg, environment)
    # Compilation receipts identify actual specializations. A textual call
    # site alone is only a candidate consumer, never a dynamic call trace.
    for arm in cfg["compact"]["arms"]:
        tsv = read(cfg["evidence"] + "/" + arm + ".tsv")
        compiled = set(re.findall(r"MethodInstance for Octopus\.(\w*gaussian\w*!?)\(", tsv))
        require(compiled, "no Gaussian compilation record")
        for symbol in sorted(compiled):
            op = g.add(
                "kernel:" + symbol, "kernel", symbol, site(cfg["kernel"], "function " + symbol + "(")
            )
            g.link("run:" + arm, "compiled", op)
            g.link(rt, "inferredKernel", op)
    for source in sorted(
        p for p in tracked() if p.startswith("src/tasks/strongstrong/") and p.endswith(".jl")
    ):
        for match in re.finditer(r"= (_(?:cuda_)?cp_covariance_kick)\(", read(source)):
            fn = match[1]
            definition = cfg["kernel"] if fn.startswith("_cuda_") else cfg["declaration"]
            group = g.add("shared:" + fn, "field", fn, site(definition, "function " + fn + "("))
            g.link(rt, "sharesFieldFamily", group)
            g.link(
                group,
                "inferredConsumer",
                g.add(
                    "consumer:" + Path(source).stem + ":" + fn,
                    "static call site",
                    Path(source).name,
                    site(source, match[0]),
                ),
            )
    return g
