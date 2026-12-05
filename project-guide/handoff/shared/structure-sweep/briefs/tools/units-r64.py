"""Units of round 64, read by make-round.py. Each unit was scoped at `dc43f1daf` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r64-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r64/`."""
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
SCOPES_AT = '0cfe7c2a6a8c95b51a8fce189d6e474f85d4794e'
SCOPED_AT = 'dc43f1daf'


def scope(unit, rnd=64, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'T40': dict(
        branch='entropy/t40-strip-tests-l-m',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T40') + "\n\n" + PROSE("t40-body") + " " + COMMENT_RULE,
        done=PROSE("t40-done"),
        flight=FLIGHT.replace("{own}", "You own the T40 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t40-checks"),
    ),
    'T41': dict(
        branch='entropy/t41-strip-tests-n-o-q-v-z',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T41') + "\n\n" + PROSE("t41-body") + " " + COMMENT_RULE,
        done=PROSE("t41-done"),
        flight=FLIGHT.replace("{own}", "You own the T41 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t41-checks"),
    ),
    'T42': dict(
        branch='entropy/t42-strip-tests-t',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T42') + "\n\n" + PROSE("t42-body") + " " + COMMENT_RULE,
        done=PROSE("t42-done"),
        flight=FLIGHT.replace("{own}", "You own the T42 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t42-checks"),
    ),
    'T43': dict(
        branch='entropy/t43-strip-tests-u',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T43') + "\n\n" + PROSE("t43-body") + " " + COMMENT_RULE,
        done=PROSE("t43-done"),
        flight=FLIGHT.replace("{own}", "You own the T43 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t43-checks"),
    ),
    'D18': dict(
        branch='entropy/d18-motion-spec-names',
        findings='The rows `LEAD-387` and `LEAD-390` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D18') + "\n\n" + PROSE("d18-body") + " " + COMMENT_RULE,
        done=PROSE("d18-done"),
        flight=FLIGHT.replace("{own}", "You own the D18 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("d18-checks"),
    ),
    'D19': dict(
        branch='entropy/d19-pilot-clips-shipped',
        findings='The rows `LEAD-388` and `LEAD-390` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D19') + "\n\n" + PROSE("d19-body") + " " + COMMENT_RULE,
        done=PROSE("d19-done"),
        flight=FLIGHT.replace("{own}", "You own the D19 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("d19-checks"),
    ),
}
