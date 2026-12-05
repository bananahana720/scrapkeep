"""Units of round 61, read by make-round.py. Each unit was scoped at `aef5d9cc1` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r61-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r61/`."""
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
SCOPES_AT = 'e2003106408253d345c463a36471ecab59ce5830'
SCOPED_AT = 'aef5d9cc1'


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r61-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`, which is close to your base; find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = PROSE("flight")
NODE_ONLY = " Give each long Node run a time limit."

UNITS = {
    'C28': dict(
        branch='entropy/c28-core-upward-loads',
        findings='The row `LEAD-155` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C28') + "\n\n" + PROSE("c28-body") + " " + COMMENT_RULE,
        done=PROSE("c28-done"),
        flight=FLIGHT.replace("{own}", "You own the C28 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c28-checks"),
    ),
    'C29': dict(
        branch='entropy/c29-tests-read-owner-values',
        findings='The rows `LEAD-372` and `LEAD-373` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C29') + "\n\n" + PROSE("c29-body") + " " + COMMENT_RULE,
        done=PROSE("c29-done"),
        flight=FLIGHT.replace("{own}", "You own the C29 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c29-checks"),
    ),
    'G55': dict(
        branch='entropy/g55-deny-gh-full-path',
        findings='The row `LEAD-376` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G55') + "\n\n" + PROSE("g55-body") + " " + COMMENT_RULE,
        done=PROSE("g55-done"),
        flight=FLIGHT.replace("{own}", "You own the G55 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g55-checks") + NODE_ONLY,
    ),
    'G56': dict(
        branch='entropy/g56-lint-fixture-launch-parts',
        findings='The row `LEAD-375` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G56') + "\n\n" + PROSE("g56-body") + " " + COMMENT_RULE,
        done=PROSE("g56-done"),
        flight=FLIGHT.replace("{own}", "You own the G56 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g56-checks") + NODE_ONLY,
    ),
    'D16': dict(
        branch='entropy/d16-roster-look-cites-two',
        findings='The row `LEAD-377` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D16') + "\n\n" + PROSE("d16-body") + " " + COMMENT_RULE,
        done=PROSE("d16-done"),
        flight=FLIGHT.replace("{own}", "You own the D16 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("d16-checks") + NODE_ONLY,
    ),
}
