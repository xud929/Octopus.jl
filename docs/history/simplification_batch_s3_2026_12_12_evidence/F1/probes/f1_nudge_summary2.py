# python3 -I f1_nudge_summary2.py <census2 outputs...> (unit F1, 2026-12-12): f1_nudge_summary.py for f1_nudge_census2.jl (the large
# step both ways; its one-sided reading at the floor 32 beside it): the distribution of the nudge statistic, per file:
# for each floor s the largest |log2(ratio) - 140| over the pairs with lambda >= s, its row, the rows with a silent pair,
# the rows a tolerance would mark (2^-30, 2^-20, 2^-10), the times; a narrowed file's rows listed with their reading.
import re, sys, math

FLOORS = (0, 16, 24, 32, 48, 64)
TOLS = (2.0 ** -30, 2.0 ** -20, 2.0 ** -10)


def parse(path):
    rows = []
    for line in open(path):
        if line.startswith('#') or '|' not in line:
            continue
        if ' | THREW ' in line:
            label, threw = line.split(' | THREW ', 1)
            rows.append(dict(label=label.strip(), threw=threw.strip()))
            continue
        # a label may hold ' | ' itself: the six fields after it are fixed (seven with a narrowed run's call count),
        # so split from the right
        allp = [p.strip() for p in line.rstrip('\n').split(' | ')]
        calls = None
        if allp[-1].startswith('narrowed calls'):
            calls = int(allp[-1].split()[-1])
            allp = allp[:-1]
        label = ' | '.join(allp[:-7]).strip()
        parts = [label] + allp[-7:]
        one = parts.pop(3)
        head = parts[1].split()
        r = dict(label=label, turns=int(head[0]), n=int(head[1]), pairs=int(head[2]), cells={}, calls=calls)
        m1 = re.match(r'one-sided s32: (\d+) (\S+) (\d+)', one)
        r['one'] = None if m1 is None else (int(m1.group(1)), math.inf if m1.group(2) == 'Inf' else float(m1.group(2)), int(m1.group(3)))
        if parts[2] != 'no survivor':
            for cell in parts[2].split(' ; '):
                m = re.match(r's(\d+): (\d+) (\S+) (\d+)', cell)
                s, cnt, worst, sil = int(m.group(1)), int(m.group(2)), m.group(3), int(m.group(4))
                r['cells'][s] = (cnt, math.inf if worst == 'Inf' else float(worst), sil)
        r['minbad'] = parts[3].split()[1]
        r['gap'] = parts[4].split()[1]
        t = [float(x) for x in parts[5].split()]
        r['t_ref'], r['t_nudge'], r['t_512'], r['t_old'] = t
        r['old'] = parts[6]
        rows.append(r)
    return rows


