export const meta = {
  name: 'brief-check',
  description: 'One read-only critic per writer brief checks it against its scope page and the rules page before the writers start',
  phases: [{ title: 'Check' }],
}
const UNITS = args.units
const ROUND = args.round
const SCOPE_ROUND = args.scopeRound ?? args.round
const BRIEFS = args.briefs
const SCOPES = args.scopes
const CODE = args.code
const CARRIED = args.carried ?? {}
const scopeRound = (u) => CARRIED[u]?.round ?? SCOPE_ROUND
const scopesAt = (u) => CARRIED[u]?.scopesAt ?? SCOPES
const SCHEMA = {
  type: 'object',
  properties: {
    unit: { type: 'string' },
    blocking: { type: 'array', items: { type: 'string' } },
    notes: { type: 'array', items: { type: 'string' } },
  },
  required: ['unit', 'blocking', 'notes'],
}
const prompt = (u) => `You check one writer brief before a writer starts on it. Read-only: write nothing, change no file, start no sub-agent.

Repository: /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/briefs (a git worktree of the Scrapkeep repo). Prefix every shell line with \`export PATH=/opt/homebrew/bin:$PATH\`.

Read in full:
1. The brief: \`git show ${BRIEFS}:project-guide/handoff/shared/structure-sweep/briefs/r${ROUND}-${u.toLowerCase()}.md\`. If its base SHA differs from ${CODE}, ignore that mismatch.
2. Its scope page, which the brief cites: \`git show ${scopesAt(u)}:project-guide/handoff/shared/structure-sweep/briefs/scope-r${scopeRound(u)}-${u.toLowerCase()}.md\`
3. The rules page section the brief names: \`git show ${CODE}:project-guide/handoff/STRUCTURE-SWEEP.md\` (section "Rules for every writer").
The code is at commit ${CODE} (read with \`git show ${CODE}:<path>\` or \`git grep -n -P ... ${CODE} -- <path>\`; never -E with \\b).

Find only problems that would make a careful writer do the wrong thing or get stuck:
- a place where the brief and the scope page (or the rules page) disagree and the brief does not say which wins on that point, or says the opposite of what the code shows;
- an instruction that cannot be carried out on the code at that commit (a file, function, line, value or test that does not exist as described), or a check that cannot pass as written;
- a file the brief tells the writer to change that the brief's own "Other units are in flight" paragraph says another unit owns;
- a done item that contradicts a part;
- a check command the brief names that does not exist (an npm script, a test file, a flag).
- a part that deletes or renames a function, constant or file while a later part moves its callers (the rules page says every caller moves in the same commit), so a commit in between does not run;
- a check the brief asks for that cannot pass at that commit for a reason outside the unit (for example a command already red on the base);
- a command the brief tells the writer to run that uses a shell variable, a pipe, a heredoc or command substitution, which the rules page forbids for writers (give the plain command, or a script file);
- a Godot test the brief has the writer add or change that prints output with a line starting with \`ERROR\` (a child's push_error, a failed JSON parse of an empty or missing file) on a passing run: the runner in \`scripts/lib/godot-test-runner.mjs\` fails any such test even when every check passes;
- a search the brief names that can pass while the old form is still there: a pattern that matches unrelated lines (run it at that commit and count), a path set that takes in a dated or frozen page the writer may not edit, or \`git grep -w\` with an alternation of names where one is a prefix of another (\`-w\` takes the first alternative and misses the longer name; ask for \`-P '\\b(a|b)\\b'\`).
Verify every claim you report against the code at ${CODE}. Do not report style, wording, or things the brief already settles. Put each blocking problem in \`blocking\` as one plain sentence with the fix; put smaller points in \`notes\`. Set unit to "${u.toUpperCase()}".`
phase('Check')
const results = await parallel(UNITS.map(u => () => agent(prompt(u), { label: `check:${u}`, phase: 'Check', schema: SCHEMA })))
return results.filter(Boolean)
