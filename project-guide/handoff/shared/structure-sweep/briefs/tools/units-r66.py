"""Units of round 66, read by make-round.py. Each unit was scoped at `4e08355ba` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r66-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r66/`."""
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
SCOPES_AT = '11ce718f1d50f8f345390e8d0631791ac4f74134'
SCOPED_AT = '4e08355ba'


def scope(unit, rnd=66, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'T50': dict(
        branch='entropy/t50-strip-tests-w1-w4-w5',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T50') + "\n\n" + PROSE("t50-body") + " " + COMMENT_RULE,
        done=PROSE("t50-done"),
        flight=FLIGHT.replace("{own}", "You own the T50 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t50-checks"),
    ),
    'T51': dict(
        branch='entropy/t51-strip-tests-park-h-p',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T51') + "\n\n" + PROSE("t51-body") + " " + COMMENT_RULE,
        done=PROSE("t51-done"),
        flight=FLIGHT.replace("{own}", "You own the T51 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t51-checks"),
    ),
    'D20': dict(
        branch='entropy/d20-pilot-clips-names',
        findings='The row `LEAD-397` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D20') + "\n\n" + PROSE("d20-body") + " " + COMMENT_RULE,
        done=PROSE("d20-done"),
        flight=FLIGHT.replace("{own}", "You own the D20 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("d20-checks"),
    ),
    'D21': dict(
        branch='entropy/d21-motion-spec-customize',
        findings='The row `LEAD-396` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D21') + "\n\n" + PROSE("d21-body") + " " + COMMENT_RULE,
        done=PROSE("d21-done"),
        flight=FLIGHT.replace("{own}", "You own the D21 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("d21-checks") + NODE_ONLY,
    ),
    'G63': dict(
        branch='entropy/g63-kinetic-selection',
        findings='The row `LEAD-400` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G63') + "\n\n" + PROSE("g63-body") + " " + COMMENT_RULE,
        done=PROSE("g63-done"),
        flight=FLIGHT.replace("{own}", "You own the G63 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("g63-checks"),
    ),
    'G64': dict(
        branch='entropy/g64-ffmpeg-timeout',
        findings='The row `LEAD-392` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G64') + "\n\n" + PROSE("g64-body") + " " + COMMENT_RULE,
        done=PROSE("g64-done"),
        flight=FLIGHT.replace("{own}", "You own the G64 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g64-checks") + NODE_ONLY,
    ),
    'T52': dict(
        branch='entropy/t52-dead-test-refs',
        findings='The rows `LEAD-398` and `LEAD-395` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T52') + "\n\n" + PROSE("t52-body") + " " + COMMENT_RULE,
        done=PROSE("t52-done"),
        flight=FLIGHT.replace("{own}", "You own the T52 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t52-checks"),
    ),
    'C31': dict(
        branch='entropy/c31-reenter-quirk-rogue-models',
        findings='The rows `LEAD-399` and `LEAD-394` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C31') + "\n\n" + PROSE("c31-body") + " " + COMMENT_RULE,
        done=PROSE("c31-done"),
        flight=FLIGHT.replace("{own}", "You own the C31 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c31-checks"),
    ),
}
