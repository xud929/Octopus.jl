"""Census of pinned user threads and combined SMT utilization on this dual-socket host."""
import psutil,os,time,subprocess
c={}
for p in psutil.process_iter(['name','pid','status']):
    try:
        if p.info['status']=='zombie' or not p.cmdline(): continue
        for t in p.threads():
            k=os.sched_getaffinity(t.id)
            if len(k)==1 and t.user_time+t.system_time>5:
                c[next(iter(k))]=(p.pid,p.name())
    except (ProcessLookupError,psutil.NoSuchProcess,PermissionError,psutil.AccessDenied):pass
a=psutil.cpu_percent(interval=2,percpu=True)
print(time.ctime(),os.getloadavg())
print('pinned',c)
print('available',[(i,round(a[i]+a[i+64])) for i in range(64) if a[i]+a[i+64]<35 and i not in c and i+64 not in c])
print('gpu',subprocess.check_output(['nvidia-smi','--query-compute-apps=pid,process_name','--format=csv,noheader'],text=True))
