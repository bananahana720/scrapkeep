# ringsum.py DIR: per game and per row: beaten, machine hits, glancing blows and heat hits in 60 s, by machine.
import re,sys,glob,os,collections as C
rows=C.defaultdict(list)
for f in sorted(glob.glob(sys.argv[1]+'/*-*-*.log')):
    side,p,n=os.path.basename(f)[:-4].split('-'); x=open(f,errors='replace').read(); bad=len(re.findall('SCRIPT ERROR|Solid contact',x))
    if 'RT SUM' not in x: print(side,p,n,'NO RESULT' if not bad else 'NO RESULT, script error or contact watch %d'%bad); continue
    hits=C.Counter(re.findall(r'^RT HIT \S+ by (\S+)',x,re.M)); heat=sum(v for k,v in hits.items() if 'heat' in k)
    gl=C.Counter()
    for l in re.findall(r'^RT GLANCE .*$',x,re.M):
        m=re.findall(r'(\w+)#\d+ ([\d.]+)m ([\w+<>]+)',l); m.sort(key=lambda q:(not re.search('lunge|live',q[2]),float(q[1]))); gl[m[0][0]+' '+m[0][2] if m else '?']+=1
    r=(len(re.findall('^RT KILL',x,re.M)),sum(hits.values())-heat,sum(gl.values()),heat)
    rows[p,side].append(r); print(side,p,n,'beaten %d hits %d glances %d heat %d'%r,dict(hits),dict(gl),'errors %d'%bad if bad else '')
for k,v in sorted(rows.items()):
    print('MEAN',*k,'n=%d'%len(v),', '.join('%s %.2f (%d to %d)'%(w,sum(r[i] for r in v)/len(v),min(r[i] for r in v),max(r[i] for r in v)) for i,w in enumerate(['beaten','hits','glances','heat'])))
