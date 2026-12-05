export const meta = {
  name: 'scope-round',
  description: 'Scope the candidate structure-sweep units of one round read-only at the gate tip, then a critic tries to break each scope',
  whenToUse: 'Before writing tools/units-rN.py for a new round. Args: {tip, round, inflight, units: [{id, title, prompt}]}.',
  phases: [{ title: 'Scope', detail: 'one read-only scout per candidate unit' }, { title: 'Critique', detail: 'one skeptic per scope: missed callers, overlap, risk' }],
}

const TIP = args.tip
if (!/^[0-9a-f]{40}$/.test(String(TIP))) throw new Error(`scope-round: tip must be the full SHA of the gate tip, got ${TIP}`)
if (!Array.isArray(args.units) || args.units.length === 0 || args.units.some((u) => !u.id || !u.title || !u.prompt)) throw new Error('scope-round: units must be a non-empty list of {id, title, prompt}')
if (String(args.inflight ?? '').length < 40) throw new Error('scope-round: inflight must say in full which units are in flight and the files each owns')
const UNITS = args.units
const REPO = '/Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/probe'
const SCRATCH = '/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/'
const LIST = UNITS.map((u) => `${u.id} (${u.title})`).join(', ')
const COMMON = `You are scoping one unit of work for round ${args.round} of the Scrapkeep structure sweep (a Godot 4.7.2 GDScript roguelite at sketches/core-loop, with a Node toolchain in scripts/). You write nothing: use read-only git only, from the repository at ${REPO} (run every git command with -C that path). Read files with \`git show ${TIP}:<path>\` and search with \`git grep -n -P '<pattern>' ${TIP} -- <paths>\` (use -P or -w, never -E with \\b, which matches nothing on this Mac; in zsh write \${TIP} with braces before a colon). ${TIP} is the integration tip with every finished unit merged. ${args.inflight} You may run node on a scratch copy made with \`git -C ${REPO} archive ${TIP} <paths> | tar -x -C <a new folder under ${SCRATCH}>\`, never in the repository; you may run Godot only with HOME set to a scratch folder there and GODOT_BIN=$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot expanded first, and only if a question cannot be settled by reading. The task pool is \`git show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv\` (columns: id, survey, kind, risk, status, unit, finding); read the whole row of each lead your unit names before you plan. The writer rules are in \`git show ${TIP}:project-guide/handoff/STRUCTURE-SWEEP.md\`, section "Rules for every writer"; your plan must obey them (no comments added, delete what a change replaces, move every caller in the same commit, no test weakened, nothing a player sees or hears changes, no package.json edit, no file moved without value, never edit a page listed in scripts/ci/dated-records.json). This round's candidates are ${LIST}; say if your plan overlaps another candidate or an in-flight unit at the file level, and which should land first. Be concrete: name every file and function, give the exact git grep you ran and what it printed (counts, not dumps), and say what you could not settle. Prefer the plan that leaves the least code and adds no layer; where a part is not worth it, say leave it and why. A unit must fit one writer in one session: if the full job is too big, propose the first slice that is whole by itself.`

const SCOPE = {
  type: 'object',
  properties: {
    unit: { type: 'string' },
    worth_doing: { type: 'boolean' },
    why: { type: 'string' },
    files_owned: { type: 'array', items: { type: 'string' } },
    searches: { type: 'array', items: { type: 'string' } },
    parts: { type: 'array', items: { type: 'object', properties: { name: { type: 'string' }, change: { type: 'string' } }, required: ['name', 'change'] } },
    leave: { type: 'array', items: { type: 'string' } },
    done: { type: 'string' },
    focused_tests: { type: 'array', items: { type: 'string' } },
    risks: { type: 'array', items: { type: 'string' } },
    unsettled: { type: 'array', items: { type: 'string' } },
  },
  required: ['unit', 'worth_doing', 'why', 'files_owned', 'searches', 'parts', 'leave', 'done', 'focused_tests', 'risks', 'unsettled'],
}
const CRIT = {
  type: 'object',
  properties: {
    unit: { type: 'string' },
    holds: { type: 'boolean' },
    missed_callers: { type: 'array', items: { type: 'string' } },
    wrong_claims: { type: 'array', items: { type: 'string' } },
    overlap_with_inflight: { type: 'array', items: { type: 'string' } },
    better_plan: { type: 'string' },
    must_add_to_brief: { type: 'array', items: { type: 'string' } },
  },
  required: ['unit', 'holds', 'missed_callers', 'wrong_claims', 'overlap_with_inflight', 'better_plan', 'must_add_to_brief'],
}

const results = await pipeline(
  UNITS,
  (u) => agent(`${COMMON}\n\nUnit ${u.id}: ${u.title}.\n\n${u.prompt}`, { label: `scope:${u.id}`, phase: 'Scope', schema: SCOPE }),
  (scope, u) => scope && agent(`${COMMON}\n\nA scout scoped unit ${u.id} (${u.title}). The candidate was:\n${u.prompt}\n\nIts scope, as JSON:\n${JSON.stringify(scope)}\n\nTry to break this scope. Re-run its searches and wider ones (strings, call(), get(), has_method(), scenes .tscn/.tres, uid:// references, tools/, tests/, scripts/*.mjs, formal pages, live .md pages, scripts/ci/dated-records.json). List callers or pins it missed, claims that are wrong, any file it plans to touch that another candidate or in-flight unit owns, a plan that leaves less code if there is one, and what the brief must add. Default to holds=false if you find a missed caller or pin that would make the plan break a test or behaviour.`, { label: `critic:${u.id}`, phase: 'Critique', schema: CRIT }).then((c) => ({ scope, critique: c })),
)
const done = results.filter(Boolean)
if (done.length < UNITS.length) log(`only ${done.length} of ${UNITS.length} scopes came back`)
return done
