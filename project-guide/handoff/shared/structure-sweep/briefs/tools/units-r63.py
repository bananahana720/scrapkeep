"""Units of round 63, read by make-round.py. Each unit was scoped at `fa8e6dcb1` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r63-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r63/`."""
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
SCOPES_AT = '7ded56e8375e60a6117e29d7243e4f6978d9ddae'
SCOPED_AT = 'fa8e6dcb1'


def scope(unit, rnd=63, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'T37': dict(
        branch='entropy/t37-strip-tests-d',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T37') + "\n\n" + PROSE("t37-body") + " " + COMMENT_RULE,
        done=PROSE("t37-done"),
        flight=FLIGHT.replace("{own}", "You own the T37 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t37-checks"),
    ),
    'T38': dict(
        branch='entropy/t38-strip-tests-f-g',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T38') + "\n\n" + PROSE("t38-body") + " " + COMMENT_RULE,
        done=PROSE("t38-done"),
        flight=FLIGHT.replace("{own}", "You own the T38 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t38-checks"),
    ),
    'T39': dict(
        branch='entropy/t39-strip-tests-h-j-k',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T39') + "\n\n" + PROSE("t39-body") + " " + COMMENT_RULE,
        done=PROSE("t39-done"),
        flight=FLIGHT.replace("{own}", "You own the T39 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t39-checks"),
    ),
    'C30': dict(
        branch='entropy/c30-rogue-ids-match',
        findings='The row `LEAD-386` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C30') + "\n\n" + PROSE("c30-body") + " " + COMMENT_RULE,
        done=PROSE("c30-done"),
        flight=FLIGHT.replace("{own}", "You own the C30 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c30-checks"),
    ),
    'G59': dict(
        branch='entropy/g59-batch-extends-read',
        findings='The row `LEAD-379` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G59') + "\n\n" + PROSE("g59-body") + " " + COMMENT_RULE,
        done=PROSE("g59-done"),
        flight=FLIGHT.replace("{own}", "You own the G59 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("g59-checks"),
    ),
    'G60': dict(
        branch='entropy/g60-missing-claude-settings',
        findings='The row `LEAD-389` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G60') + "\n\n" + PROSE("g60-body") + " " + COMMENT_RULE,
        done=PROSE("g60-done"),
        flight=FLIGHT.replace("{own}", "You own the G60 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g60-checks") + NODE_ONLY,
    ),
}
