#!/usr/bin/env python3
"""Lexical scan of test/ for the deprecated `sigma` keyword (Beam, LumpedRadSpec) reaching a log capture:
@test_logs, collect_test_logs, with_logger, and helpers whose body holds one (wrappers of wrappers too).
Reached directly (the keyword inside the capture), or through a named binding defined in the same testset
(a keyword NamedTuple splatted into Beam/LumpedRadSpec, a function called, transitively).
Values already built outside a capture are listed apart (a capture re-emits only if it constructs again).
Approximate by design: comments and string contents are blanked first; scopes are the innermost @testset."""
import re, sys, os, bisect

def skip_string(s, i):
    q = s[i]; n = len(s)
    triple = s.startswith(q * 3, i)
    j = i + (3 if triple else 1)
    while j < n:
        c = s[j]
        if c == '\\': j += 2; continue
        if c == '$' and j + 1 < n and s[j + 1] == '(':
            j = skip_paren(s, j + 1); continue
        if triple:
            if s.startswith(q * 3, j): return j + 3
        elif c == q: return j + 1
        j += 1
    return n

def skip_paren(s, i):
    depth = 0; j = i; n = len(s)
    while j < n:
        c = s[j]
        if c in '"`': j = skip_string(s, j); continue
        if c == '(': depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0: return j + 1
        j += 1
    return n

def blank(s):
    out = list(s); n = len(s); i = 0; prev = ''
    def clear(a, b):
        for k in range(a, min(b, n)):
            if out[k] != '\n': out[k] = ' '
    while i < n:
        c = s[i]
        if c == '#':
            if i + 1 < n and s[i + 1] == '=':
                d = 1; j = i + 2
                while j < n and d:
                    if s.startswith('#=', j): d += 1; j += 2
                    elif s.startswith('=#', j): d -= 1; j += 2
                    else: j += 1
                clear(i, j); i = j; continue
            j = s.find('\n', i); j = n if j < 0 else j
            clear(i, j); i = j; continue
        if c in '"`':
            j = skip_string(s, i); clear(i, j); i = j; prev = '"'; continue
        if c == "'":
            if prev and (prev.isalnum() or prev in ")]}_'!\"."):
                i += 1; prev = "'"; continue
            j = i + 1
            j = j + 2 if (j < n and s[j] == '\\') else j + 1
            while j < n and s[j] not in "'\n": j += 1
            j += 1; clear(i, j); i = j; prev = "'"; continue
        if not c.isspace(): prev = c
        i += 1
    return ''.join(out)

OPEN_ALWAYS = {'begin', 'let', 'do', 'function', 'try', 'quote', 'struct', 'macro', 'module', 'baremodule'}
OPEN_STMT = {'for', 'if', 'while'}
TOK = re.compile(r'@?[^\W\d][\w!]*|[()\[\]{}]|\n', re.UNICODE)
CONT = set(',=([{+-*/|&\\<>~^%?')

