"""Tabulate endpoint and auxiliary misses without changing the criteria."""
import csv,sys
from pathlib import Path
from collections import Counter
def rows(p):
    with p.open() as f:
        return list(csv.DictReader(f,delimiter="\t"))
root=Path(sys.argv[1])
for name in ("stage7","stage0"):
    d=root/name
    cases=rows(d/"cases.tsv")
    exc=rows(d/"exceptions.tsv")
    for b in ("cpu","cuda"):
        a=[x for x in cases if x["backend"]==b and x["arm"] in ("repeat","baseline")]
        errors=[x for x in exc if x["backend"]==b and x["arm"] in ("repeat","baseline")]
        misses=[x for x in a if float(x["endpoint_max_abs"])>float(x["bound"])]
        print(name,b,len(a),"endpoint misses",len(misses),"records",len(set(x["record"] for x in misses)))
        print("exceptions",len(errors),"records",len(set(x["record"] for x in errors)),Counter(x["output"].split('/')[1] for x in errors if '/' in x["output"]))
        if name=="stage7":
            assert not misses and set(x["configuration"] for x in a)=={"equal"}
            assert all(x["output"].startswith("/pic_mesh_cells/" if b=="cpu" else "/moments/") for x in errors)
            if errors:
                print("largest absolute",max(errors,key=lambda x:float(x["max_abs"])))
                for x in errors:
                    if float(x["bound"]): print(x["record"],x["output"],"ratio",float(x["max_abs"])/float(x["bound"]))
        else:
            assert all("Float32" in x["record"] for x in misses)
