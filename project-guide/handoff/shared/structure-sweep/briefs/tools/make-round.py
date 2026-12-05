"""Write the writer briefs of one round of the structure sweep.

Usage: python3 -I make-round.py <round number> <full SHA of the pushed tip of origin/entropy/gate> [--check]
With --check it builds every brief and runs every refusal but writes nothing: use it to test a
change to this tool on earlier rounds, whose briefs were already delivered and must not change.
The units of round N are the dict UNITS in units-rN.py beside this file; that file may use
BASE, DELETE, NODE_CHECKS and GODOT_CHECKS from here. Each unit has: branch, findings, body,
done, flight, checks.
Safe to rerun: it overwrites r<N>-<unit>.md beside the other briefs and nothing else.
Two shapes of unit: one that runs no Godot (scripts and pages), and one that
changes the game's tree and runs `npm run sketch:fast` once.
"""
import json
import pathlib
import re
import runpy
import subprocess
import sys

CHECK_ONLY = sys.argv[3:] == ["--check"]
assert len(sys.argv) in (3, 4) and (len(sys.argv) == 3 or CHECK_ONLY), "usage: make-round.py <round> <base SHA> [--check]"
ROUND, BASE = sys.argv[1:3]
parsed = subprocess.run(["node", str(pathlib.Path(__file__).with_name("parse-workflows.mjs"))], capture_output=True, text=True, timeout=60)
assert parsed.returncode == 0, parsed.stdout
assert re.fullmatch(r"[0-9]+", ROUND), "pass the round number first"
assert re.fullmatch(r"[0-9a-f]{40}", BASE), "pass the full 40-character SHA of origin/entropy/gate"
OUT = pathlib.Path(__file__).resolve().parent.parent
FROZEN = json.loads(subprocess.run(["git", "show", f"{BASE}:scripts/ci/dated-records.json"], cwd=OUT, capture_output=True, text=True, check=True).stdout)["frozen"]
assert FROZEN, "scripts/ci/dated-records.json at the base lists no frozen page"

LONG = (
    "Never end your turn while a command you started still runs. Your shell tool may stop a command after ten minutes. "
    "If a command can run longer than that, write a script file `artifacts/local/<name>.sh` holding the line `nohup <command> > artifacts/local/<name>.log 2>&1 & echo $! > artifacts/local/<name>.pid`, run it by name, read the process id from the `.pid` file (never type `&` or `$!` on the shell line), "
    "and wait for it with `caffeinate -w <process id>` started as a background shell task with a long timeout (your shell tool's `run_in_background` with a timeout up to 7200000 ms), then wait on that task with your host's background-wait tool (`t3_background_wait` in T3 Code) before you do anything that needs its result; a plain foreground wait is cut at ten minutes, and `sketch:fast` calls took 17 to 35 minutes on 4 December 2026, mostly waiting for a machine slot. "
    "When you need both the plain `sketch:fast` call and an extra `--test` call, start both from one script file so they queue side by side. Read the log once the process has exited. This background wait replaces the foreground `caffeinate -w` wait that the rules page's hard limits describe."
)

DELETE = (
    "**Deleting.** Andrew approved deleting what the surveys listed as having no caller (27 November 2026, ruling `es`: "
    "`git show origin/entropy/gate:project-guide/handoff/DECISIONS.md | grep 'Ruling es'`). A survey can be wrong and the tree has moved since, "
    "so prove each delete first. A caller is anything that loads, runs or imports the file or calls the name: another script, a scene or resource file, "
    "a string call (`call(\"name\"`, `has_method(\"name\"`, `Callable(x, \"name\")`, a `load(` of a path built from parts), a line in `package.json`, "
    "a workflow under `.github/`, a hook under `scripts/hooks/`, a skill under `.agents/skills/`, a shell or Python helper, or a page that tells a reader to run it. "
    "Search the whole repository, not one folder. A page or a ledger that only mentions the name in a record of past work is not a caller: leave that record as it is. "
    "Keep whatever has a caller and name the caller in your report. Files that only call each other are dead together."
)

