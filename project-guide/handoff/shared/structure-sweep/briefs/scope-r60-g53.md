# Scope of unit G53, round 60

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G53: The safety hook refuses `gh api` in a session nobody watches, instead of asking

**Why.** LEAD-369 (pool.tsv line 588, open, kind G, risk medium) is real, but it blames the wrong file. Unit T25's writer was Claude Opus 5.5 (units.tsv line 205). Claude Code never runs `.agents/hooks/safety-gate.mjs`: only `.agents/hooks.json` (Antigravity) wires it, and its matcher lists Antigravity tool names (`run_command|edit_file|...`). The ask that held T25 for two hours came from `.claude/settings.json` `permissions.ask` lines 77-78, `"Bash(gh repo *)"` and `"Bash(gh api *)"`. The Antigravity hook makes the same ask at safety-gate.mjs:476-478, so a Gemini 4 Neon writer would stall the same way.

**No reliable way to tell a delegated session from Andrew's.**
- The documented PreToolUse input fields are session_id, transcript_path, cwd, permission_mode, hook_event_name, tool_name, tool_input and tool_use_id. `agent_id`/`agent_type` appear only for in-process subagents, not for separate T3 threads.
- `permission_mode`: T3 `delegate_task` sets `runtimeMode` to `inherit` by default, so writers run in the Gate's own mode and the field reads the same for both.
- Environment variables, read in the installed Claude Code 2.1.333 binary:
  - `CLAUDE_CODE_SESSION_ATTENDED` is `fx()?"1":"0"`. `fx()` is true only for an interactive terminal or a set list of desktop/IDE entry points. `t3-code` is not on that list, so it reads 0 in Andrew's Gate chat as well as in writers.
  - `CLAUDE_CODE_CHILD_SESSION=1` is set in every shell a session spawns.
  - `T3CODE_THREAD_ID` is present in every thread.
  - The ATTENDED variable is also undocumented.
- `permissions.denyInsteadOfPrompting` exists, but the binary says project and local settings ignore it. It only works from user settings or `--settings`, which is outside the repo and not something the Gate can pass through `delegate_task`.
- The cwd (main checkout versus worktree) is fragile: the Gate also works in worktrees.
- The Antigravity hook payload, as the hook and its tests use it, carries only `toolCall` and `cwd`.

**Next best lever:** refuse these commands in every session. The writer rules already forbid them (STRUCTURE-SWEEP.md line 98), and no repo procedure uses them. `git grep -P 'gh (api|repo)'` over `*.md`, `*.mjs`, `*.js`, `*.json`, `*.sh` and `*.toml` found only the settings, the hook, its test, STRUCTURE-SWEEP.md (lines 98 and 274), and docs.md (frozen). Searching for `["']gh["']\s*,\s*\[\s*["'](api|repo)` found no script that spawns them.

**Cost:** a project deny cannot be undone by a local allow, so Andrew also loses the in-chat confirm for `gh api`/`gh repo`. He can still run them in his own terminal. Record this as a one-line assumption he can overturn.

A smaller-scope alternative was rejected: a new Claude PreToolUse hook that denies only when `CLAUDE_CODE_SESSION_ATTENDED=0`. It adds a layer, rests on an undocumented variable, and would still deny in Andrew's T3 Gate chat.

**Files it would change.**
- .claude/settings.json
- .agents/hooks/safety-gate.mjs
- tests/antigravity-hooks.test.js
- project-guide/handoff/STRUCTURE-SWEEP.md (the one sentence at line 98 only)

