"""PYTHONPATH=validation python3 -B compare.py CAPTURE NEW_REPORT

The two API captures are fresh runs of the stage 8 instrument. Compare all
records with the existing reader, independently reconstructing CUDA final
moments at their recorded coordinates for every failed moment comparison.
"""
import csv
import math
from pathlib import Path
import sys
import tomllib

import api_migration_compare as api
import turn_value_distances as distance
import turn_value_preservation as tv


def tree(values):
    # BeamObservers.jl uses a 256-slot binary tree and a serial block fold
    # for these two small beams. Lost particles remain zero slots.
    total = 0.0
    for offset in range(0, len(values), 256):
        block = values[offset:offset + 256]
        block += [0.0] * (256 - len(block))
        while len(block) > 1:
            h = len(block) // 2
            block = [a + b for a, b in zip(block[:h], block[h:])]
        total += block[0]
    return total


def moments(arrays, keys, fold):
    points = list(zip(*arrays, strict=True))
    assert len(points) in (1025, 1153)
    live = [all(map(math.isfinite, p)) for p in points]
    n = sum(live)
    means = [fold([x if ok else 0.0 for x, ok in zip(a, live)]) / n for a in arrays]
    out = {}
    for k in keys:
        indices = [i for i, power in enumerate(k[1:]) for _ in range(int(power))]
        if len(indices) == 1:
            out[k] = means[indices[0]]
        else:
            i, j = indices
            out[k] = fold([(p[i]-means[i])*(p[j]-means[j]) if ok else 0.0
                           for p, ok in zip(points, live)]) / n
    return live, out


def replay(row, folders, writer):
    _, _, beam, key = row['output'].split('/')
    b = int(beam[-1])
    records, series, masks, arrays, alternate, floors = [], [], [], [], [], []
    for folder in folders:
        path = folder / row['record']
        record = tomllib.loads(path.read_text())
        records.append(record)
        binary = path.with_name(f'{path.stem}_final_{b}.bin')
        assert tv.sha(binary) == record['final_hashes'][b-1]
        a = api.arrays(binary, record['precision'])
        cols = record['outputs']['moments'][beam]
        keys = [k for k in cols if k.startswith('m') and k[1:].isdigit()]
        mask, fixed = moments(a, keys, tree)
        assert len(keys) == 27 and all(fixed[k] == cols[k][-1] for k in keys)
        series.append(cols[key])
        alternate.append(moments(a, [key], math.fsum)[1][key])
        floors.append(api.output_floors(record, ())[row['output']])
        masks.append(mask)
        arrays.append(a)
    assert masks[0] == masks[1] and records[0]['initial_hashes'] == records[1]['initial_hashes']
    ds = [abs(x-y) for x, y in zip(*series, strict=True)]
    assert max(ds) == float(row['max_abs'])
    assert float(row['bound']) == 2 * max(floors)
    changed = [sum(live and x != y for live, x, y in zip(masks[0], a, b))
               for a, b in zip(*arrays, strict=True)]
    writer.writerow((row.get('arm','original'), row['record'], beam, key, ds.index(max(ds)),
                     max(ds), row['bound'], ds[-1], abs(alternate[0]-alternate[1]), sum(masks[0]), *changed))


def main(root, out):
    out.mkdir()
    def table(name, fields):
        stream = (out / (name+'.tsv')).open('x')
        streams.append(stream)
        writer = csv.writer(stream,delimiter='\t',lineterminator='\n')
        writer.writerow(fields.split())
        return writer
    streams = []
    cases = table('cases','arm backend record endpoint_max_abs bound compiled_projected configuration exact accepted')
    failures = table('exceptions','arm backend record output max_abs first_floor second_floor bound')
    draws = table('draws','arm backend record beam element rng_id sigma max_abs')
    replayed = table('moments','arm record beam moment peak_turn peak bound final final_fsum live x px y py z pz')
    agreed = True
    for backend in tv.BACKENDS:
        left, right = [root / p / backend / 'api' for p in tv.PASSES]
        for folder in (left, right):
            tv.api_records(folder, backend)
        agreed &= distance.compare_api(left,right,'current',backend,cases,failures,draws)
    for stream in streams:
        stream.flush()
    hist = Path('docs/history')
    for file in (hist/'turn_values_stage0_2026_12_20_evidence/observables.tsv',
                 hist/'turn_values_stage8_2026_12_22_evidence/stage7/exceptions.tsv',out/'exceptions.tsv'):
        for row in csv.DictReader(file.open(),delimiter='\t'):
            if row['backend'] != 'cuda' or not row['output'].startswith('/moments/'):
                continue
            stages = {'control':(7,7),'baseline':(7,8),'repeat':(7,8),'same_tree':(8,8),
                      'original':(0,0),'current':(None,None)}[row.get('arm','original')]
            paths = []
            for j, s in enumerate(stages):
                base = root if s is None else Path(f'result/evidence_store/turn_values_stage{s}_2026_12_{20 if s==0 else 22}')
                paths.append(base / tv.PASSES[0 if row.get('arm') == 'baseline' else j] / 'cuda/api')
            replay(row, paths, replayed)
    for stream in streams:
        stream.close()
    return 0 if agreed else 1


if __name__ == '__main__':
    raise SystemExit(main(*map(Path,sys.argv[1:])))
