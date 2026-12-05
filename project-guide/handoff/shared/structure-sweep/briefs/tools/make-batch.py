import json, sys

if len(sys.argv) != 2:
    sys.exit("usage: python3 -I make-batch.py <spec.json>  (keys: n, unit, round_module, started, title, model, pr, head, extra, merge_subject, merge_body, pool?, leads?, decision?)")
s = json.load(open(sys.argv[1]))
co = "\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\n"
pool = s.get("pool", {})
leads = s.get("leads", [])
dec = s.get("decision", f"- **{s['unit']} landed** (4 December 2026). It passed its review and CI, and its focused tests passed on the merged tree.")
for text in [s["extra"], dec] + [l[4] for l in leads] + [v[2] for v in pool.values()]:
    assert not __import__("re").search(r"\bline \d|:\d{2,}\b", text), f"records text names a line number: {text[:80]}"
import subprocess
tsv = subprocess.run(["git", "show", "origin/entropy/gate:project-guide/handoff/shared/structure-sweep/pool.tsv"], capture_output=True, text=True, check=True).stdout
assert tsv.strip(), "make-batch: the pool at origin/entropy/gate is empty"
open_here = [r[0] for r in (l.split("\t") for l in tsv.splitlines()) if len(r) > 5 and r[4] == "in flight" and s["unit"] in [u.strip() for u in r[5].split(",")]]
missing = [k for k in open_here if k not in pool]
assert not missing, f"make-batch: {missing} still name {s['unit']} as in flight; give each a 'pool' entry (landed, or in flight with the unit that still carries it)"
body = f'''import sys

import batch72 as b
import {s["round_module"]} as r

AT = sys.argv[1] if len(sys.argv) > 1 else "{s["unit"]}"

b.NEW_UNITS = [
    ({s["unit"]!r}, {s["title"]!r}, {s["model"]!r}, {s["pr"]!r}, "landed",
     r.{s["started"]} + f" Landed on `entropy/gate` on 4 December 2026 at `{{AT}}`. Reviewed at `{s["head"]}` {{b.PANEL}} " + {s["extra"]!r}),
]

b.POOL_SET = {{{", ".join(f"{k!r}: ({v[0]!r}, {v[1]!r}, {v[2]!r})" for k, v in pool.items())}}}

b.LEADS = {leads!r}

b.DECISIONS = [
    {dec!r},
]
b.DECISIONS_AFTER_PREFIX = None

if __name__ == "__main__":
    sys.exit(b.main())
'''
n, u = s["n"], s["unit"].lower()
open(f"batch{n}.py", "w").write(body)
open(f"msg-{u}.txt", "w").write(s["merge_subject"] + "\n\n" + s["merge_body"] + co)
done = "".join(f" {k} is done." for k, v in pool.items() if v[0] == "landed")
open(f"msg-r{n}.txt", "w").write(f"Structure sweep records: {s['unit']} landed\n\n{s['unit']} landed.{done}" + co)
compile(body, f"batch{n}.py", "exec")
print(f"wrote batch{n}.py, msg-{u}.txt, msg-r{n}.txt")
