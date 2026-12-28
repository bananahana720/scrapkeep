"""first_read.py LOG...: the seconds after the cover of a first start, out of the lines of first_start.gd."""
import re, sys

for path in sys.argv[1:]:
    text = open(path, errors="ignore").read()
    states = re.findall(r"STATE ([\d.]+) covered=(\w+) flow=(\w+) paused=(\w+) built=(\[.*?\])", text)
    shut = next((i for i, s in enumerate(states) if s[1] == "true"), None)
    opened = next((float(s[0]) for s in states[shut or 0:] if s[1] == "false" and s[2] == "stage"), None)
    if shut is None or opened is None:
        print(path, "no cover seen"); continue
    print(f"== {path}: cover shut {opened - float(states[shut][0]):.1f} s; first line of the game {opened - float(re.search(r'STATE ([\d.]+)', text)[1]):.1f} s before it opens")
    for s in states[shut:]: print("  state %7.2f covered=%s %s paused=%s built %s" % (float(s[0]) - opened, *s[1:]))
    pics = [[float(x) for x in m] for m in re.findall(r"PIC ([\d.]+) ([\d.]+) (\d+) ([\d.]+) (\d+) (\d+) (\d+) (\d+) (\d+)", text)]
    cpu = [[float(x) for x in m] for m in re.findall(r"CPU ([\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+)", text)]
    print("  second  pictures  median  longest  steps/pic  ms/step  built: canvas mesh surface draw special  cores  main runs  waits")
    for second in range(0, 40):
        P = [p for p in pics if second <= p[0] - opened < second + 1]
        C = [c for c in cpu if second <= c[0] - opened < second + 1]
        if not P: continue
        ms = sorted(p[1] for p in P); steps = sum(p[2] for p in P)
        built = [int(sum(p[i] for p in P)) for i in range(4, 9)]
        mean = [sum(c[i] for c in C) / len(C) if C else 0 for i in (1, 2, 3)]
        print("  %6d  %8d  %6.1f  %7.1f  %9.1f  %7.2f  %s  %5.1f  %9.2f  %5.2f" % (second, len(P), ms[len(ms) // 2], ms[-1], steps / len(P), sum(p[3] for p in P) / max(1, steps), " ".join("%6d" % b for b in built), *mean))
