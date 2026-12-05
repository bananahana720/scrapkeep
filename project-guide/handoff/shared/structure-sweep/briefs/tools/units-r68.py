"""Units of round 68, read by make-round.py. Each unit was scoped at `1e927c66f` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r68-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r68/`."""
import pathlib
import runpy

_R54 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r54.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R54["COMMON"]
POOL = _R54["POOL"]
EXTRA = _R54["EXTRA"]
KNOWN_REDS = _R54["KNOWN_REDS"]
COMMENT_RULE = _R54["COMMENT_RULE"]
ZSH = _R54["ZSH"]
SLOTS = _R54["SLOTS"]
SCOPES_AT = '88136f738c6db5fb861066fc3fab6043b5c9e3db'
SCOPED_AT = '1e927c66f'


def scope(unit, rnd=68, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{scoped_at}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {scopes_at}:project-guide/handoff/shared/structure-sweep/briefs/scope-r{rnd}-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{scoped_at}`, which is close to your base; find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = PROSE("flight")
NODE_ONLY = " Give each long Node run a time limit."

UNITS = {
    'G68': dict(
        branch='entropy/g68-ci-routes-cited-pages',
        findings='The rows `LEAD-404` and `LEAD-184` and `LEAD-417` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G68') + "\n\n" + PROSE("g68-body") + " " + COMMENT_RULE,
        done=PROSE("g68-done"),
        flight=FLIGHT.replace("{own}", "You own the G68 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g68-checks") + NODE_ONLY,
    ),
    'G69': dict(
        branch='entropy/g69-guard-gaps',
        findings='The rows `LEAD-414` and `LEAD-412` and `LEAD-413` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G69') + "\n\n" + PROSE("g69-body") + " " + COMMENT_RULE,
        done=PROSE("g69-done"),
        flight=FLIGHT.replace("{own}", "You own the G69 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g69-checks") + NODE_ONLY,
    ),
    'T55': dict(
        branch='entropy/t55-reset-purity-shapes',
        findings='The rows `LEAD-393` and `LEAD-115` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T55') + "\n\n" + PROSE("t55-body") + " " + COMMENT_RULE,
        done=PROSE("t55-done"),
        flight=FLIGHT.replace("{own}", "You own the T55 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t55-checks"),
    ),
    'T56': dict(
        branch='entropy/t56-frames-helper',
        findings='The row `TT-08` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T56') + "\n\n" + PROSE("t56-body") + " " + COMMENT_RULE,
        done=PROSE("t56-done"),
        flight=FLIGHT.replace("{own}", "You own the T56 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t56-checks"),
    ),
    'C34': dict(
        branch='entropy/c34-sound-route',
        findings='The row `SOUND-03` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C34') + "\n\n" + PROSE("c34-body") + " " + COMMENT_RULE,
        done=PROSE("c34-done"),
        flight=FLIGHT.replace("{own}", "You own the C34 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c34-checks"),
    ),
}