**Searches it ran.**
- git grep -n -l 'safety-gate' TIP -> 12 files: .agents/hooks.json, .agents/rules/godot-core-loop.md, GEMINI.md, artifacts/ai-first-audit-2026-11-25/{AI-FIRST-AUDIT-2026-11-25.md,decisions.tsv}, docs/project/AI-WORKFLOW.md, STRUCTURE-SWEEP.md, structure-sweep/{docs.md,pool.tsv,units.tsv}, scripts/ci/affected.test.mjs, tests/antigravity-hooks.test.js. None needs a change besides the files owned (AI-WORKFLOW.md:28 stays true).
- git grep -n -P 'gh api' TIP -- '*.md' '*.json' '*.mjs' '*.js' '*.toml' '*.sh' (excluding pool.tsv) -> 5 hits: safety-gate.mjs:477, .claude/settings.json:78, STRUCTURE-SWEEP.md:98, STRUCTURE-SWEEP.md:274 (R2 row, a record, leave), tests/antigravity-hooks.test.js:175
- git grep -c -P 'gh repo ' TIP -- '*.md' '*.mjs' '*.js' '*.json' '*.sh' -> safety-gate.mjs 1, .claude/settings.json 2, AI-FIRST-AUDIT md 1 (record), docs.md 1 (frozen), tests/antigravity-hooks.test.js 3
- git grep -n -P `'["']gh["']\s*,\s*\[\s*["'](api|repo)'` TIP -> 0 hits (no script spawns gh api/repo)
- git grep -n -P 'gh (api|repo)' TIP -- 'project-guide/handoff/*.md' ORCHESTRATOR.md CONTRIBUTING.md AGENTS.md .agents/skills docs -> only STRUCTURE-SWEEP.md:98 and :274, plus docs.md:278 (frozen). No procedure tells the Gate or Andrew to use them.
- git show TIP:.agents/hooks/safety-gate.mjs | grep -n -P 'GH_REPO|NPM_PUBLISH\.test' -> 22 GH_REPO_DELETE const, 24 GH_REPO_OR_API const, 376 npm publish deny, 379 gh repo delete deny, 476 gh repo/api ask
- git show TIP:.claude/settings.json | grep -n -P 'gh (api|repo)' -> 70 deny 'Bash(gh repo delete*)', 77 ask 'Bash(gh repo *)', 78 ask 'Bash(gh api *)'
- git grep -n -P 'gh (api|repo)|permissions|"ask"|deny' TIP -- tests/check-agents.test.js -> 0 hits; scripts/check-agents.mjs checkClaudeSettings (line 555) checks only the pstack plugin and marketplace, nothing in permissions
- Claude Code 2.1.333 binary (strings): J5e() sets CLAUDE_CODE_SESSION_ATTENDED = fx()?'1':'0'; fx() = interactive, or not a child session with an entry point in {claude-vscode, claude-desktop, ..., remote_*}. This session's own env shows CLAUDE_CODE_ENTRYPOINT=t3-code and ATTENDED=0. denyInsteadOfPrompting: 'Read from user settings, --settings and managed settings; project and local settings are ignored'. Hook input schema: agent_id 'Present only when the hook fires from within a subagent'.
- T3 delegate_task schema: runtimeMode 'Omit unless the user asks for a supervised child' with values inherit/approval-required/auto-accept-edits/auto/full-access, so writers inherit the Gate's mode

