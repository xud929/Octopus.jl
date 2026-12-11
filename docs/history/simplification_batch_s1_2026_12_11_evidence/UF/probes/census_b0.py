# UF blast-radius census: every call expression in the given files whose argument text sets b0
# (b0=, b0 =, :b0 =>), printed whole (balanced parentheses), so a reader can see whether the same
# magnet also sets kn[1] / k0 and faces / the dipole fringe.
# run: python3 -I census_b0.py <files...>
import re, sys

pat = re.compile(r"(?<![A-Za-z_.])(:?b0)\s*(=(?!=)|=>)")

def enclosing_call(text, pos):
    depth = 0
    i = pos
    while i > 0:
        i -= 1
        c = text[i]
        if c == ')' or c == ']':
            depth += 1
        elif c == '(' or c == '[':
            if depth == 0:
                break
            depth -= 1
    start = i
    # back up over the callee name
    j = start
    while j > 0 and (text[j - 1].isalnum() or text[j - 1] in "_.{}!"):
        j -= 1
    depth = 0
    k = start
    while k < len(text):
        c = text[k]
        if c in '([':
            depth += 1
        elif c in ')]':
            depth -= 1
            if depth == 0:
                break
        k += 1
    return j, k + 1

for fn in sys.argv[1:]:
    text = open(fn).read()
    seen = set()
    for m in pat.finditer(text):
        line_start = text.rfind('\n', 0, m.start()) + 1
        if text[line_start:m.start()].lstrip().startswith('#'):
            continue
        a, b = enclosing_call(text, m.start())
        if (a, b) in seen:
            continue
        seen.add((a, b))
        lineno = text.count('\n', 0, a) + 1
        call = ' '.join(text[a:b].split())
        if 'bxpy' in call or 'StrongBeam' in call:
            continue
        print(f"{fn}:{lineno}: {call[:400]}")
