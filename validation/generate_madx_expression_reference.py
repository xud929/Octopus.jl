#!/usr/bin/env python3
"""Generate independent MAD-X scalar references (optional development tool).

Reference: official MAD-X source plus a live cpymad engine; no Julia importer.
Metric: record source-derived builtin inventory and actual scalar evaluations.
Configuration: engine version must be 5.09.03; no environment overrides.
Inputs: --source-root official MAD-X 5.09.03 checkout. Outputs: --output TOML.
Run: python3 validation/generate_madx_expression_reference.py \
       --source-root /path/to/MAD-X --output validation/reference/madx_expression_5.09.03.toml
Ordinary Octopus imports and tests never need Python, MAD-X or this generator.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
from tempfile import TemporaryDirectory

from cpymad.madx import Madx


def generate(source_root, output):
    dictionary = (source_root / "src/mad_dict.c").read_text()
    constants = re.findall(r'"const ([a-zA-Z_]\w*)\s*=', dictionary)
    functions_source = (source_root / "src/mad_gcst.c").read_text()
    block = functions_source.split("const char* const functs[]", 1)[1].split("const char* const op_string", 1)[0]
    functions = [name for name in re.findall(r'"([^"]*)"', block)
                 if name and name != "dummyfunction"]
    expressions = ("2^3^2", "-2^2", "-2^3^2", "2^(-3)^2", "2^(3^2)", "sinc(0)")
    with TemporaryDirectory(prefix="octopus-madx-expressions-") as work:
        mad = Madx(stdout=False)
        try:
            mad.chdir(work)
            version = str(mad.version)
            if "5.09.03" not in version:
                raise RuntimeError(f"expected MAD-X 5.09.03, got {version}")
            values = {name: mad.eval(name) for name in constants}
            results = {expression: mad.eval(expression) for expression in expressions}
            pure_functions = {name: mad.eval(f"{name}(0.3)") for name in functions
                              if name not in ("ranf", "gauss", "tgauss", "table", "exist")}
        finally:
            mad.quit()
    lines = ["# Independent MAD-X scalar oracle; generated without the Julia importer.",
             "version = " + json.dumps(version),
             'source_tag = "3865cb633e66fb4cf53d2f37b00c919dbd6ab495"',
             "source_functions = " + json.dumps(functions)]
    for source in ("src/mad_dict.c", "src/mad_gcst.c"):
        digest = hashlib.sha256((source_root / source).read_bytes()).hexdigest()
        lines.append(json.dumps(source.replace("/", "_").replace(".", "_") + "_sha256") + " = " + json.dumps(digest))
    lines.extend(["", "[constants]"])
    lines.extend(f"{name} = {value!r}" for name, value in values.items())
    lines.extend(["", "[expressions]"])
    lines.extend(f"{json.dumps(expr)} = {value!r}" for expr, value in results.items())
    lines.extend(["", "[pure_functions_at_0_3]"])
    lines.extend(f"{name} = {value!r}" for name, value in pure_functions.items())
    output.write_text("\n".join(lines) + "\n")
    print(f"MADX-EXPRESSION-ORACLE constants={len(values)} expressions={len(results)} engine={version}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    options = parser.parse_args()
    generate(options.source_root, options.output)
