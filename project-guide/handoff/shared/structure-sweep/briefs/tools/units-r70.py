"""Units of round 70, read by make-round.py. Each unit was scoped at `a8053da08` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r70-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r70/`."""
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
SCOPES_AT = 'cf3882b2c57665a0e65ab72d2c6429b9e0e711cf'
SCOPED_AT = 'a8053da08'


def scope(unit, rnd=70, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'G72': dict(
        branch='entropy/g72-sketch-fast-python-routes',
        findings='The rows `LEAD-423` and `LEAD-427` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G72') + "\n\n" + PROSE("g72-body") + " " + COMMENT_RULE,
        done=PROSE("g72-done"),
        flight=FLIGHT.replace("{own}", "You own the G72 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g72-checks") + NODE_ONLY,
    ),
    'G73': dict(
        branch='entropy/g73-node-limit-pins',
        findings='The rows `LEAD-428` and `LEAD-429` and `LEAD-430` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G73') + "\n\n" + PROSE("g73-body") + " " + COMMENT_RULE,
        done=PROSE("g73-done"),
        flight=FLIGHT.replace("{own}", "You own the G73 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g73-checks") + NODE_ONLY,
    ),
    'G74': dict(
        branch='entropy/g74-gate-pc-limits',
        findings='The row `LEAD-411` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G74') + "\n\n" + PROSE("g74-body") + " " + COMMENT_RULE,
        done=PROSE("g74-done"),
        flight=FLIGHT.replace("{own}", "You own the G74 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g74-checks") + NODE_ONLY,
    ),
    'T58': dict(
        branch='entropy/t58-dress-check-folds',
        findings='The rows `LEAD-435` and `LEAD-436` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T58') + "\n\n" + PROSE("t58-body") + " " + COMMENT_RULE,
        done=PROSE("t58-done"),
        flight=FLIGHT.replace("{own}", "You own the T58 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t58-checks"),
    ),
    'F7': dict(
        branch='entropy/f7-formal-pages-current',
        findings='The rows `LEAD-433` and `LEAD-434` and `LEAD-421` and `LEAD-422` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('F7') + "\n\n" + PROSE("f7-body") + " " + COMMENT_RULE,
        done=PROSE("f7-done"),
        flight=FLIGHT.replace("{own}", "You own the F7 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("f7-checks") + NODE_ONLY,
    ),
    'D23': dict(
        branch='entropy/d23-customize-current',
        findings='The row `LEAD-432` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D23') + "\n\n" + PROSE("d23-body") + " " + COMMENT_RULE,
        done=PROSE("d23-done"),
        flight=FLIGHT.replace("{own}", "You own the D23 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("d23-checks"),
    ),
}
