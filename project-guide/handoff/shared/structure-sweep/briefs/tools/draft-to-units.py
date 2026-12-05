import json, pathlib, sys

if len(sys.argv) != 4:
    sys.exit("usage: python3 -I draft-to-units.py <draft-units workflow result json> <round> <config json>")
src, rnd, cfg_path = sys.argv[1], int(sys.argv[2]), sys.argv[3]
rows = json.load(open(src))
if isinstance(rows, dict):
    rows = rows["result"]
if isinstance(rows, str):
    rows = json.loads(rows)
cfg = json.load(open(cfg_path))
tools = pathlib.Path(__file__).parent
prose = tools / f"units-r{rnd}"
prose.mkdir(exist_ok=True)

drafts = {}
for row in rows:
    assert row, "a drafter returned nothing"
    unit = row["unit"].split()[0].rstrip(":")
    if unit in cfg.get("hold", []):
        print(f"{unit}: held for a later round; its prose is still written")
    else:
        assert unit in cfg["units"], unit
    drafts[unit] = row
carried = {u: c["carry"] for u, c in cfg["units"].items() if "carry" in c}
for unit, c in carried.items():
    assert unit not in drafts, f"{unit} is carried from round {c['round']} and drafted again"
    for part in ("body", "done", "checks"):
        src_md = tools / f"units-r{c['round']}" / f"{unit.lower()}-{part}.md"
        (prose / src_md.name).write_text(src_md.read_text(encoding="utf-8"), encoding="utf-8")
    drafts[unit] = dict(unit=unit, go=True, go_why="", kind=c["kind"], owns=c["owns"], gate_notes="")
    print(f"{unit}: carried from round {c['round']}, scope page scope-r{c['round']}-{unit.lower()}.md")
missing = sorted(set(cfg["units"]) - set(drafts))
assert not missing, f"no draft for {missing}"

go = [u for u in cfg["units"] if drafts[u]["go"]]
for unit, row in drafts.items():
    if not row["go"]:
        print(f"{unit}: dropped by its drafter: {row['go_why']}")
    if row["gate_notes"].strip():
        print(f"{unit} gate notes: {row['gate_notes']}")
    if unit in carried:
        continue
    (prose / f"{unit.lower()}-body.md").write_text(row["why"].strip() + "\n\n" + row["parts"].strip() + "\n", encoding="utf-8")
    (prose / f"{unit.lower()}-done.md").write_text(row["done"].strip() + "\n", encoding="utf-8")
    (prose / f"{unit.lower()}-checks.md").write_text(row["extra_checks"].strip() + "\n", encoding="utf-8")

flight = (
    "This round's units are in flight together, and each owns its files until it lands: "
    + "; ".join(drafts[u]["owns"].strip().rstrip(";.") for u in go)
    + ". "
    + cfg.get("earlier", "")
    + " {own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that your branch adds no entry; never edit that file by hand. "
    "If another unit lands before you finish, merge the landed tip of `origin/entropy/gate` into your branch once, right before your last check, resolve any conflict in a shared file by keeping both units' changes, and rerun your checks before your report."
)
(prose / "flight.md").write_text(flight + "\n", encoding="utf-8")

entries = []
for unit in go:
    u, row = cfg["units"][unit], drafts[unit]
    leads = u["leads"]
    rows_word = "The row" if len(leads) == 1 else "The rows"
    lead_text = " and ".join(f"`{l}`" for l in leads)
    c = carried.get(unit)
    scope_args = f", {c['round']}, {c['scoped_at']!r}, {c['scopes_at']!r}" if c else ""
    kind = "godot" if "sketches/core-loop/" in row["owns"] else row["kind"]
    if kind == "node":
        checks = f'NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("{unit.lower()}-checks") + NODE_ONLY'
    else:
        checks = f'GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("{unit.lower()}-checks")'
    entries.append(
        f'    {unit!r}: dict(\n'
        f'        branch={u["branch"]!r},\n'
        f'        findings={rows_word + " " + lead_text + " of "!r} + POOL + ".",\n'
        f'        body=COMMON + "\\n\\n" + scope({unit!r}{scope_args}) + "\\n\\n" + PROSE("{unit.lower()}-body") + " " + COMMENT_RULE,\n'
        f'        done=PROSE("{unit.lower()}-done"),\n'
        f'        flight=FLIGHT.replace("{{own}}", "You own the {unit} files named above."),\n'
        f'        checks={checks},\n'
        f'    ),\n'
    )

units_py = f'''"""Units of round {rnd}, read by make-round.py. Each unit was scoped at `{cfg["scoped_at"]}` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r{rnd}-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r{rnd}/`."""
import pathlib
import runpy

_R54 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r54.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R54["COMMON"]
POOL = _R54["POOL"]
EXTRA = _R54["EXTRA"]
KNOWN_REDS = _R54["KNOWN_REDS"]
COMMENT_RULE = _R54["COMMENT_RULE"]
ZSH = ' Type the full base SHA itself in every `git show` and `git grep` (for example `git show <full base SHA>:<path>`); never hold it in a shell variable, which the rules page forbids on the command line.'
SLOTS = _R54["SLOTS"]
SCOPES_AT = {cfg["scopes_at"]!r}
SCOPED_AT = {cfg["scoped_at"]!r}


def scope(unit, rnd={rnd}, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{{scoped_at}}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {{scopes_at}}:project-guide/handoff/shared/structure-sweep/briefs/scope-r{{rnd}}-{{unit.lower()}}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{{scoped_at}}`, which is close to your base; find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = PROSE("flight")
NODE_ONLY = " Give each long Node run a time limit."

UNITS = {{
{"".join(entries)}}}
'''
(tools / f"units-r{rnd}.py").write_text(units_py, encoding="utf-8")
print(f"units-r{rnd}.py:", ", ".join(go), "| prose in", prose.name)