class Parsed:
    def __init__(self, path):
        self.path = path
        self.src = open(path, encoding='utf-8').read()
        self.code = blank(self.src)
        self.line_starts = [0] + [m.end() for m in re.finditer('\n', self.src)]
        self.kind, self.start, self.end, self.nameb, self.parent = [], [], [], [], []
        self.macro_regions = []   # (macro, start, end)
        self.parse()

    def line(self, p): return bisect.bisect_right(self.line_starts, p)

    def prev_sig(self, p):
        j = p - 1
        while j >= 0 and self.code[j] in ' \t\r': j -= 1
        return self.code[j] if j >= 0 else ''

    def push(self, stack, k, p, nb):
        fid = len(self.kind)
        self.kind.append(k); self.start.append(p); self.end.append(len(self.code)); self.nameb.append(nb)
        self.parent.append(stack[-1] if stack else -1); stack.append(fid)

    def parse(self):
        code = self.code; stack = []; pending = []; last_brace = (-1, '')
        for m in TOK.finditer(code):
            t = m.group(); p = m.start()
            if t == '\n':
                ps = self.prev_sig(p)
                for r in list(pending):
                    if r[3] is None and r[2] == len(stack) and ps not in CONT and ps != '':
                        self.macro_regions.append((r[0], r[1], p)); pending.remove(r)
                continue
            if t in '([{':
                nb = ''
                if t in '({' and code[p - 1:p] not in (' ', '\t', '\n', ''):
                    nm = re.search(r'([\w!.]+)$', code[max(0, p - 80):p]); nb = nm.group(1) if nm else ''
                    if t == '(' and code[p - 1] == '}' and last_brace[0] == p: nb = last_brace[1]
                self.push(stack, t, p, nb); continue
            if t in ')]}':
                if stack and self.kind[stack[-1]] in '([{':
                    fid = stack.pop(); self.end[fid] = p + 1
                    if t == '}': last_brace = (p + 1, self.nameb[fid])
                    for r in list(pending):
                        if r[3] == self.start[fid]:
                            self.macro_regions.append((r[0], r[1], p + 1)); pending.remove(r)
                continue
            if t.startswith('@'):
                if t in ('@test_logs', '@testset'):
                    paren = m.end() if code[m.end():m.end() + 1] == '(' else None
                    pending.append([t, p, len(stack), paren])
                continue
            pc = code[p - 1:p]
            if pc in ('.', ':'): continue
            top = self.kind[stack[-1]] if stack else None
            if t == 'end':
                if top in ('(', '[', '{'): continue
                if stack:
                    fid = stack.pop(); self.end[fid] = m.end()
                continue
            if t in OPEN_ALWAYS or (t in OPEN_STMT and top not in ('(', '[', '{')) or \
               (t in ('abstract', 'primitive') and re.match(r'\s+type\b', code[m.end():m.end() + 8])):
                self.push(stack, t, p, '')
        for r in pending: self.macro_regions.append((r[0], r[1], len(code)))
        self.unclosed = len(stack)

    def innermost(self, p):
        i = bisect.bisect_right(self.start, p) - 1
        while i >= 0 and not (self.start[i] <= p < self.end[i]): i -= 1
        return i

    def chain(self, p):
        out = []; i = self.innermost(p)
        while i >= 0:
            out.append(i); i = self.parent[i]
        return out

    def frame_starting(self, s):
        i = bisect.bisect_left(self.start, s)
        return i if i < len(self.start) and self.start[i] == s else -1

def call_region(P, name_pos, paren_pos):
    """a call `name(...)` [do ... end]: from the name to the paren's end, then through a do-block"""
    fid = P.frame_starting(paren_pos)
    if fid < 0: return None
    e = P.end[fid]
    m = re.match(r'[ \t]*do\b', P.code[e:e + 40])
    if m:
        did = P.frame_starting(e + m.group().index('do'))
        if did >= 0: e = P.end[did]
    return (name_pos, e)

def statement_prefix(P, p):
    """the text of p's statement before its outermost bracket (that bracket's callee included)"""
    ch = P.chain(p); q = p
    for fid in ch:
        if P.kind[fid] in '([{': q = P.start[fid]
        else: break
    ls = P.line_starts[P.line(q) - 1]
    pre = P.code[ls:q]
    # a statement continued from the previous line (it ended with '=')
    if re.fullmatch(r'\s*', pre) and ls > 0:
        pls = P.line_starts[max(P.line(q) - 2, 0)]
        prevline = P.code[pls:ls - 1]
        if prevline.rstrip().endswith('='): pre = prevline.rstrip() + ' '
    return pre, q, ch

ARGS = r'\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)'
def binding(P, p):
    pre, q, ch = statement_prefix(P, p)
    m = re.match(r'^\s*(?:local\s+)?([\w!]+)\s*=\s*(?:' + ARGS + r'|[\w!]+)\s*->\s*([\w.!]*)\s*$', pre)
    if m: return ('func', m.group(1))
    m = re.match(r'^\s*(?:local\s+|function\s+)?([\w!]+)\s*' + ARGS + r'\s*(?:where\s*\{[^}]*\}\s*)?=\s*([\w.!]*)\s*$', pre)
    if m: return ('func', m.group(1))
    m = re.match(r'^\s*(?:local\s+|const\s+|global\s+)?([\w!]+)\s*=\s*([\w.!]*)\s*$', pre)
    if m: return ('value', m.group(1))
    for fid in ch:   # inside a long-form function body
        if P.kind[fid] == 'function':
            mm = re.match(r'function\s+([\w!.]+)', P.code[P.start[fid]:P.start[fid] + 120])
            if mm: return ('func', mm.group(1).split('.')[-1])
    return (None, None)

