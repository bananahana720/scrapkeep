"""Units of round 69, read by make-round.py. Each unit was scoped at `b483ae7ed` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r69-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r69/`."""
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
SCOPES_AT = '4170719da6f7853337fe277e33e0813646af0437'
SCOPED_AT = 'b483ae7ed'


def scope(unit, rnd=69, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'F6': dict(
        branch='entropy/f6-model-sync-first',
        findings='The rows `LEAD-37` and `LEAD-113` and `LEAD-169` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('F6') + "\n\n" + PROSE("f6-body") + " " + COMMENT_RULE,
        done=PROSE("f6-done"),
        flight=FLIGHT.replace("{own}", "You own the F6 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("f6-checks") + NODE_ONLY,
    ),
    'W13': dict(
        branch='entropy/w13-material-slots-below-world',
        findings='The row `LEAD-419` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('W13') + "\n\n" + PROSE("w13-body") + " " + COMMENT_RULE,
        done=PROSE("w13-done"),
        flight=FLIGHT.replace("{own}", "You own the W13 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("w13-checks"),
    ),
    'D22': dict(
        branch='entropy/d22-citations-custom-python',
        findings='The rows `LEAD-406` and `LEAD-405` and `LEAD-407` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('D22') + "\n\n" + PROSE("d22-body") + " " + COMMENT_RULE,
        done=PROSE("d22-done"),
        flight=FLIGHT.replace("{own}", "You own the D22 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("d22-checks"),
    ),
    'G70': dict(
        branch='entropy/g70-node-call-limits',
        findings='The rows `LEAD-411` and `LEAD-415` and `LEAD-416` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G70') + "\n\n" + PROSE("g70-body") + " " + COMMENT_RULE,
        done=PROSE("g70-done"),
        flight=FLIGHT.replace("{own}", "You own the G70 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g70-checks") + NODE_ONLY,
    ),
    'G71': dict(
        branch='entropy/g71-music-python-limits',
        findings='The row `LEAD-410` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G71') + "\n\n" + PROSE("g71-body") + " " + COMMENT_RULE,
        done=PROSE("g71-done"),
        flight=FLIGHT.replace("{own}", "You own the G71 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("g71-checks"),
    ),
    'T57': dict(
        branch='entropy/t57-bool-check-second-slice',
        findings='The rows `TT-07` and `LEAD-418` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T57') + "\n\n" + PROSE("t57-body") + " " + COMMENT_RULE,
        done=PROSE("t57-done"),
        flight=FLIGHT.replace("{own}", "You own the T57 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t57-checks"),
    ),
    'C35': dict(
        branch='entropy/c35-static-cache-resets',
        findings='The row `LEAD-149` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C35') + "\n\n" + PROSE("c35-body") + " " + COMMENT_RULE,
        done=PROSE("c35-done"),
        flight=FLIGHT.replace("{own}", "You own the C35 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c35-checks"),
    ),
}
