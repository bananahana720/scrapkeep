# flip-sum.py LOG... : the FLIP lines of several games put together, weighted by their blocks.
import re,sys,math
d={}
for f in sys.argv[1:]:
    for l in open(f,errors='replace'):
        m=re.match(r'FLIP (\S+)\s+blocks (\d+), step with it ([\d.]+) ms, saved without it (-?[\d.]+) ms \(\+- ([\d.]+)\), blocks in which it saved (\d+)',l)
        if m: d.setdefault(m[1],[]).append([int(m[2]),float(m[3]),float(m[4]),float(m[5]),int(m[6])])
for k,v in d.items():
    n=sum(x[0] for x in v); print('%-6s %d blocks: step %.2f ms, saved without it %.3f (+- %.3f), saved in %d'%(k,n,sum(x[0]*x[1] for x in v)/n,sum(x[0]*x[2] for x in v)/n,math.sqrt(sum((x[0]*x[3])**2 for x in v))/n,sum(x[4] for x in v)))