def callee(P, p):
    for fid in P.chain(p):
        if P.kind[fid] == '(':
            return P.nameb[fid].split('.')[-1]
        if P.kind[fid] in '[{': continue
        break
    return None

def testset_of(P, p):
    best = None
    for (mac, s, e) in P.macro_regions:
        if mac == '@testset' and s <= p < e and (best is None or s > best[0]): best = (s, e)
    return best

def title(P, ts):
    if ts is None: return '(file level)'
    m = re.match(r'@testset\s*(?:"((?:[^"\\]|\\.)*)"|(\w+))', P.src[ts[0]:ts[0] + 400])
    return (m.group(1) or m.group(2)) if m else P.src[ts[0]:ts[0] + 60]

CAPTURE_CALLS = {'collect_test_logs', 'with_logger'}
SIGMA = re.compile(r'(?<![\w.:])sigma\s*=(?!=)|(?<=[;,])\s*sigma\s*(?=[,)])')
TARGETS = {'Beam', 'LumpedRadSpec'}

def captures(P):
    """capture regions: (kind, start, end)"""
    regs = [('@test_logs', s, e) for (mac, s, e) in P.macro_regions if mac == '@test_logs']
    names = set(CAPTURE_CALLS); wrappers = {}
    for _ in range(4):   # wrappers of wrappers
        new = False
        for m in re.finditer(r'(?<![\w.])(?:[\w!]+\.)*([\w!]+)\(', P.code):
            nm = m.group(1); p = m.start()
            if nm in names:
                pre = P.code[max(0, p - 9):p]
                if pre.endswith('function '): continue
                r = call_region(P, p, m.end() - 1)
                if r and (nm, r[0], r[1]) not in [(k, s, e) for (k, s, e) in regs]:
                    regs.append((nm, r[0], r[1]))
        # helpers whose definition holds a capture
        for (k, s, e) in list(regs):
            kind, nm = binding(P, s)
            if kind == 'func' and nm not in names and nm not in ('testset',):
                names.add(nm); wrappers[nm] = (k, P.line(s)); new = True
        if not new: break
    return regs, wrappers

def in_regions(regs, p):
    return [r for r in regs if r[1] <= p < r[2]]

