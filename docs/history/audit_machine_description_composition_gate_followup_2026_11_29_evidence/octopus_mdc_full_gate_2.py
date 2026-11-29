import datetime, errno, fcntl, hashlib, json, os, pty, re, struct, subprocess, sys, termios
from pathlib import Path

root=Path.cwd()
out=root/'docs/history/audit_machine_description_composition_gate_followup_2026_11_29_evidence'
assert out.is_dir()
receipt=out/'full_gate_receipt.json'
assert not receipt.exists()
command=['julia','--project=.','--threads=4','-e','using Pkg; Pkg.test(julia_args=["--threads=4"])']
paths=subprocess.check_output(['git','ls-files','--cached','--others','--exclude-standard','-z']).decode().split('\0')
# The first gate's completed evidence is now frozen input too, including
# verbatim .log files ignored by the original checkout's index.
paths.extend(str(p.relative_to(root)) for p in (root/'docs/history/audit_machine_description_composition_2026_11_29_evidence').rglob('*') if p.is_file())
paths=sorted({p for p in paths if p and (root/p).is_file() and not p.startswith(str(out.relative_to(root))+'/')})
def digest(p): return hashlib.sha256((root/p).read_bytes()).hexdigest()
frozen={p:digest(p) for p in paths}
manifest=''.join(f'{v}  {p}\n' for p,v in frozen.items())
with (out/'gate_tree.sha256').open('x') as io: io.write(manifest)
state=dict(command=command,lane='full',julia_threads=4,started_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),baseline_head=subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip(),input_manifest_sha256=hashlib.sha256(manifest.encode()).hexdigest(),input_file_count=len(frozen),input_exclusion='Only this indexed evidence directory: gate outputs are generated records, not changing source/test/example/document inputs.',status='running',cuda='unavailable: no device nodes; see device_probe.json; no CUDA check counts as passed',environment={k:os.environ[k] for k in ('JULIA_DEPOT_PATH','JULIA_NUM_THREADS','JULIA_THREAD_SLEEP_THRESHOLD','OPENBLAS_NUM_THREADS') if k in os.environ})
def save(): receipt.write_text(json.dumps(state,indent=2)+'\n')
save()
print('FULL GATE START',state['started_utc'],'manifest',state['input_manifest_sha256'],flush=True)
master,slave=pty.openpty()
fcntl.ioctl(slave,termios.TIOCSWINSZ,struct.pack('HHHH',50,240,0,0))
process=subprocess.Popen(command,stdin=subprocess.DEVNULL,stdout=slave,stderr=slave,start_new_session=True)
os.close(slave)
with (out/'full_gate.log').open('xb') as log:
    while True:
        try: chunk=os.read(master,65536)
        except OSError as e:
            if e.errno==errno.EIO: break
            raise
        if not chunk: break
        log.write(chunk)
        log.flush()
os.close(master)
code=process.wait()
changed=[p for p,v in frozen.items() if not (root/p).is_file() or digest(p)!=v]
state.update(exit_code=code,finished_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),input_changes=changed,status='passed' if code==0 and not changed else 'failed')
raw=(out/'full_gate.log').read_text(errors='replace')
text=re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]','',raw).replace('\r','')
lines=text.splitlines()
blocks=[]
counts=[]
for i,line in enumerate(lines[:-1]):
    if line.startswith('Test Summary:') and '|' in line:
        j=i+1
        while j<len(lines) and '|' in lines[j] and not lines[j].startswith('Test Summary:'):
            blocks.append(line+'\n'+lines[j])
            header=line.split('|',1)[1]
            row=lines[j].split('|',1)[1]
            count=dict(name=lines[j].split('|',1)[0].strip())
            start=0
            for m in re.finditer(r'Pass|Fail|Error|Broken|Total',header):
                value=row[start:m.end()].strip()
                count[m.group()]=int(value) if value.isdigit() else None
                start=m.end()
            counts.append(count)
            j+=1
(out/'full_gate_test_summaries.txt').write_text('\n\n'.join(blocks)+'\n')
broken=[c for c in counts if c.get('Broken')]
announcements=[l for l in lines if re.search(r'\b(skipped|skip|not run|not requested|no cuda|opt.in)\b',l,re.I)]
skips=['# Full-gate skipped and expected-broken checks','',f'Gate exit code: {code}. See full_gate.log for original context.','', 'Summary rows with a nonzero Broken count (Julia uses this column for both explicit skips and expected-broken assertions):','']
for c in broken: skips.append(f'- {c["name"]}: {c["Broken"]} Broken/skipped; recorded row '+json.dumps(c,sort_keys=True))
skips+=['','All skip/unrun announcements from the raw log:','','```text',*announcements,'```','', 'CUDA numerical checks, device IR execution and GPU performance were not verified. The initial device probe records the actual environment; owner authorization did not supply device visibility.']
(out/'full_gate_skips.md').write_text('\n'.join(skips)+'\n')
state.update(summary_rows=counts,broken_or_skipped_rows=broken,recorded_skip_announcements=announcements,package_test_success_message='Testing Octopus tests passed' in text)
save()
print('FULL GATE FINISH',state['status'],'exit',code,'input_changes',changed,'at',state['finished_utc'],flush=True)
sys.exit(code if code else (3 if changed else 0))
