"""Units of round 65, read by make-round.py. Each unit was scoped at `99e0f421b` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r65-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r65/`."""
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
SCOPES_AT = 'f787c5325b83f2a0371c2b85b18e91db1eacc956'
SCOPED_AT = '99e0f421b'


def scope(unit, rnd=65, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'T44': dict(
        branch='entropy/t44-strip-tests-sa-so',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T44') + "\n\n" + PROSE("t44-body") + " " + COMMENT_RULE,
        done=PROSE("t44-done"),
        flight=FLIGHT.replace("{own}", "You own the T44 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t44-checks"),
    ),
    'T45': dict(
        branch='entropy/t45-strip-tests-sp-sz',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T45') + "\n\n" + PROSE("t45-body") + " " + COMMENT_RULE,
        done=PROSE("t45-done"),
        flight=FLIGHT.replace("{own}", "You own the T45 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t45-checks"),
    ),
    'T46': dict(
        branch='entropy/t46-strip-tests-wa-wh-wi',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T46') + "\n\n" + PROSE("t46-body") + " " + COMMENT_RULE,
        done=PROSE("t46-done"),
        flight=FLIGHT.replace("{own}", "You own the T46 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t46-checks"),
    ),
    'T47': dict(
        branch='entropy/t47-strip-tests-we-wo',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T47') + "\n\n" + PROSE("t47-body") + " " + COMMENT_RULE,
        done=PROSE("t47-done"),
        flight=FLIGHT.replace("{own}", "You own the T47 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t47-checks"),
    ),
    'T48': dict(
        branch='entropy/t48-strip-tests-park-a-g',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T48') + "\n\n" + PROSE("t48-body") + " " + COMMENT_RULE,
        done=PROSE("t48-done"),
        flight=FLIGHT.replace("{own}", "You own the T48 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t48-checks"),
    ),
    'T49': dict(
        branch='entropy/t49-strip-tests-park-r-z',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T49') + "\n\n" + PROSE("t49-body") + " " + COMMENT_RULE,
        done=PROSE("t49-done"),
        flight=FLIGHT.replace("{own}", "You own the T49 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t49-checks"),
    ),
    'G61': dict(
        branch='entropy/g61-tree-bot-cap',
        findings='The row `LEAD-378` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G61') + "\n\n" + PROSE("g61-body") + " " + COMMENT_RULE,
        done=PROSE("g61-done"),
        flight=FLIGHT.replace("{own}", "You own the G61 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("g61-checks"),
    ),
    'G62': dict(
        branch='entropy/g62-kinetic-sheet-subjects',
        findings='The row `LEAD-391` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G62') + "\n\n" + PROSE("g62-body") + " " + COMMENT_RULE,
        done=PROSE("g62-done"),
        flight=FLIGHT.replace("{own}", "You own the G62 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("g62-checks"),
    ),
}