for path in sys.argv[1:]:
    rows = parse(path)
    print(f'== {path.split("/")[-1]}: {len(rows)} rows')
    threw = [r for r in rows if 'threw' in r]
    for r in threw:
        print(f'   THREW {r["label"]}: {r["threw"][:200]}')
    ok = [r for r in rows if 'threw' not in r and r['cells']]
    nosurv = [r for r in rows if 'threw' not in r and not r['cells']]
    for r in nosurv:
        print(f'   no survivor: {r["label"]}')
    for s in FLOORS:
        worst = max(ok, key=lambda r: r['cells'][s][1])
        judged = sum(r['cells'][s][0] for r in ok)
        zero = [r['label'] for r in ok if r['cells'][s][0] == 0]
        silent = [r['label'] for r in ok if r['cells'][s][2] > 0]
        marks = {t: sum(1 for r in ok if r['cells'][s][1] > t) for t in TOLS}
        print(f'   floor {s:2d}: {judged} judged pairs over {len(ok)} rows; largest dev {worst["cells"][s][1]:.3g} ({worst["label"]}); '
              f'rows with no judged pair {len(zero)}; rows with a silent pair {len(silent)}; rows above 2^-30 / 2^-20 / 2^-10: '
              + ' / '.join(str(marks[t]) for t in TOLS))
        if zero and s in (24, 32, 48):
            print(f'      no judged pair at floor {s}: ' + '; '.join(zero[:10]))
    ones = [r for r in ok if r['one'] is not None]
    if ones:
        w1 = max(ones, key=lambda r: r['one'][1])
        print(f'   the one-sided large step at floor 32: largest dev {w1["one"][1]:.3g} ({w1["label"]}); rows above 2^-20: '
              f'{sum(1 for r in ones if r["one"][1] > 2.0 ** -20)}')
    # the distribution at floor 32: log2 of the worst dev per row
    hist = {}
    for r in ok:
        d = r['cells'][32][1]
        b = 'inf' if math.isinf(d) else ('0' if d == 0 else str(math.floor(math.log2(d))))
        hist[b] = hist.get(b, 0) + 1
    keys = sorted((k for k in hist if k not in ('inf', '0')), key=int)
    print('   floor 32, rows by floor(log2(largest dev)): ' + ', '.join(f'{k}: {hist[k]}' for k in (['0'] if '0' in hist else []) + keys + (['inf'] if 'inf' in hist else [])))
    top = sorted(ok, key=lambda r: -r['cells'][32][1])[:8]
    print('   floor 32, the largest eight: ' + '; '.join(f'{r["label"]} {r["cells"][32][1]:.3g} (minbad {r["minbad"]})' for r in top))
    tn = sum(r['t_nudge'] + r['t_512'] for r in ok)
    to = sum(r['t_old'] for r in ok)
    tr = sum(r['t_ref'] for r in ok)
    slow = sorted(ok, key=lambda r: -(r['t_nudge'] + r['t_512']))[:5]
    print(f'   times: nudge + 512-bit {tn:.1f} s, the current check {to:.1f} s, the reference runs {tr:.1f} s; slowest: '
          + '; '.join(f'{r["label"]} {r["t_nudge"] + r["t_512"]:.1f} s' for r in slow))
    notv = [r for r in ok if r['old'] != 'verified']
    print(f'   the current check: {len(ok) - len(notv)} verified, {len(notv)} not')
    if 'genuine' not in path:
        if any(r['calls'] is not None for r in ok):
            reach = [r for r in ok if r['calls']]
            caught = {t: [r for r in reach if r['cells'][32][1] > t] for t in TOLS}
            missed = [r for r in reach if r['cells'][32][1] <= 2.0 ** -20]
            marked = [r for r in ok if not r['calls'] and r['cells'][32][1] > 2.0 ** -20]
            print(f'   rows reaching the narrowed function: {len(reach)} of {len(ok)}; caught at floor 32 above 2^-30 / 2^-20 / '
                  '2^-10: ' + ' / '.join(str(len(caught[t])) for t in TOLS) + f'; reached and missed at 2^-20: {len(missed)}; '
                  f'not reached and marked: {len(marked)}')
            for r in missed:
                print(f'      MISSED {r["label"]}: calls {r["calls"]}, largest dev {r["cells"][32][1]:.3g} '
                      f'(at floor 0: {r["cells"][0][1]:.3g})')
            devs = sorted(r['cells'][32][1] for r in caught[2.0 ** -20])
            if devs:
                print(f'   caught rows: the smallest largest-dev {devs[0]:.3g}, silent pairs in '
                      f'{sum(1 for r in caught[2.0 ** -20] if r["cells"][32][2] > 0)} of {len(devs)}')
        print('   rows (floor 32: judged, largest dev, silent | current check | narrowed calls):')
        for r in ok:
            c = r['cells'][32]
            print(f'      {r["label"][:90]:90s} {c[0]:4d} {c[1]:9.3g} {c[2]:3d} | {r["old"][:12]} | {r["calls"]}')
