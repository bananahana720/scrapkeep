# Scope of unit G58, round 62

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G58: check-agents pins every deny rule in .claude/settings.json, and the gh refusals cover every gh path (LEAD-383)

**Why.** At 959251c55, REQUIRED_CLAUDE_DENY in scripts/check-agents.mjs (lines 43-48) pins only 4 of the 10 entries in .claude/settings.json permissions.deny. Someone could delete any of the five forced `git push` rules or `Bash(npm publish*)` and `npm run check:agents` would still pass. The gh rules only refuse bare `gh` and `/opt/homebrew/bin/gh`, so `/usr/local/bin/gh api ...` (an Intel Mac) and `/usr/bin/gh api ...` (the Linux PC) get through Claude Code's deny list. The Antigravity hook already refuses every path. Its regex is GH_REPO_OR_API = /\bgh\s+(?:repo|api)\b/ in .agents/hooks/safety-gate.mjs line 23, and I checked it in a scratch copy: evaluateHook returns "deny" for /usr/local/bin/gh api, /usr/bin/gh repo, /opt/homebrew/bin/gh api and ~/.local/bin/gh repo. The fix is about 4 changed lines of config and code, a test update and one line in CONTRIBUTING.md. It closes a real gap in the safety list.

**Files it would change.**
- .claude/settings.json
- scripts/check-agents.mjs
- tests/check-agents.test.js
- tests/antigravity-hooks.test.js
- CONTRIBUTING.md

**Searches it ran.**
- git grep -n -P 'LEAD-383|G58' 959251c55 -- project-guide/handoff/shared/structure-sweep/pool.tsv -> 1 row (line 602). The full lead also asks that the check:agents line of CONTRIBUTING.md say it checks .claude/settings.json.
- git grep -n -P 'REQUIRED_CLAUDE_DENY|deny' 959251c55 -- scripts/check-agents.mjs -> 4 hits: the constant at line 43 and its use in checkClaudeSettings at lines 588-590 (a set-membership loop that reports 'permissions.deny lacks <rule>').
- git grep -c -P 'REQUIRED_CLAUDE_DENY' 959251c55 -> scripts/check-agents.mjs:2 and pool.tsv:2. Nothing else uses it, and it is not exported (git grep -n -P '^export ' on check-agents.mjs -> 0).
- git grep -n -P 'opt/homebrew/bin/gh' 959251c55 -> 3 live files: .claude/settings.json lines 72-73, scripts/check-agents.mjs lines 46-47, tests/check-agents.test.js lines 252-253. The other 2 hits are pool.tsv history.
- git grep -n -P '\bgh\b' 959251c55 -- .agents/hooks .codex .claude/hooks .gemini scripts/check-agents.mjs tests/check-agents.test.js -> the hook has 1 hit (a deny message at line 380). There are 0 hits in .codex/ (7 agent .toml files plus environments/environment.toml) and 0 in .claude/hooks, and .gemini does not exist. So there is no third copy.
- git grep -n -P 'GH_REPO_OR_API|NPM_PUBLISH|force' 959251c55 -- .agents/hooks/safety-gate.mjs -> the hook uses regexes and argument parsing (lines 21, 23, 186-213, 375-405), not a copy of the rule strings. It shares no list with settings.json, so there is no list to give one owner.
- git grep -n -P 'gh (api|repo)' 959251c55 -- tests/antigravity-hooks.test.js -> 5 cases (lines 49-53), all with bare `gh` and none with an absolute path.
- git grep -n -P 'permissions\.deny|deny (list|rules?)\b|four gh|gh deny' 959251c55 (excluding pool.tsv) -> no other doc lists the rules. docs/project/AI-WORKFLOW.md line 28 refers to permissions.deny in general terms and can stay. STRUCTURE-SWEEP.md line 434 and units.tsv line 238 are G55 records and belong to the coordinator.
- git show 959251c55:scripts/ci/dated-records.json -> CONTRIBUTING.md is not frozen or a log, so it may be edited.
- Context7 /websites/code_claude (permissions page): a `*` can go anywhere in a Bash rule, at the start, in the middle or at the end (for example Bash(* --version)). Bash(curl *) does not match /usr/bin/curl. The local Claude Code is 2.1.333.
- Scratch run of the test file (scripts, tests/check-agents.test.js, .claude, .agents, .codex and package.json from git archive 959251c55): node --test tests/check-agents.test.js -> 10 pass, 0 fail on base. node scripts/check-agents.mjs --root . -> 0 findings.
- Scratch simulation of the new test against the base check: 9 pass, 1 fail. The failing test is 'enforces pstack@cursor-plugins registration and the four gh deny rules...' with AssertionError Bash(git push --force*).
- Scratch simulation of the full change (new constant, the 2 settings rules replaced, new test): 10 pass, 0 fail. check:agents on the edited settings.json -> 0 findings.

