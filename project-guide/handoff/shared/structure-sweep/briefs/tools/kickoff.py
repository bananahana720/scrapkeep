import sys
u, branch, rnd, B, BR = sys.argv[1:6]
assert len(B) == 40 and len(BR) == 40, "usage: kickoff.py <unit> <branch> <round> <full base sha> <full briefs sha>"
print(f"""Read /Users/hanabanana/.claude/plugins/cache/cursor-plugins/pstack/0.15.48/skills/poteto-mode/worker.md before anything else.

You are the writer of unit {u} of the Scrapkeep structure sweep. Your brief is the whole task:
1. `git fetch -q origin`, then read it in full: `git show {BR}:project-guide/handoff/shared/structure-sweep/briefs/r{rnd}-{u.lower()}.md`.
2. `git checkout -B {branch} {B}`, then `git rev-parse HEAD` must print {B}; stop and report on a mismatch.
3. Do the brief exactly. Run every shell, Godot, test and lint command in the foreground to completion, and never end a turn while a command still runs in the background. Never run `gh api` or `gh repo`. No force-push, no `--no-verify`.
4. Push the branch and open a draft pull request into `entropy/gate` titled `{u}: <what is true after it lands>`, with the body the brief asks for. Before your final message, run `git ls-remote origin {branch}` and confirm it prints your head SHA; a report whose branch is not on origin is not done, so finish the push first.

End your final message with this line: PR <full URL>, head <SHA>, checks and reviews <state>.""")
