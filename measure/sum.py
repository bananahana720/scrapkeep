# sum.py DIR...: one line per run and a mean per row, from the logs of duel.sh
import re,sys,glob,os,collections as C
fs=sorted(f for d in sys.argv[1:] for f in glob.glob(d+'/**/*.log',recursive=True))
rows=C.defaultdict(list)
for f in fs:
    m=re.match(r'(mine|control)-(fair|forced|idle|firing)(\d+)\.log',os.path.basename(f))
    if not m: continue
    x=open(f,errors='replace').read(); side,what,seed=m.groups(); watch=len(re.findall('Solid contact',x))
    if what in('fair','forced'):
        if 'RT SUM' not in x: r=None
        else:
            h=C.Counter(re.findall(r'RT HIT \S+ by (\S+)',x)); heat=sum(v for k,v in h.items() if 'heat' in k)
            r={'beaten':len(re.findall('RT KILL',x)),'hits by machines':sum(h.values())-heat,'hits by heat':heat}
    else:
        c=re.search(r'COUNT.*?hits (\d+).*?beaten (\d+)',x); a=re.search(r'MORE.*?shots (\d+).*?damage (\{.*?\}) deaths.*?most ([\d.]+) m',x); u=re.search(r'UNDER \S+ times (\d+).*?fastest upward ([\d.]+)',x)
        r={'beaten':int(c[2]),'hits':int(c[1]),'shots':int(a[1]),'damage':round(sum(map(float,re.findall(r': ([\d.]+)',a[2])))),'farthest m':float(a[3]),'machine under it':int(u[1]),'fastest up m/s':float(u[2])} if c and a and u else None
    print(side,what,seed,r or 'NO RESULT','watch ended or spoke %d'%watch if watch else '')
    if r: rows[what,side].append(r)
for (what,side),v in sorted(rows.items()):
    print('MEAN',what,side,'n=%d'%len(v),', '.join('%s %.1f (%g to %g)'%(k,sum(r[k] for r in v)/len(v),min(r[k] for r in v),max(r[k] for r in v)) for k in v[0]))