**Parts.**
- **1. Cover every gh install path in .claude/settings.json.** In permissions.deny, replace "Bash(/opt/homebrew/bin/gh repo *)" with "Bash(*/gh repo *)" and "Bash(/opt/homebrew/bin/gh api *)" with "Bash(*/gh api *)". Keep "Bash(gh repo *)" and "Bash(gh api *)" as they are, because the `*/` forms need a slash before gh. The pair of wildcard rules covers /opt/homebrew/bin, /usr/local/bin, /usr/bin, ~/.local/bin and any other absolute path, and the list stays at 10 entries. It can also match an odd command whose text contains '/gh api ', which is harmless for a deny rule. Fallback, only if the writer finds that a leading `*` is not honoured: list the paths instead (/opt/homebrew/bin, /usr/local/bin and /usr/bin, each with a repo rule and an api rule, 14 entries in all).
- **2. Pin the whole deny list in scripts/check-agents.mjs.** Set REQUIRED_CLAUDE_DENY (lines 43-48) to all 10 entries of the new settings.json deny list, in the same order: the five `git push` force forms, Bash(npm publish*), Bash(gh repo *), Bash(gh api *), Bash(*/gh repo *) and Bash(*/gh api *). checkClaudeSettings does not change: its membership loop at lines 588-590 already reports each missing rule. The pin is meant to be a second copy, because it detects a deleted rule, so this is not a duplicate home. Leave out an exact-equality check that would also fail on a new rule nobody pinned: it adds code, and the lead only asks that deletion fail.
- **3. tests/check-agents.test.js: the test that must fail on the base.** In the test at line 248, rename it from 'enforces pstack@cursor-plugins registration and the four gh deny rules when .claude/settings.json exists' to '... and every deny rule ...'. Rename GH_DENY to DENY and make it the same 10-entry literal (lines 249-254). Keep it a literal rather than importing the constant, so the test stays an independent check that also catches a rule dropped from the pin. The rest of the test stays as it is: the fail half expects 'permissions.deny lacks <rule>' for each rule, and the pass half writes permissions.deny: DENY and expects exit 0. I confirmed that this test fails on the base check (first missing finding: Bash(git push --force*)) and passes with part 2.
- **4. tests/antigravity-hooks.test.js: pin that the hook refuses absolute paths.** Add one command, "/usr/local/bin/gh api repos/owner/repo", to the deny list of the test at line 41, after line 53. This adds a check without weakening any. It passes on the base, because the hook's regex already handles it, and it fixes in place the fact the lead relies on ('the Antigravity hook refuses every path'). The hook itself (.agents/hooks/safety-gate.mjs) needs no change.
- **5. CONTRIBUTING.md line 38 (the check:agents row).** Add `.claude/settings.json` to the list in parentheses, for example '..., Python workflow AST syntax + undefined `call_tool()` ban, `.claude/settings.json` pstack registration and every `permissions.deny` rule, and dead `astack` references'. That is one row, with no new line added.

**Left, with reasons.**
- .agents/hooks/safety-gate.mjs: it already refuses gh repo and gh api from every path (verified with evaluateHook on 4 paths) and shares no list with settings.json, so there is nothing to merge into one owner.
- .codex/: there is no third copy. The agents' .toml files and environments/environment.toml have no gh, push or publish rules, and environment.toml is autogenerated.
- docs/project/AI-WORKFLOW.md line 28: it describes permissions.deny in general terms and names no rule.
- An exact-equality check (failing when settings.json has a rule nobody pinned): extra code for a case the lead does not ask about.
- The pool, units and STRUCTURE-SWEEP records: the coordinator writes those.

