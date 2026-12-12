# copy_evidence.py <out dir> <src>=<name> ...: copy run outputs into the committed evidence, each line's terminal escape
# sequences, other control characters (but tab) and trailing whitespace removed (the suite's control-character sweep
# and the whitespace check read committed files), and the size checked against the brief's 125 kB.
import os, re, sys
out_dir = sys.argv[1]
ansi = re.compile(r'\x1b\[[0-9;?]*[A-Za-z]')
ctrl = re.compile(r'[\x00-\x08\x0b-\x1f\x7f]')
for arg in sys.argv[2:]:
    src, name = arg.split('=', 1)
    text = open(src, encoding='utf-8', errors='replace').read()
    lines = [ctrl.sub('', ansi.sub('', l)).rstrip() for l in text.split('\n')]
    body = '\n'.join(lines).rstrip('\n') + '\n'
    dst = os.path.join(out_dir, name)
    open(dst, 'w', encoding='utf-8').write(body)
    size = os.path.getsize(dst)
    print(f"{name}: {size} bytes" + ("  OVER 125 kB" if size > 125 * 1024 else ""))
