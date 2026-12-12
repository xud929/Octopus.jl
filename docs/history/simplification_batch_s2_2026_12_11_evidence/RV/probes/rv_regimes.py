# python3 -I rv_regimes.py <repo root> (reviewer RV, 2026-12-12): the regime literals of every `DeclaredClass("...")` call
# under src/, read with the suite's own regular expression (`rounding_declared_regimes`, test/suite/common.jl), and
# their count against the suite's floor (`@test length(regimes) >= 12`, common.jl:486).
import glob, os, re, sys

root = sys.argv[1]
found = {}
for f in sorted(glob.glob(os.path.join(root, 'src', '**', '*.jl'), recursive=True)):
    text = open(f).read()
    for m in re.finditer(r'DeclaredClass\(\s*"((?:[^"\\]|\\.)*)"', text):
        found.setdefault(m.group(1), os.path.relpath(f, root))
for regime, f in sorted(found.items()):
    print(f'{f} | {regime}')
floor = re.search(r'@test length\(regimes\) >= (\d+)', open(os.path.join(root, 'test', 'suite', 'common.jl')).read())
print(f'# {len(found)} distinct regime literals; the suite asserts >= {floor.group(1) if floor else "?"}')
