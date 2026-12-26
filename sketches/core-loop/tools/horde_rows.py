# Prints what tools/horde_bench.gd measured: horde_rows.py FOLDER/rows.json...
# Per step and per picture, the medians, the churn and, with "split", each script. Without a picture sync and draw mean nothing.
import json,sys,statistics as st
for p in sys.argv[1:]:
    d=json.load(open(p)); f=d["rows"]; f=f[len(f)//10:]
    n=max(1,sum(x["physics_ticks"] for x in f)); N=len(f)
    q=sorted(x["frametime_ms"] for x in f)
    print("==",p.split("/")[-2],"pictures",N,"steps",n,"machines",st.median(x["machines"] for x in f),d["workload"])
    print("  picture p50 %.2f p99 %.2f max %.2f | steps/pic %.2f | step: scripts %.2f engine %.2f | pic: process %.2f sync %.2f draw %.2f"%(q[N//2],q[int(N*.99)],q[-1],n/N,sum(x["step_scripts_ms"] for x in f)/n,sum(x["step_engine_ms"] for x in f)/n,*[sum(x[k] for x in f)/N for k in("process_ms","sync_ms","draw_ms")]))
    if "gpu_ms" in f[0]: print("  gpu %.2f render_cpu %.2f draws %.0f prims %.2fM wait %.2f"%tuple(st.median(x[k] for x in f)/(1e6 if k=="primitives" else 1) for k in("gpu_ms","render_cpu_ms","draw_calls","primitives","core_wait_ms")))
    s=sum(x["frametime_ms"] for x in f)/1000
    print("  added/step %.2f removed/step %.2f; nodes %d->%d objects %d->%d mem %.1f->%.1f MB"%(sum(x["nodes_added"] for x in f)/n,sum(x["nodes_removed"] for x in f)/n,f[0]["nodes"],f[-1]["nodes"],f[0]["objects"],f[-1]["objects"],f[0]["memory"]/1e6,f[-1]["memory"]/1e6))
    T=sum(x["physics_ticks"] for x in d["rows"])
    for part,div in(("step",T),("picture",len(d["rows"])),("marks",T)):
        b=d["split"].get(part)
        if not b or not b["us"]: continue
        tot=sum(b["us"].values())/1000/div
        print("  -- %s: %.2f ms in scripts"%(part,tot))
        for k,v in sorted(b["us"].items(),key=lambda kv:-kv[1])[:28 if part!="marks" else 150]: print("   %7.3f  x%6.1f  %s"%(v/1000/div,b["calls"][k]/div,k.replace("res://src/","")))