def scan(path):
    P = Parsed(path); regs, wrappers = captures(P); hits = []; built = []
    # the seeds: every sigma keyword (or shorthand) occurrence
    tainted = []   # (kind, name, scope, def_pos, origin_line, via)
    for m in SIGMA.finditer(P.code):
        p = m.start() + m.group().index('sigma')
        c = callee(P, p)
        inside = in_regions(regs, p)
        if c in TARGETS and inside:
            hits.append(('direct', inside, p, P.line(p), c)); continue
        kind, nm = binding(P, p)
        if c in TARGETS:
            if kind == 'func': tainted.append(('func', nm, testset_of(P, p), p, P.line(p), c))
            elif kind == 'value': built.append((nm, testset_of(P, p), p, P.line(p), c))
        elif c in ('', 'merge', None) or c is None:
            if kind == 'value': tainted.append(('kwtuple', nm, testset_of(P, p), p, P.line(p), 'tuple'))
            elif kind == 'func': tainted.append(('func?', nm, testset_of(P, p), p, P.line(p), 'tuple'))
            elif inside: hits.append(('direct-untyped', inside, p, P.line(p), c))
        elif inside:
            hits.append(('direct-other', inside, p, P.line(p), c))
    seen = set((t[0], t[1], t[2]) for t in tainted)
    k = 0
    while k < len(tainted):
        tk, nm, scope, dpos, oline, via = tainted[k]; k += 1
        lo, hi = scope if scope else (0, len(P.code))
        pat = re.compile(r'(?<![\w.:])' + re.escape(nm) + (r'\s*\.\.\.' if tk == 'kwtuple' else r'\s*\('))
        for m in pat.finditer(P.code, lo, hi):
            p = m.start()
            if p <= dpos: continue
            inside = in_regions(regs, p)
            c = callee(P, p) if tk == 'kwtuple' else 'call'
            if tk == 'kwtuple' and c not in TARGETS and c not in ('', 'merge', None):
                # splat into another call (a helper): count it as reaching that call
                if inside: hits.append(('kwtuple->' + str(c), inside, p, P.line(p), f'{nm} (sigma at line {oline})'))
                continue
            if inside and (tk != 'kwtuple' or c in TARGETS):
                hits.append((tk + ':' + nm, inside, p, P.line(p), f'sigma at line {oline}')); continue
            kind2, nm2 = binding(P, p)
            if nm2 is None or nm2 == nm: continue
            if tk == 'kwtuple' and c in ('', 'merge', None): newk = 'kwtuple' if kind2 == 'value' else 'func?'
            else: newk = 'func' if kind2 == 'func' else None
            if newk is None:
                built.append((nm2, testset_of(P, p), p, P.line(p), f'{nm} (sigma at line {oline})')); continue
            key = (newk, nm2, testset_of(P, p))
            if key in seen: continue
            seen.add(key); tainted.append((newk, nm2, testset_of(P, p), p, oline, nm))
    # values built with sigma outside a capture and referenced inside one (re-emit only if reconstructed)
    possible = []
    for (nm, scope, dpos, oline, via) in built:
        lo, hi = scope if scope else (0, len(P.code))
        for m in re.finditer(r'(?<![\w.:])' + re.escape(nm) + r'(?![\w!])', P.code[lo:hi]):
            p = lo + m.start()
            if p <= dpos: continue
            inside = in_regions(regs, p)
            if inside: possible.append((nm, inside, p, P.line(p), f'built at line {oline} via {via}'))
    return P, regs, wrappers, hits, possible, tainted

def classify(P, reg):
    k, s, e = reg
    txt = P.src[s:e]; after = P.src[e:e + 400]
    head = txt.split('\n')[0][:150]
    if k == '@test_logs':
        strict = not re.search(r'match_mode\s*=\s*:any', txt)
        pins = bool(re.search(r'deprecat|sigma', txt[:txt.find('\n') if '\n' in txt else len(txt)], re.I)) or \
               bool(re.search(r'\(:warn,\s*r?"[^"]*(deprecat|sigma)', txt, re.I))
        lvl = re.search(r'min_level\s*=\s*([\w.]+)', txt)
        return ('strict' if strict else 'match_mode=:any') + (', pins the deprecation' if pins else '') + \
               (f', min_level={lvl.group(1)}' if lvl else ''), head
    pins = bool(re.search(r'deprecat', txt + after, re.I))
    return f'{k} (reads its logs; deprecation named nearby: {pins})', head

def main(paths, label):
    total = 0
    for path in paths:
        P, regs, wrappers, hits, possible, tainted = scan(path)
        rel = os.path.relpath(path, label) if label else path
        n_sig = len(list(SIGMA.finditer(P.code)))
        print(f'== {rel}: sigma keyword occurrences {n_sig}; capture regions {len(regs)}; '
              f'wrappers {sorted(wrappers)}; unclosed frames {P.unclosed}')
        seen = set()
        for h in sorted(hits, key=lambda h: h[2]):
            how, inside, p, ln, via = h
            reg = max(inside, key=lambda r: r[1]); key = (reg[1], ln)
            if key in seen: continue
            seen.add(key); total += 1
            cls, head = classify(P, reg)
            ts = title(P, testset_of(P, p))
            print(f'  HIT {rel}:{ln} [{how}; {via}] in {reg[0]} at line {P.line(reg[1])} ({cls})')
            print(f'      testset: {ts[:150]}')
            print(f'      capture: {head.strip()}')
        for (nm, inside, p, ln, via) in possible:
            reg = max(inside, key=lambda r: r[1])
            cls, head = classify(P, reg)
            print(f'  VALUE {rel}:{ln} `{nm}` ({via}) referenced in {reg[0]} at line {P.line(reg[1])} ({cls})')
    print(f'TOTAL HITS {total}')

if __name__ == '__main__':
    label = os.environ.get('SCAN_ROOT', '')
    main(sys.argv[1:], label)