**Parts.**
- **Claude Code rule (.claude/settings.json).** Move `"Bash(gh repo *)"` and `"Bash(gh api *)"` from `permissions.ask` (lines 77-78) to `permissions.deny`. Delete `"Bash(gh repo delete*)"` (line 70), since `Bash(gh repo *)` now covers it (delete what the change replaces). Nothing else changes. This is the fix for T25's case: a deny fires even in a writer's inherited mode and never prompts. The model gets Claude Code's standard refusal text, and the writer rules already tell it to reshape and go on.
- **Antigravity hook (.agents/hooks/safety-gate.mjs).** In evaluateHook's `run_command` branch, replace the `GH_REPO_DELETE` check at line 379 with `if (GH_REPO_OR_API.test(cmd)) return deny("Blocked by Scrapkeep safety policy: gh api and gh repo are refused in every session, since nobody may be there to confirm. Read CI with gh pr checks <number> or gh run view <run> --log-failed.");`. It sits next to the npm publish deny, before the segment loop, so a chained command that also asks still gets the deny. Delete the `GH_REPO_DELETE` const (line 22) and the trailing ask block (lines 476-478). Net: about 4 lines fewer, and no new helper.
- **Hook tests (tests/antigravity-hooks.test.js).** 1. In the deny test (line 41), add `gh api --version` (T25's exact command), `gh api repos/owner/repo`, `gh repo view owner/repo` and `git push origin main && gh api repos/owner/repo` (the deny wins over an ask) to its command list, and put `gh repo/api` in its title in place of `gh repo delete`.
2. In the ask test (line 166), remove those two commands from the list (lines 175-176) and drop `gh repo/api` from its title. This tightens the test; nothing is loosened.
3. Pin first: run the file on the unchanged hook to see the new deny cases fail, then make the change.
- **Writer rules sentence (project-guide/handoff/STRUCTURE-SWEEP.md line 98).** Change one clause: "Never run `gh api` or `gh repo`: the project's safety hook asks for confirmation on every one;" becomes roughly "Never run `gh api` or `gh repo`: every session refuses them;". The rest of the sentence is kept. The page is not listed in scripts/ci/dated-records.json. The Gate may prefer to make this edit itself while stacking, since it writes the page's records.
- **Guard in check-agents (scripts/check-agents.mjs checkClaudeSettings).** Leave it. A test that permissions.deny holds both rules would add code to pin a two-line config, and a regression there would only bring back an ask, not open a hole. The hook side is pinned by the moved test cases.

**Left, with reasons.**
- A new Claude Code PreToolUse hook that reuses safety-gate.mjs or reads CLAUDE_CODE_SESSION_ATTENDED. It adds a layer and relies on an undocumented variable, and the variable reads 0 in Andrew's T3 Gate chat too, so it cannot keep his ask there.
- permissions.denyInsteadOfPrompting. Project settings ignore it; it needs user settings or --settings, which is outside the repo (Andrew's go-ahead) and also affects his own sessions.
- Telling sessions apart by cwd (main checkout versus worktree). The Gate also stacks in separate checkouts, so it is fragile.
- project-guide/handoff/shared/structure-sweep/docs.md DOC-14 (frozen in dated-records.json) and the R2 row at STRUCTURE-SWEEP.md:274 (a landed record).
- The Gate's private memory note delegated-writer-permission-stalls.md says the stall comes from the safety hook. That is the Gate's own file to correct (the ask came from .claude/settings.json), not the writer's.
- docs/project/AI-WORKFLOW.md:28 and GEMINI.md:22 stay accurate.

**Done looks like.** 1. `gh api ...` and `gh repo ...` (reads included, `gh api --version` included) are refused, never asked, in both hosts:
   - Claude Code: through the `.claude/settings.json` deny list.
   - Antigravity: through `safety-gate.mjs` deny with a reason naming `gh pr checks` and `gh run view --log-failed`.
2. `gh repo delete` is still refused. Every other ask and allow the hook makes is unchanged.
3. tests/antigravity-hooks.test.js has the new deny cases, including a chained command where the deny beats an ask. It passes, and the new cases failed before the change.
4. The one STRUCTURE-SWEEP.md sentence no longer says the hook asks.
5. The PR text:
   - says no reliable sign of a delegated session exists, with the evidence above, and why a refusal everywhere was chosen over a session-kind check;
   - records the assumption Andrew can overturn: he loses the in-chat confirm for gh api/repo and can still run them in his own terminal.

**Focused tests.**
- node --test tests/antigravity-hooks.test.js
- node --test scripts/ci/affected.test.mjs (unchanged, but its case lists both changed config files)
- npm run check:agents (parses .claude/settings.json)
- npm run lint:js and node scripts/ci/format-changed.mjs --base origin/entropy/gate (changed .mjs/.js/.json)
- npm run check:docs and npm run check:project (STRUCTURE-SWEEP.md edit)
- npm test
- one plain npm run sketch:fast -- --base origin/entropy/gate (rule 4)

**Risks.**
- Andrew and the Gate can no longer approve `gh api`/`gh repo` from a Claude chat in this repo, because a project deny beats any local allow. Mitigation: no documented procedure uses them, and he can run them in a terminal. Record it as an overturnable assumption.
- Not verified in a live session: whether `Bash(gh repo *)` matches a bare `gh repo` with no argument. Harmless either way: bare `gh repo` only prints help, and `gh repo delete` is still covered as an argument.
- The deny reason Claude Code shows for a settings rule is generic, not the hook's custom text. The writer rules already say to reshape a refused command and go on.
- Moving the hook check above the segment loop changes which reason a mixed command gets: deny now wins over an ask. That is intended and is pinned by the new chained case.

**Not settled.**
- Whether Antigravity's hook payload carries any field that tells a delegated session apart. The repo shows only toolCall and cwd, and no Antigravity documentation is in the tree. The plan does not depend on it.
- Whether Andrew wants the in-chat ask kept for himself. No signal in reach keeps it only for him, since his Gate chat in T3 looks like a writer. If he does, the fallback is a user-settings or launch-flag change outside the repo, which needs his go-ahead.
- Who edits STRUCTURE-SWEEP.md line 98: the writer or the Gate while stacking. Either works; the sentence is one clause.
- Overlap:
- No file overlap with G52 (scripts/ci/affected.mjs and sketch-fast), T34 (tree_bot_test, timings), G54 (lint fixture) or D15 (ROSTER-LOOK). G52 might touch scripts/ci/affected.test.mjs; G53 only reads that file.
- No overlap with in-flight T31, T32, C25, C26 or C27. T32's DEVICES.md sentence and C27's CONTRACTS.md sentence are different files.
- The only shared file is STRUCTURE-SWEEP.md, which every landing's records also edit, but on different lines.
- No ordering constraint; G53 can land any time. Land it early, since every writer brief issued meanwhile still needs the prose rule.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- `.github/workflows/ci.yml:71` runs `gh api "repos/.../pulls/${PR_NUMBER}/files"` in the CI "Classify diff" step. The scout's searches skipped `*.yml`. The change does not affect it, because neither `.claude/settings.json` nor `.agents/hooks.json` runs in GitHub Actions. The PR text still must not say that nothing in the repo uses `gh api`.
- The Antigravity hook matches `\bgh\s+(?:repo|api)\b` against the whole command line, quoted text included. Today these commands are asked; once the check runs first, they are refused: `git commit -m "... gh api ..."`, `gh pr create --body "... gh repo ..."`, `git grep -n 'gh api'`, `echo 'gh repo'`. G53's writer is likely Gemini 4 Neon under rule 11, so its own commit message and PR body would be refused if they contain those words. So would a reviewer's `git grep 'gh api'`. No test pins this behaviour (I checked the allow test at lines 210-275: it has no `gh` command), so nothing breaks. It is a change in behaviour that the brief has to cover.

**Claims in the scope that are wrong.**
- The scout says no repo procedure uses `gh api` or `gh repo`. That holds only for agent sessions and docs: `.github/workflows/ci.yml:71` uses `gh api` in CI. This is harmless, but the PR text should be exact.
- The scout gives the plan's cost as Andrew losing only the in-chat confirm. In Antigravity sessions he also gets a refusal, not an ask, for any command line that only mentions `gh api` or `gh repo` in quoted text, such as a commit message or a grep pattern. This happens because the regex runs on the whole line, not on the command's words.

**Overlap with the unit in flight.**
- No file-level overlap with T31, T32, C25, C26 or C27. I checked: none of them names `.claude/settings.json`, `.agents/hooks/safety-gate.mjs`, `tests/antigravity-hooks.test.js` or `STRUCTURE-SWEEP.md` line 98.
- G52 may touch `scripts/ci/affected.mjs`, `scripts/ci/affected.test.mjs` and possibly `.github/workflows/ci.yml` (its "Classify diff" step). G53 only reads `affected.test.mjs` (lines 84-99 list `safety-gate.mjs` and `.claude/settings.json` as docs+lint surfaces, and that stays true) and does not touch `ci.yml`. No conflict.
- `STRUCTURE-SWEEP.md` is shared with every landing's record rows, but on different lines. No ordering constraint. Land G53 early, since every brief sent before it lands still depends on the prose rule.

**The plan the check recommends.** The scout's plan stands; I found no plan with less code. Two alternatives fail:
- Only changing the trailing `return ask(...)` at `safety-gate.mjs:476-478` to `deny` is smaller, but it fails the chained case. A command like `git push origin main && gh api ...` returns the earlier `askReason` at line 470 first and still stalls. The check has to move above the segment loop, as the scout plans: put it in place of the `GH_REPO_DELETE` check at line 379, delete `const GH_REPO_DELETE` (line 22) and delete lines 476-478.
- A per-segment check on the command's words (with `tokenize(seg)`: first word `gh`, second word `api` or `repo`) would stop refusing quoted mentions. But it adds code, and an `env`, `xargs` or `command` prefix would get past it, which matters for `gh repo delete`. Keep the regex, and record the effect on quoted mentions as an accepted cost.

Everything else as scoped:
- `.claude/settings.json`: move `Bash(gh repo *)` and `Bash(gh api *)` from `ask` (lines 77-78) to `deny`, and delete `Bash(gh repo delete*)` (line 70), which the new deny covers.
- `tests/antigravity-hooks.test.js`: move the cases at lines 175-176 into the deny test at line 41, add `gh api --version` and a chained command where the refusal beats an ask, and update both test titles.
- `STRUCTURE-SWEEP.md` line 98: change the one clause.
- Leave `check-agents.mjs` alone.

I confirmed these facts:
- T25's writer was Claude Opus 5.5 at high (`units.tsv` line 205).
- `.agents/hooks.json` wires the hook only for Antigravity tool names.
- `.claude/settings.json` lines 70, 77 and 78 are as the scout describes.
- `STRUCTURE-SWEEP.md` is not listed in `dated-records.json`.
- No test or script pins the ask reason text "repo/API" or the shape of the `permissions` lists. `git grep -P 'repo/API|GH_REPO|permissions|\"deny\"'` over `scripts`, `tests`, `.claude` and `.agents` hits only the hook, the settings file and the hook test's deny asserts.

**What the brief must carry.**
- Keep the literal words `gh api` and `gh repo` (gh, whitespace, then api or repo) out of every command line you run:
- Write the commit message with `git commit -F artifacts/local/<name>.txt` and the PR body with `--body-file`, not `-m` or `--body`, because both texts name these commands.
- Search with patterns such as `git grep -n -P 'gh (api|repo)'` or `'gh\s+api'`, which the hook's regex does not match.
- After the change, the Antigravity hook refuses any command line that contains those words, quoted text included. Before it, the hook asks, which stalls a writer with nobody to answer.
- Say in the PR text that the Antigravity refusal also fires on quoted mentions (commit messages, grep patterns, echo) because the regex reads the whole command line, and that this is an accepted cost. Today those same mentions already get an ask.
- Do not say that nothing in the repo uses `gh api`. `.github/workflows/ci.yml:71` uses it in CI, which neither the settings nor the hook governs. Leave `ci.yml` untouched.
- The early refusal must stay in `evaluateHook`'s `run_command` branch, before `splitShellSegments` and the segment loop, so that a chained command with an earlier ask (for example `git push origin main && gh api repos/o/r`) is refused, not asked. Pin it with that exact chained case.
- Keep `gh repo delete owner/repo` in the deny list of the test at line 41, so the repo-delete refusal stays pinned after `GH_REPO_DELETE` is deleted.
- Pin first: add the new deny cases, run `node --test tests/antigravity-hooks.test.js` on the unchanged hook and record that they fail, then change the hook.
- Leave alone:
- the R2 row at `STRUCTURE-SWEEP.md:274` (a landed record);
- `docs.md:278` (frozen in `scripts/ci/dated-records.json`);
- the audit pages in `artifacts/ai-first-audit-2026-11-25` (`decisions.tsv` is a dated log there);
- `docs/project/AI-WORKFLOW.md:28`, which stays true.
- Record in the PR, as a one-line assumption Andrew can overturn: a project deny beats any local or user allow, so neither he nor the Gate can approve `gh api` or `gh repo` from a Claude or Antigravity chat in this repo. He can still run them in his own terminal.
- Not settled, and no part of the plan depends on it: whether T3's Antigravity provider runs `.agents/hooks.json` at all. The repo shows only the `toolCall` and `cwd` fields in the hook's input.