STANDING = (
    "## Mistakes earlier units made\n\n"
    "Each of these sent a unit back from review at least once. Check your work against every one before you hand in.\n"
    "1. **A check that passes when it read nothing.** A test or tool you add or change must fail when it cannot read or compare its input: a folder that does not open, an empty file list, an empty read, a pattern that does not compile, a command that exits non-zero or prints nothing. "
    "A Godot test that reads source to enforce a rule does every read through `sketches/core-loop/tests/support/source_scan.gd` (`SourceScan.matching` for the files that match, `SourceScan.captures` for what each match captured) and holds no `FileAccess`, `DirAccess` or `RegEx` of its own. "
    "Write each such check as \"the files that match equal exactly this list\", and say in your report how the check fails on the code before your change.\n"
    "2. **A pattern narrower than the language.** A pattern for a declaration must allow `static` and an annotation on the same line: start it with `(?m)^\\s*(?:static\\s+|@[a-z0-9_]+(?:\\([^)]*\\))?\\s+)*`.\n"
    "3. **A forwarding copy left behind.** When you move a function or a constant, delete the old one and change its callers. Keep a one-line forwarder only for a caller outside the folders you may change, and name that caller.\n"
    "4. **A test weakened in passing.** When a signature changes or gains an optional argument, read every test that calls it and confirm each still exercises what its label says.\n"
    "5. **An edited record.** Never edit a dated record of past work, not even a path that moved: ledgers, receipts, wave memos, the survey files, entries in `sketches/core-loop/DESIGN-NOTES.md`, and dated specs such as `design-v3/SKILL-BAR.md`, `design-v3/FEEL-READABILITY.md`, `design-v3/pilots/*.md` and `research/comps/*.md`. Live pages you do keep current: `ARCHITECTURE.md`, `CONTRACTS.md`, `VISUAL-LANGUAGE.md` and every `SEAMS.md`. "
    "The pre-push hook and CI refuse any change to a page listed as frozen in `scripts/ci/dated-records.json` (`node scripts/dated-records.mjs`), even a path that moved: today " + ", ".join(f"`{p}`" for p in FROZEN) + ".\n"
    "6. **A stray file committed.** Stage files by name. Never `git add -A` or `git add .`: your checkout may hold an untracked `node_modules` link.\n"
    "7. **A test filter that matched nothing or everything.** `npm run sketch:fast` refuses an argument it does not know. Each `--test` takes one pattern matched against the test file's name, and each is its own argument: `--test unit_suite_test --test boss_owners_test`. A `--test` replaces the tests the call would have picked from your changed files; it never adds to them, so the call that qualifies your unit carries no `--test`.\n"
    "8. **A grown list.** `scripts/sketch-lint.baseline.json` only shrinks. If it conflicts when you merge, keep the integration branch's blocks and remove only what `npm run sketch:lint` says no longer offends.\n"
    "9. **Git started by hand in a script.** A Node script starts git through `scripts/lib/git.mjs`, which reads the repository of its `cwd` even inside a git hook.\n"
    "10. **A pin that holds only on the machine that made it, and a report sent before CI answered.** You work on a Mac (arm64); the pull request's CI runs Linux on x86-64, where floating-point results can differ in the last bit. "
    "A test that pins bytes or hashes of computed floats (mesh arrays, audio samples, positions after a simulation) recorded on one of them fails on the other: make such a test exact only on the platform its pin names and tolerant elsewhere, and never round and then hash. "
    "After your last push, read the pull request's CI (`gh pr checks <number>`) and put its lines in your report. The Node jobs answer within two minutes and the Godot job within about ten: read it again a few times over that span, with real work or a single plain command between reads, not a sleep, a loop or a watch flag, which your host forbids. "
    "If a check is still pending when you report, name it and say so plainly; the coordinator reads CI again before merging, so a pending check does not make your report `ISSUES`. A red check that your change caused is yours to fix before you report; one it did not cause, name with the reason.\n"
    "11. **A command that stops at a permission prompt.** Nobody is there to answer a prompt, so a writer that meets one sits idle until someone notices; eight units lost between half an hour and five hours each this way. Two causes are known exactly. "
    "First, never run `gh api` or `gh repo`: the project's settings and its safety hook (`.agents/hooks/safety-gate.mjs`) refuse every one, and an older checkout asks instead, which stalls a writer nobody answers. Read CI with `/opt/homebrew/bin/gh pr checks <number>`, and fetch what a run uploaded with `/opt/homebrew/bin/gh run download <run> -D artifacts/local/ci-<run>`. "
    "Second, run every `git push` and every `gh` command alone as its own call with nothing else on the line: no `export`, no shell variable (not even `$PATH`), no `&&`, no pipe; write `git push origin <your branch>` and call `gh` by its full path. The line this brief has you start shell calls with does not go on a push or a `gh` call. "
    "For every other call, keep to one plain command with literal paths and values: no `$(...)` or backticks, no variable set and then used in the same command (`H=...; HOME=\"$H\" ...`), no heredoc (`<<'EOF'`), and no long chain of unlike commands. "
    "Edit files with the file edit tool, never with a script typed into the shell. For anything longer, write a small script file under `artifacts/local/` with the file tool and run it by name; put the `export` lines a command needs inside that file. "
    "To read a CI log, send it to a file (`/opt/homebrew/bin/gh run view <run> --log-failed > artifacts/local/<name>.log`) and search the file. If a command is refused or asks for approval anyway, reshape it and go on; never wait on it.\n"
    "12. **A source guard in a slow test.** A check that reads source across a folder makes the test that holds it run on every change to that folder (`scripts/ci/selection-mutation.test.mjs` lists those tests). Put such a check in a case under `sketches/core-loop/tests/unit/`, which `unit_suite_test` already runs on every change, not in a test that boots a game; and scan only the files the rule is about.\n"
    "13. **A stand-in that lacks the new call.** When a caller moves from a loose read (`get(\"_field\")`, `has_method`, a field read that is null on other objects) to a real call, every object that reaches that caller must have the call: real classes, and the stand-ins under `sketches/core-loop/tests/doubles/`, `tests/support/` and the inner classes of tests and tools. Search for the kinds and groups that reach the caller (for example every object spawned with `kind = \"warden\"`), give each stand-in the call with the value the old read gave, and run the tests that spawn it. On 29 November 2026 a Warden read moved to `is_charging()` and seventeen spine tests raised a script error, because their stand-in enemy had no such call and the fast check did not pick them."
)

