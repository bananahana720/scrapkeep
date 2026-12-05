"""Units of round 62, read by make-round.py. Each unit was scoped at `959251c55` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r62-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r62/`."""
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
SCOPES_AT = 'e04faf8c2'
SCOPED_AT = '959251c55'


def scope(unit, rnd=62, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'D17': dict(
        branch='entropy/d17-design-cites-by-name',
        findings='The rows `LEAD-380` and `LEAD-385` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D17') + "\n\n" + PROSE("d17-body") + " " + COMMENT_RULE,
        done=PROSE("d17-done"),
        flight=FLIGHT.replace("{own}", "You own the D17 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("d17-checks"),
    ),
    'G58': dict(
        branch='entropy/g58-deny-pins-every-rule',
        findings='The row `LEAD-383` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G58') + "\n\n" + PROSE("g58-body") + " " + COMMENT_RULE,
        done=PROSE("g58-done"),
        flight=FLIGHT.replace("{own}", "You own the G58 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g58-checks") + NODE_ONLY,
    ),
    'T36': dict(
        branch='entropy/t36-random-guard-one-call',
        findings='The rows `LEAD-381` and `LEAD-382` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T36') + "\n\n" + PROSE("t36-body") + " " + COMMENT_RULE,
        done=PROSE("t36-done"),
        flight=FLIGHT.replace("{own}", "You own the T36 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t36-checks"),
    ),
    'B14': dict(
        branch='entropy/b14-dead-tallies',
        findings='The row `LEAD-167` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('B14') + "\n\n" + PROSE("b14-body") + " " + COMMENT_RULE,
        done=PROSE("b14-done"),
        flight=FLIGHT.replace("{own}", "You own the B14 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("b14-checks"),
    ),
    'T35': dict(
        branch='entropy/t35-strip-tests-e-i',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T35', 61, 'aef5d9cc1', 'e2003106408253d345c463a36471ecab59ce5830') + "\n\n" + PROSE("t35-body") + " " + COMMENT_RULE,
        done=PROSE("t35-done"),
        flight=FLIGHT.replace("{own}", "You own the T35 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t35-checks"),
    ),
}
