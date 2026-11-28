"""Units of round 31, read by make-round.py. G20 builds the lever that removes the comments the project's own rule forbids: one module that decides which comment lines may stay, and a codemod that deletes the rest, proved on `scripts/`."""
FLIGHT = (
    "Other units are in flight: one works in `src/core/flow.gd`; one replaces raw group and layer strings in about twenty scripts under `src/`; one turns around the loads of four styling scripts under `src/ui`; "
    "one changes rules L14 and L21 in `scripts/sketch-lint.mjs` and the reset in `src/core/model_file.gd`; and one deletes the comments the structure sweep itself added, in about forty-five files, most of them tests. "
    "You add new files under `scripts/` and edit only comment lines of existing `.mjs` files under `scripts/`, so a conflict is unlikely; if `git merge origin/entropy/gate` conflicts in a comment line, take the integration branch's code and delete the comment. "
    "The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push)."
)

COMMON = (
    "Gemini 4 Neon's quota is out, so a fresh Claude Opus 5.5 session at high reviews this unit in its place (ruling em in `project-guide/handoff/DECISIONS.md`); nothing changes for you. "
    "Make every edit with your file tools, not with a script typed into the shell (running the codemod you build is the one exception, and the point of the unit). Run your checks on this Mac only; start nothing on the Linux PC. "
    "Do not edit any `package.json`: the codemod runs as `node scripts/strip-comments.mjs`, with no new npm script and no new dependency. "
)

UNITS = {
    "G20": dict(
        branch="entropy/g20-one-judge-of-comments",
        findings="`CONTRIBUTING.md` (\"Editing conventions\": comments survive only for unchangeable external Godot, OS, driver or hardware quirks and machine-parsed headers); the Comment Sicko agent's rules at `/Users/hanabanana/.claude/plugins/cache/cursor-plugins/pstack/0.15.48/agents/comment-sicko.md` (read them as the standard for what is outside our code; where they keep a doc comment or a license header, the project's rule is stricter and wins); and every script that reads a comment line of a source file (find them: search `scripts/`, `sketches/core-loop/tools`, `sketches/core-loop/tests` and `.github` for code that reads lines starting with `#` or `//`, such as the `# smoke:` and `# fast-lane sources:` headers that `scripts/sketch-fast.mjs` and `scripts/sketch-smoke.mjs` read).",
        body=(
            COMMON + "\n\n"
            "**Why.** The project's rule says a comment survives only for an outside quirk we cannot change or a header a tool reads. Nothing enforces it. Today the tree holds about 17,800 comment lines: about 17,080 in `sketches/core-loop/tests`, 292 in `src`, 215 in `tools`, and 22 in the `.mjs` files under `scripts/`. Every work order repeats \"add no code comment\" because no check does it. Deleting 17,800 lines by hand is slow and uneven, and a lint rule with a 1,000-entry list would churn every unit's merge. So the order is: build one judge and one codemod here; later units run the codemod over the game's tree a slice at a time and fix what breaks; the last slice turns on a lint rule with no list at all. This unit builds the judge and the codemod and proves them on `scripts/` only. It deletes nothing under `sketches/`.\n\n"
            "**Part 1: one judge, `scripts/lib/comment-lines.mjs`.** Given a file's text and its kind (`.gd`, `.gdshader`, `.mjs`), return every comment in it with its line, its text, whether it is whole-line or trailing, and its class: `machine` (a header a named reader reads), `quirk` (a kept note on an outside quirk), or `other`. Rules:\n"
            "- **Machine-read prefixes come from their readers.** List each prefix (with the shebang and `# shellcheck`) in one table beside the file and function that reads it, and add a test that fails when a listed prefix has no reader left in the tree (read the reader's source for the prefix, so a deleted reader turns the test red). A prefix with no reader is not on the list.\n"
            "- **A kept quirk note says so.** It starts `# quirk:` in GDScript and `// quirk:` in a shader or JavaScript, followed by the note. That is a header the judge reads, so it is honest under the rule; a reviewer judges whether the quirk is really outside our code. Add one sentence to `CONTRIBUTING.md` under \"Editing conventions\" naming the tag and the two tools. Nothing else in the page changes.\n"
            "- **Strings are not comments.** In GDScript, a `#` inside `\"...\"`, `'...'`, `\"\"\"...\"\"\"`, `'''...'''`, a raw string `r\"...\"`, a StringName `&\"...\"` or a NodePath `^\"...\"` is text, and so is an escaped quote inside them; a colour such as `\"#ff0000\"` must not read as a comment. In JavaScript, strings, template literals with `${...}` and `/* ... */` blocks; say what you do about a regular-expression literal that holds `//`, and test it. In shaders, `//` and `/* ... */`.\n"
            "- **When the judge cannot tell**, it says so for that file (an unclosed string, for example) and the codemod leaves the file untouched and lists it.\n"
            "Tests through the real function, on small texts: every string form above, a colour string, a trailing comment after code, a comment inside a multi-line array, a `#` in a string on a line that also ends in a comment, a tagged quirk, each machine prefix, and a file the judge refuses.\n\n"
            "**Part 2: one codemod, `scripts/strip-comments.mjs`.** Takes paths (files or folders) and three modes:\n"
            "- `--dry-run`: changes nothing; prints each file with the number of comments it would delete, then a total for each top folder.\n"
            "- `--candidates`: changes nothing; prints each `other` comment that names something outside our code (Godot, the engine, a renderer, a driver, Vulkan, Metal, an OS, macOS, Linux, Windows, headless, thread-safe, a GPU, a platform, an exported build; choose the word list and test it), so whoever runs a slice can tag the true quirks before deleting.\n"
            "- the default: deletes every `other` comment. A whole-line comment's line goes; a trailing comment goes with the whitespace before it, and the code before it stays byte for byte. Where it removes lines it never leaves more than two blank lines in a row, and it never leaves a blank line as the first line of an indented block. Nothing else in the file changes.\n"
            "It must be idempotent (a second run changes nothing; test it) and must never touch a file outside the paths it is given or a file the judge refused.\n\n"
            "**Part 3: prove it on a real slice.** Run `--candidates` and then the default on `scripts/`, for `.mjs` files only. For each of the 22 or so comment lines there, decide by the rules before you run it: tag a true outside quirk, leave a machine-read line, and let the rest go. Then the Node tests, `npm run lint:js` and the docs check must pass. Also run `--dry-run` on `sketches/core-loop/src`, `sketches/core-loop/tools` and `sketches/core-loop/tests` and `--candidates` on `sketches/core-loop/src`, and put the totals and the candidate count by folder in your report (not in a committed file). Those runs change nothing.\n\n"
            "One commit for each part."
        ),
        done="one module decides for every comment in a `.gd`, `.gdshader` or `.mjs` file whether it is a machine-read header (with its reader named and tested), a tagged quirk, or other, and handles every string form; one codemod deletes the others idempotently and touches nothing else; `CONTRIBUTING.md` names the tag and the tools in one sentence; the `.mjs` files under `scripts/` hold no comment the rule forbids; and the report gives the dry-run totals for the game's tree.",
        flight=FLIGHT,
        checks=NODE_CHECKS.format(node_exception="", base=BASE),
    ),
}
