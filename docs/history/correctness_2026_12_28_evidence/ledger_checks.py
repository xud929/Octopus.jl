from pathlib import Path
from subprocess import check_output
import re
D=Path(__file__).parent
def git(*args):return check_output(['git',*args],text=True)
for p in ('docs/todo.md','docs/history/audit_correctness_2026_12_28.md','docs/history/correctness_2026_12_28_evidence/README.md'):
    f=Path(p)
    for url in re.findall(r'\]\(([^)]+)\)',f.read_text()):
        if url.startswith(('https:','#')):continue
        assert (f.parent/url.split('#')[0]).exists(),(p,url)
old=git('show','36b78dd4:docs/history/todo_ledger_archive.md')
new=Path('docs/history/todo_ledger_archive.md').read_text()
assert new.startswith(old)
opening=git('show','36b78dd4:docs/todo.md')
current=Path('docs/todo.md').read_text()
def titles(text):
    return {ln.split(' | ')[0][2:] for ln in text.splitlines() if ln.startswith('| ') and not ln.startswith('| item ')}
source='\n'.join(p.read_text() for p in Path('src').rglob('*.jl'))
used={s for s in titles(opening) if s in source}
assert used<=titles(current)
assert current.split('## Open questions from studies')[1]==opening.split('## Open questions from studies')[1]
print('Table rows',len(titles(opening)),len(titles(current)),'study questions unchanged',current.split('## Open questions from studies')[1].count('\n- **'))
print('All old archive text intact. Titles referenced under src and retained',len(used))
for s in sorted(used):print(s)
