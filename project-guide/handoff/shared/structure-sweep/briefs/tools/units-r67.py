"""Units of round 67, read by make-round.py. Each unit was scoped at `aeb4f4105` by a read-only scout and checked by a second read-only agent with `scope-round.js`; both are on one scope page per unit (`scope-r67-<unit>.md`). The brief prose was drafted from those pages by `draft-units.js` and lives in `units-r67/`."""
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
SCOPES_AT = '3d8a245f8aa069fe1630eff1450a7d85e860e76b'
SCOPED_AT = 'aeb4f4105'


def scope(unit, rnd=67, scoped_at=SCOPED_AT, scopes_at=SCOPES_AT):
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
    'G65': dict(
        branch='entropy/g65-comment-lint',
        findings='The row `LEAD-170` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G65') + "\n\n" + PROSE("g65-body") + " " + COMMENT_RULE,
        done=PROSE("g65-done"),
        flight=FLIGHT.replace("{own}", "You own the G65 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g65-checks") + NODE_ONLY,
    ),
    'C32': dict(
        branch='entropy/c32-special-cues-owner',
        findings='The rows `LEAD-193` and `LEAD-401` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C32') + "\n\n" + PROSE("c32-body") + " " + COMMENT_RULE,
        done=PROSE("c32-done"),
        flight=FLIGHT.replace("{own}", "You own the C32 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c32-checks"),
    ),
    'C33': dict(
        branch='entropy/c33-enemy-kinds-knock',
        findings='The rows `LEAD-402` and `LEAD-32` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('C33') + "\n\n" + PROSE("c33-body") + " " + COMMENT_RULE,
        done=PROSE("c33-done"),
        flight=FLIGHT.replace("{own}", "You own the C33 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("c33-checks"),
    ),
    'G66': dict(
        branch='entropy/g66-model-receipts-names',
        findings='The rows `LEAD-353` and `LEAD-184` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G66') + "\n\n" + PROSE("g66-body") + " " + COMMENT_RULE,
        done=PROSE("g66-done"),
        flight=FLIGHT.replace("{own}", "You own the G66 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " " + PROSE("g66-checks") + NODE_ONLY,
    ),
    'G67': dict(
        branch='entropy/g67-outside-call-timeouts',
        findings='The row `LEAD-401` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('G67') + "\n\n" + PROSE("g67-body") + " " + COMMENT_RULE,
        done=PROSE("g67-done"),
        flight=FLIGHT.replace("{own}", "You own the G67 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("g67-checks"),
    ),
    'T53': dict(
        branch='entropy/t53-bool-check-first-half',
        findings='The rows `TT-07` and `LEAD-124` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T53') + "\n\n" + PROSE("t53-body") + " " + COMMENT_RULE,
        done=PROSE("t53-done"),
        flight=FLIGHT.replace("{own}", "You own the T53 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t53-checks"),
    ),
    'T54': dict(
        branch='entropy/t54-platform-pin-digest',
        findings='The rows `LEAD-197` and `LEAD-408` and `LEAD-403` of ' + POOL + ".",
        body=COMMON + "\n\n" + scope('T54') + "\n\n" + PROSE("t54-body") + " " + COMMENT_RULE,
        done=PROSE("t54-done"),
        flight=FLIGHT.replace("{own}", "You own the T54 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " " + PROSE("t54-checks"),
    ),
}