HEAD = """You are the writer of unit {unit} of the Scrapkeep structure sweep. Scrapkeep is a Godot 4.7.2 GDScript game under `sketches/core-loop` with a Node toolchain under `scripts/`. The sweep removes duplicate code, dead code, wrong-way dependencies and facts kept in two places, without changing anything a player or a test can observe.

## Read first

Run `git fetch origin`. The sweep's own pages are on your base; read them at the base with `git show`, since your checkout may start on another commit:
1. `git show {base}:project-guide/handoff/STRUCTURE-SWEEP.md`, the section "Rules for every writer". Those rules bind you: hard limits, set up, work order, checks and hand in. Follow them exactly.
2. {findings}
Also read `AGENTS.md` in your checkout. A survey finding can be wrong in detail, and line numbers have moved since the survey: confirm each item in the code before you change anything, and report any that is not as described.

## Base and branch

Base commit: `{base}` (a pushed tip of `origin/entropy/gate`). Branch: `{branch}`. Your checkout may start on another commit: create your branch from the base (`git switch -c {branch} {base}`), and stop with `BLOCKED` if `git rev-parse HEAD` does not print the base afterwards.

## The unit

{body}

For every change: find every caller first, weigh at least two options, and take the one that leaves the least code and adds no new layer. If the cheapest option for one item still adds more code or indirection than the problem it removes is worth, leave that item and say so with the reason: a left item with a reason is a good result, a forced fix is not. When a new call or a new home replaces an old one, move every caller in the same commit and delete the old one; no forwarding copy stays behind. Add no code comments (the repo's rule in `CONTRIBUTING.md`, "Editing conventions"). No test may be deleted or weakened, except a test whose only subject is a file this brief has you delete. Never edit any `package.json`. Never change a line of a dated record of past work (a ledger, a receipt, a wave memo, a survey file, a snapshot kept verbatim, an entry in a notes log such as `sketches/core-loop/DESIGN-NOTES.md`): it keeps the names and paths it was written with, and a new fact goes in the page that describes the project today. Stage files by name, never with `git add -A` or `git add .`. Any check, guard, test or tool you add or change must fail, not pass, when it cannot read, find or compare its input (a folder that does not open, an empty file list, an empty read, a failed `git` call, a pattern that does not compile, a missing argument): cover each such case with a test and name them in your report. Never add an entry to `scripts/sketch-lint.baseline.json`; the lint fails when one of its lists grows against the base, so fix the offence instead. Before your final push, run `git fetch origin` and merge the pushed tip of `origin/entropy/gate` into your branch (a merge, never a rebase). If that tip is newer than your base, resolve any conflict by keeping both sides' intent, make any generated file again instead of picking a side, rerun every check on the merged head with that tip as the base, and name the tip's full SHA in your report. A unit that does not merge cleanly onto the integration branch goes back to its writer before its review. Merge the tip once, right before your last check, and not again: if the tip moves after that check started, do not merge it and do not rerun your checks, unless `git merge-tree --write-tree origin/entropy/gate HEAD` reports a conflict. The coordinator merges your head onto the newer tip and reruns your focused tests there (on 4 December 2026 a writer reran a 40-minute check only because another unit landed while it pushed). One commit for each part, unless the parts paragraph above names a different split, which then wins; a pin that must fail on the base goes in the same commit as the change that makes it pass, so no commit is red.

Done looks like: {done}

{standing}

{flight}

## Checks

{checks} {long} Do not start sub-agents.

## Hand in

As the rules page says: push, open a draft pull request against `entropy/gate` titled `{unit}: ...`, and end your final message with the line `PR <full URL>, head <SHA>, checks and reviews <state>`. Lead with `PASS`, `ISSUES` or `BLOCKED`. For each part say what changed and give the `git grep` output that shows the old form is gone; list anything you left, with the reason. If the push is declined, do not try another way: report `BLOCKED` with the local commit SHA. Name your model and effort in the receipt.
"""

