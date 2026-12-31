# U12 · API migration comparator

22af7354ea414d26912d9e4fe657274d

Clean base `b60760fad2f6f4373a3e41b056d4ac87683e9aad`. Unix start 1798680522, end 1798680600.

Read `validation/api_migration_compare.py` lines 1–405 and 626–747 line by line against `validation/README.md` lines 428–478 and `157e1383:docs/todo.md` line 68. Executed synthetic comparisons in memory under Python 3.13.14.

### LEAD U12-1 [Moderate, confidence high] validation/api_migration_compare.py:330
Claim: The default comparison misses changed repeat observables.
Mechanism: `physical()` projects primary outputs only. Without device floors, `compare()` accepts this projection alongside coordinates, compiled text and receipts.
Repro: Run `python3 -B -` with the probe below. First call prints `exact 0` after changing one control value from zero to one.

### LEAD U12-2 [Minor, confidence high] validation/api_migration_compare.py:664
Claim: Two declarations can claim one deletion despite the unique attribution promise.
Mechanism: `load_declarations()` enforces unique IDs. Each `output_key_status()` independently matches the same key.
Repro: The second call below prints `exact_after_declarations 2` for one deletion.

```python
from validation import api_migration_compare as c
from pathlib import Path
import struct
p=Path("ws_derived_rank0.toml")
raw=struct.pack("<qd",1,0.)*6
Path.read_bytes=lambda _:raw
h=[c.sha256(raw)]
a=dict(case="ws_derived",precision="Float64",output="artifact",turns=1,next_turn=2,initial_state=[{}],final_state=[{}],losses=[{}],receipts=[],initial_hashes=h,final_hashes=h,outputs={"probes":{"x":[0.]}},controls=[{"outputs":{"probes":{"x":[0.]}}}])
def run(b,*ds):
 c.records=lambda side:{p.name:(p,a if side=="a" else b)}
 Path.read_text=lambda _:c.json.dumps(ds)
 r=c.compare("a","b",c.load_declarations("synthetic"))
 print(r["status"],sum(len(d["matched_records"]) for d in r["declarations"]))
def drop(i):
 return dict(id=i,kind="output_key",key="probes",records=["ws*"],old="present",new="absent",source="test",reason="test")
run(dict(a,controls=[{"outputs":{"probes":{"x":[1.]}}}]))
run(dict(a,outputs={}),drop("A"),drop("B"))
```

**Clean checks.** Primary changes to value, length, field presence, Boolean or integer type, and added path all yielded `different`. A nested luminosity rename remained `different` under an unmet top-level deletion declaration.

**Unchecked.** The Julia producer, real archives, device floors and gates lay outside this reading assignment.
