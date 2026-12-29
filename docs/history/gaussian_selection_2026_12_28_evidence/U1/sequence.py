"""python3 sequence.py host_sequence.txt. Summarize rotated H blocks.
Durations in ms. Center on each variant/fixture's fastest round median.
Directionality is descriptive and subject to selection bias. For attribution,
compare each component at the same samples, including the slowest full block.
"""
import csv
import re
from collections import defaultdict,Counter
from statistics import median
from sys import argv

def read(path):
    lines=open(path).read().splitlines()
    assert any(l.startswith('# COMPLETE ') for l in lines)
    mode=next(l.split()[-1] for l in lines if l.startswith('# COMPLETE '))
    header=next(l[2:] for l in lines if l.startswith('# TRACE,'))
    trace=csv.DictReader([header]+[l for l in lines if l.startswith('TRACE,')])
    blocks=defaultdict(lambda:defaultdict(list))
    for row in trace:
        block=int(row["round"]),row["variant"]
        f=int(row["fixture"])
        fields={k:float(v) for k,v in row.items() if k not in ("TRACE","variant","turn_cpus") and v!="-"}
        if mode=="detail":
            fields['outside']=fields['wall_ms']-fields['kick_ms']
            fields['reduce_less_kick']=fields['reduction_ms']-fields['kick_ms']
            fields['other']=fields['wall_ms']-sum(fields[k+'_ms'] for k in ('setup','upload','launch','reduction','gap'))
        cpus=row['turn_cpus'].replace(':','/').split('/') if mode=="detail" else []
        cpus=[row["cpu_start"]]+cpus+[row["cpu_end"]]
        fields['moves']=sum(x!=y for x,y in zip(cpus,cpus[1:]))
        blocks[block][f].append(fields)
    rounds,variants=re.search(r'; rounds (\d+); variants ([^\n]*)','\n'.join(lines)).groups()
    variants=variants.split(', ')
    expected=[(r,variants[(i+r-1)%len(variants)]) for r in range(1,int(rounds)+1) for i in range(len(variants))]
    assert list(blocks)==expected
    fixtures=list(next(iter(blocks.values())))
    assert len(fixtures)==6
    for block,group in blocks.items():
        assert list(group)==fixtures
        for f,rows in group.items():
            assert [row['i'] for row in rows]==list(range(1,8))
    assert sum(l.startswith("# receipt 10 ") for l in lines)==len(blocks)*len(fixtures)
    hashes=defaultdict(set)
    counts=Counter()
    for l in lines:
        m=re.match(r'round (\d+) (\w+) .*?px hash ([\da-f]+);',l)
        if m:
            r,v,h=m.groups()
            counts[int(r),v]+=1
            hashes[v,counts[int(r),v]].add(h)
    assert counts==Counter({b:len(fixtures) for b in expected})
    assert all(len(h)==1 for h in hashes.values())
    return mode,blocks,fixtures

def summarize(path):
    mode,blocks,fixtures=read(path)
    flat=[v for g in blocks.values() for arm in g.values() for v in arm]
    print("mode",mode,"blocks",len(blocks),"fixtures",len(fixtures),"calls",len(flat))
    print("caller moved at a sampled boundary",sum(x["moves"]>0 for x in flat),
          "nonzero jit",sum(x["jit_ms"]>0 for x in flat),"nonzero gc",sum(x["gc_ms"]>0 for x in flat))
    keys=["wall_ms","cpu_ms","kHz0","C6_count","C6_us"]
    if mode=="detail":
        keys+=["kick_ms","outside","setup_ms","upload_ms","launch_ms","reduce_less_kick","gap_ms","other","median_excess_ms"]
    allmed={(r,v,f):{k:median(w[k] for w in arm) for k in keys}
            for (r,v),g in blocks.items() for f,arm in g.items()}
    target="outside" if mode=="detail" else "wall_ms"
    low={(v,f):min((m for (rr,vv,ff),m in allmed.items() if vv==v and ff==f),key=lambda x:x[target])
         for _,v in blocks for f in fixtures}
    print("Block medians across six fixtures. delta columns are paired differences from the same fixture and variant at minimum",target)
    print("round variant moved_calls median_startcpu median_kHz0",target,*["delta_"+k for k in keys])
    for (r,v),g in blocks.items():
        arm=[w for x in g.values() for w in x]
        vals=[median(allmed[r,v,f][k]-low[v,f][k] for f in fixtures) for k in keys]
        print(r,v,sum(w['moves']>0 for w in arm),median(w['cpu_start'] for w in arm),
              median(w["kHz0"] for w in arm),f"{median(w[target] for w in arm):.3f}",
              " ".join(f"{w:.3f}" for w in vals))
    if mode=='detail':
        print("wall minus kick, same-call measurements by caller CPU")
        print("initial CPU | moves seen | n | min ms | median ms | max ms")
        for c in sorted({int(w['cpu_start']) for w in flat}):
            for moved in (False,True):
                sel=[w['outside'] for w in flat if w['cpu_start']==c and (w['moves']>0)==moved]
                if sel: print(c,moved,len(sel),*(f"{x:.3f}" for x in (min(sel),median(sel),max(sel))))
        print("largest wall minus kick | round variant fixture i cpu_ms kHz0 moves outside kick setup upload launch reduce_less_kick gap other max_excess")
        detail=("fixture","i","cpu_ms","kHz0","moves","outside","kick_ms","setup_ms","upload_ms","launch_ms","reduce_less_kick","gap_ms","other","max_excess_ms")
        for r,v,w in sorted(((r,v,w) for (r,v),g in blocks.items() for arm in g.values() for w in arm),key=lambda x:-x[2]['outside'])[:10]:
            print(r,v,*[f"{w[k]:.3f}" for k in detail])

if __name__=="__main__":
    summarize(argv[1])