NODE_CHECKS = (
    "This unit changes no file the game loads, so do not run Godot or `npm run sketch:fast`{node_exception}. Where this paragraph and the rules page's \"Checks\" differ, this paragraph wins; say in the pull request text which of the rules page's checks you did not run and why. Start every shell line with `export PATH=/opt/homebrew/bin:$PATH`. "
    "After your last commit run: `npm test`; `node scripts/ci/node-tests.mjs --shuffle`; `npm run lint:js`; `npx oxfmt -c scripts/ci/oxfmt.json --check <each .mjs or .js file you changed>`; `node scripts/ci/format-changed.mjs --base {base}` (the format check CI runs; the full `npm run format:check` is red on files no unit touched, LEAD-42); "
    "`npm run sketch:lint`; `npm run check:project`; `npm run check:docs`; `npm run check:skills`. `npm test` lists its test files from the disk, so a new `*.test.mjs` file under `scripts/` runs without any list to edit. "
    "Rerun a red alone before you call it red, and check a red on the base (`git stash` is forbidden here: use `git worktree add` on the base or `git show {base}:<file>`) before you call it yours."
)

GODOT_CHECKS = (
    "Start every shell line with `export PATH=/opt/homebrew/bin:$PATH GODOT_BIN=\"$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot\"`, and run Godot only with `HOME` set to a scratch folder under `artifacts/local/` as the rules page says. "
    "After your last commit make one call of `npm run sketch:fast -- --base {base}`; it picks tests from the changed files and may wait several minutes for a machine slot before it starts: wait for it, and make one call rather than several. If you merged a newer gate tip, use that tip's full SHA as `--base` in this call and in every other check instead. "
    "Then `npm run sketch:lint`, `npm test`, `npm run lint:js` and `npm run check:docs`. Known failures that are not yours: `tests/slice1_patch_and_w1_craft_test.gd` and `tests/stage_modifier_test.gd` are red on `main` on this machine; rerun any other red alone before you call it red, and call a red old only when it is red on `main`, not when it is red on the integration branch. "
    "When you change or add a script under `sketches/core-loop/src` or `tools`, the call above also picks every test that scans whole folders through `tests/support/source_scan.gd` (`tests/profile_purity_test.gd` among them), so you need no second call for those."
)

