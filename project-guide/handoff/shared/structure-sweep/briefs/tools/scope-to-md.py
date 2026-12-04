import json, pathlib, sys

if len(sys.argv) != 4:
    sys.exit("usage: python3 -I scope-to-md.py <scope workflow result json> <round> <out folder>")
src, rnd, out = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
rows = json.load(open(src))
if isinstance(rows, dict):
    rows = rows["result"]
if isinstance(rows, str):
    rows = json.loads(rows)


def wrap(word):
    core = word.rstrip(".,;:")
    return f"`{core}`" + word[len(core):]


def defuse(text):
    parts = str(text).split("`")
    out = []
    for k, part in enumerate(parts):
        if k % 2 == 0 and "](" in part:
            part = " ".join(wrap(w) if "](" in w else w for w in part.split(" "))
        out.append(part)
    done = "`".join(out)
    assert done.replace("`", "") == str(text).replace("`", ""), "defuse changed text other than backticks"
    return done


def bullets(items):
    return "\n".join(f"- {defuse(i)}" for i in items) if items else "- (none)"


for row in rows:
    s, c = row["scope"], row["critique"]
    unit = s["unit"].split(":")[0].split()[0].strip()
    text = f"""# Scope of unit {unit}, round {rnd}

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** {defuse(s["unit"])}

**Why.** {defuse(s["why"])}

**Files it would change.**
{bullets(s["files_owned"])}

**Searches it ran.**
{bullets(s["searches"])}

**Parts.**
{bullets([f"**{p['name']}.** {p['change']}" for p in s["parts"]])}

**Left, with reasons.**
{bullets(s["leave"])}

**Done looks like.** {defuse(s["done"])}

**Focused tests.**
{bullets(s["focused_tests"])}

**Risks.**
{bullets(s["risks"])}

**Not settled.**
{bullets(s["unsettled"])}

## The check of the scope

**Holds:** {"yes" if c["holds"] else "no"}.

**Callers or pins the scope missed.**
{bullets(c["missed_callers"])}

**Claims in the scope that are wrong.**
{bullets(c["wrong_claims"])}

**Overlap with the unit in flight.**
{bullets(c["overlap_with_inflight"])}

**The plan the check recommends.** {defuse(c["better_plan"])}

**What the brief must carry.**
{bullets(c["must_add_to_brief"])}
"""
    path = out / f"scope-r{rnd}-{unit.lower()}.md"
    path.write_text(text)
    print(path.name, len(text.split()), "words")