**Done looks like.** The 10-entry deny list in .claude/settings.json covers gh repo and gh api by bare name and from any absolute path. REQUIRED_CLAUDE_DENY holds exactly those 10 entries, so deleting any one of them makes `npm run check:agents` exit 1 with 'permissions.deny lacks <rule>'. The renamed check-agents test uses the same 10 entries, fails on the base and passes on the branch. The hook test has an absolute-path gh case. CONTRIBUTING.md's check:agents row names .claude/settings.json. `npm run check:agents` and `npm run check:docs` are clean on the branch.

**Focused tests.**
- node --test tests/check-agents.test.js (10 tests; the renamed deny test must fail on 959251c55's scripts/check-agents.mjs and pass after part 2)
- node --test tests/antigravity-hooks.test.js
- npm run check:agents
- npm run check:docs
- node scripts/ci/node-tests.mjs --shuffle (Node tests clean up their temp dirs; both touched test files already use mkdtemp with rm in finally)
- npm run sketch:fast -- --base entropy/gate (AGENTS.md rule 4; expected to pick no Godot tests for this config-only diff)

**Risks.**
- Leading `*` in Bash rules: the current Claude Code docs, which match local version 2.1.333, say a `*` may go anywhere, and the file already uses a `*` in the middle (Bash(git push * --force*)). I could not confirm the Claude Code version on the Linux PC. If an older version there ignores a leading `*`, use the fallback of listing the paths (part 1).
- A writer editing .claude/settings.json may get a Claude Code permission prompt for the protected settings file and stall without saying so (memory note on delegated writer stalls). Rule 11 puts this config, test and code unit with Gemini 4 Neon. If a Claude worker runs it instead, watch for that prompt.
- `*/gh api *` also denies an unrelated command whose text contains '/gh api '. That fails safe and has not come up so far.

**Not settled.**
- Whether Claude Code on the Linux PC honours a leading `*` in a deny rule. I could not settle this by reading, and testing it would need a live Claude session on the PC. Overlap: no other round-62 candidate or in-flight unit touches any of the 5 files. D17 changes design pages, G57 scripts/sketch-lint.mjs (plus its test), T36 presentation_random_guard_test, and B14 combat and build GDScript. C28, C29 and T35 own GDScript, test, tool and park files only. If G57 also edits CONTRIBUTING.md, its row is the sketch:lint one (around line 45), not line 38, so a merge should go through cleanly. G58 can land in any order.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor, about the risk only: `Bash(*/gh api *)` does not match a bare `/usr/bin/gh api` or `/usr/bin/gh repo` typed with nothing after it. The Claude Code permissions docs (Context7 /websites/code_claude) say a trailing ` *` matches the bare command only when it is the rule's only wildcard, and these rules also start with a `*`. This is harmless, because `gh api` with no arguments does nothing. It does mean the claim that the pair 'covers any other absolute path' holds only when arguments follow. The scope's other claims are correct, and I re-checked them below.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Keep the scout's plan. I rejected one smaller version: replacing all four gh rules with `Bash(*gh repo *)` and `Bash(*gh api *)` would only work if a leading `*` matches empty text, and the docs do not say that (their `Bash(* --version)` example only shows it standing for a program name). The four-rule form (bare gh plus `*/gh`) is the safe minimum. I also checked these.

Re-run searches at 959251c55:
- `git grep -n -P 'settings\.json'` over *.mjs, *.js, *.sh, *.py, *.toml and *.json: the only code that reads the file's content is scripts/check-agents.mjs:562. scripts/ci/affected.test.mjs:88 only lists the path to classify it, so it is not affected.
- `git grep -n -P 'permissions\.deny|\.deny\b|"deny"'` over scripts and tests: only check-agents.mjs:588-590 and the check-agents test:275. The hook tests' 'deny' hits are about decision values, not this list.
- `git grep -n -P '(usr/local/bin|usr/bin|homebrew/bin)/gh\b'`: 3 live files (settings.json:72-73, check-agents.mjs:46-47, check-agents.test.js:252-253), plus pool.tsv history.
- `git grep -c -P '\bgh\s+(api|repo)\b'`: 11 files. The extra live ones are .github/workflows/ci.yml:71 (a CI runner, not a Claude session, so the change does not affect it), STRUCTURE-SWEEP.md:98 (a coordinator page; its line 'the project's settings and safety hook refuse every one' becomes fully true after G58, so no edit), and structure-sweep/docs.md:278 (frozen in dated-records.json, and already stale; leave it).
- The test name text 'four gh deny rules' appears only at check-agents.test.js:248, so the rename breaks no reference.
- `git ls-tree` finds .claude/settings.json as the only Claude settings file, and buildCleanRepo writes none, so no fixture holds a copy.
- `git grep -n -P '\.claude|settings'` over .agents/hooks, .claude/hooks and scripts/hooks: 0 hits. No hook guards edits to .claude/settings.json.

Scratch reproduction (git archive 959251c55 into the scratchpad g58-check folder):
- The new 10-entry test against the base check: 9 pass, 1 fail, AssertionError Bash(git push --force*).
- With the new REQUIRED_CLAUDE_DENY and the new settings deny list: 10 pass, and check-agents reports 0 findings.
- evaluateHook returns deny for /usr/local/bin/gh api and /usr/bin/gh repo view.

Overlap: none. G57's LEAD-384 is about the sketch-lint L3 scan; if it touches CONTRIBUTING.md at all, that is the sketch:fast/lint area around line 45, not line 38. T36's LEAD-381 and 382 are a test timeout plus quirk or recipe text. D17's LEAD-380 and 385 are design pages. C28, C29 and T35 own only GDScript, tools and park files. G58 can land in any order.

**What the brief must carry.**
- Base 959251c55; files the writer may change: .claude/settings.json, scripts/check-agents.mjs, tests/check-agents.test.js, tests/antigravity-hooks.test.js, CONTRIBUTING.md (line 38 only). Nothing in .agents/hooks, .codex or the sweep records.
- The final deny list, in this order: Bash(git push --force*), Bash(git push -f*), Bash(git push * --force*), Bash(git push * -f*), Bash(git push * +*), Bash(npm publish*), Bash(gh repo *), Bash(gh api *), Bash(*/gh repo *), Bash(*/gh api *). REQUIRED_CLAUDE_DENY and the test's DENY literal must be these same 10 strings, and checkClaudeSettings stays as it is (the set-membership loop at 588-590).
- The test at check-agents.test.js:248 must fail on 959251c55's scripts/check-agents.mjs, with first missing rule Bash(git push --force*) (reproduced: 9 pass, 1 fail), and pass after the change (10 pass). Keep the test's literal; do not import the constant.
- Claude Code docs say a leading `*` is valid in a Bash rule. Auto mode drops wildcard-leading allow rules only, not deny rules. `*/gh api *` does not match a bare `/usr/bin/gh api` with no arguments; this is accepted. Use the 14-entry path list (as the fallback) only if a live check shows a leading `*` is ignored.
- The added hook test case (`/usr/local/bin/gh api repos/owner/repo`) passes on base on purpose: it pins an existing behaviour and is not the test that must fail on base.
- Do not edit STRUCTURE-SWEEP.md:98 or structure-sweep/docs.md:278. docs.md is frozen in scripts/ci/dated-records.json, and the sweep page is the coordinator's.
- Checks: node --test tests/check-agents.test.js tests/antigravity-hooks.test.js; npm run check:agents; npm run check:docs; node scripts/ci/node-tests.mjs --shuffle; npm run sketch:fast -- --base entropy/gate (expected to pick no Godot tests). Run every command in the foreground to completion.
- Worker under rule 11: Gemini 4 Neon at high. If a Claude worker runs it, warn about a silent permission prompt when it edits .claude/settings.json.