PROSE_DIR = pathlib.Path(__file__).with_name(f"units-r{ROUND}")


def PROSE(name):
    return (PROSE_DIR / f"{name}.md").read_text(encoding="utf-8").strip()


UNITS = runpy.run_path(str(pathlib.Path(__file__).with_name(f"units-r{ROUND}.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS, PROSE=PROSE))["UNITS"]

UNITS_TSV = subprocess.run(["git", "show", f"{BASE}:project-guide/handoff/shared/structure-sweep/units.tsv"], cwd=OUT, capture_output=True, text=True, check=True).stdout
LANDED = {row.split("\t")[0] for row in UNITS_TSV.splitlines()[1:] if row.count("\t") >= 4 and row.split("\t")[4] == "landed"}


def drop_landed(flight, unit):
    start = flight.find("until it lands: ")
    if start < 0:
        return flight
    start += len("until it lands: ")
    entries, depth, mark, i = [], 0, start, start
    while i < len(flight):
        c = flight[i]
        depth += c == "("
        depth -= c == ")"
        if depth == 0 and flight.startswith("; ", i):
            entries.append(flight[mark:i])
            mark = i + 2
        elif depth == 0 and c == "." and flight[i - 1] == ")":
            entries.append(flight[mark:i])
            break
        i += 1
    else:
        return flight
    kept = [e for e in entries if e.split(" (", 1)[0] == unit or e.split(" (", 1)[0] not in LANDED]
    return flight[:start] + "; ".join(kept) + flight[i:]


for unit, u in UNITS.items():
    u["flight"] = drop_landed(u["flight"], unit)

for unit, u in UNITS.items():
    asked = " ".join(u[k] for k in ("body", "done", "flight"))
    named = sorted(p for p in FROZEN if p in asked and p not in u.get("frozen_named", ()))
    assert not named, f"{unit}: the brief names frozen dated pages {named}; reword it, or list them in frozen_named when the brief only tells the writer to leave them"

for unit, u in UNITS.items():
    text = HEAD.format(unit=unit, base=BASE, long=LONG, standing=STANDING, **u)
    assert "in that same call" not in text, f"{unit}: a brief may not tell the writer to add --test to the qualifying call (mistake 7); name left-out tests in a separate extra call"
    bare = re.findall(r"--test [\w*.-]+ (?!--)[a-z][\w*.-]*_test\b", text)
    assert not bare, f"{unit}: sketch:fast takes one name per --test (mistake 7); write --test before each of {bare}"
    stale = [s for s in re.findall(r"(?:--base |\b[Bb]ase:? (?:the entropy/gate tip )?`?)([0-9a-f]{7,40})\b", text) if not BASE.startswith(s)]
    assert not stale, f"{unit}: the prose names {stale} as its base, but this round's base is {BASE[:9]}; the gate moved after the draft, so point the prose at the new base"
    nobase = re.findall(r"check:token-diff`?(?! -- --base)", text)
    assert not nobase, f"{unit}: `npm run check:token-diff` with no `-- --base` compares against origin/main and cannot print identical; write `npm run check:token-diff -- --base origin/entropy/gate`"
    assert "$TLA2TOOLS" not in text, rf"{unit}: $TLA2TOOLS is unset on this Mac and the rules forbid shell variables; write --jar /Users/hanabanana/.local/share/tlc/tla2tools-1.7.4.jar and put /opt/homebrew/opt/openjdk/bin on PATH"
    for pin in re.finditer(r"Commit (\d+)[^.]{0,40}\bpin\b", text):
        seg = re.split(r"Commit \d+", text[pin.end():], maxsplit=1)[0]
        assert not ("red on the base" in seg and "same commit" not in seg), f"{unit}: commit {pin.group(1)} is a pin shown red on the base in a commit of its own; a pin that fails on the base goes in the same commit as the change that makes it pass"
    home = re.search(r"/(?:Users|home)/[A-Za-z0-9._-]+/", text)
    assert not home, f"{unit}: names a local home folder ({home.group(0) if home else ''}); briefs are pushed, so name a repo file or say 'your real home folder'"
    for typed in re.finditer(r"`((?:git|npm|node|sh|python3|npx) [^`]*)`", text):
        assert "${" not in typed.group(1) and "$(" not in typed.group(1), f"{unit}: `{typed.group(1)}` uses a shell variable or command substitution on the writer's shell line; write the value out or use a script file"
    for typed in re.finditer(r"`((?:git|grep|sed|perl|node|npm|python3|sh) [^`]*)`", text):
        cmd = typed.group(1)
        assert cmd.count("'") % 2 == 0, f"{unit}: `{cmd}` has an unclosed single quote; a backtick inside the command ends the code span, so write it as \\x60"
        assert " | " not in cmd.replace("' | '", ""), f"{unit}: `{cmd}` pipes one command into another, which the rules page forbids on the writer's shell line; use one command (for example perl -ne) or a script file"
        assert not re.match(r"(?:grep|sed [^|]*\| grep) .*-[a-zA-Z]*P", cmd), f"{unit}: `{cmd}` runs grep -P, which the Mac's /usr/bin/grep rejects; use git grep -P or perl"
    for typed in re.finditer(r"`(git grep [^`]*)`", text):
        cmd = typed.group(1)
        assert not (re.search(r"\s-[a-zA-Z]*E", cmd) and re.search(r"\\[sbdwSBDW]", cmd)), f"{unit}: `{cmd}` uses `\\s`, `\\b`, `\\d` or `\\w` under `git grep -E`, which the Mac's git grep ignores, so it never matches; use `git grep -P`"
    for typed in re.finditer(r"`([^`]*)`", text):
        cmd = typed.group(1)
        assert not (cmd.startswith(("echo $!", "nohup ")) and not cmd.endswith(".pid")), f"{unit}: `{cmd}` is a background start or a shell variable typed on the writer's shell line; put it in a script file under artifacts/local/ that writes a .pid file"
    owned = re.search(rf"\b{unit} \(([^)]*)\)", u["flight"])
    if "do not run Godot" in text and owned:
        game = [p for p in re.findall(r"`([^`]+)`", owned.group(1)) if p.startswith("sketches/core-loop/")]
        assert not game, f"{unit}: the brief says not to run Godot or sketch:fast, but the unit owns {game}, and sketch:fast gives every change under sketches/core-loop a Godot stage; give it GODOT_CHECKS"
    path = OUT / f"r{ROUND}-{unit.lower()}.md"
    if not CHECK_ONLY:
        path.write_text(text)
    print(path.name, len(text.split()), "words", "(checked, not written)" if CHECK_ONLY else "")
