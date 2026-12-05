export const meta = {
  name: 'draft-units',
  description: 'Draft the brief prose of each structure-sweep unit from its scope page and the check of it',
  whenToUse: 'After scope-to-md.py writes scope-rN-<unit>.md pages and before units-rN.py is assembled. Args: {round, scopesSha, units: [{id, leads, branch, note?}]}.',
  phases: [{ title: 'Draft', detail: 'one drafter per unit, read-only' }],
}

const REPO = '/Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/probe'
const SHAPE = {
  type: 'object',
  properties: {
    unit: { type: 'string' },
    go: { type: 'boolean' },
    go_why: { type: 'string' },
    title: { type: 'string' },
    why: { type: 'string' },
    parts: { type: 'string' },
    done: { type: 'string' },
    kind: { type: 'string', enum: ['node', 'godot'] },
    extra_checks: { type: 'string' },
    owns: { type: 'string' },
    gate_notes: { type: 'string' },
  },
  required: ['unit', 'go', 'go_why', 'title', 'why', 'parts', 'done', 'kind', 'extra_checks', 'owns', 'gate_notes'],
}

const EXAMPLE = `**Why.** A comment strip makes CI and \`npm run sketch:fast\` run every changed test, although a test whose code tokens and runner reads are unchanged cannot run differently. T29's 129 changed tests ran one CI job past the 900 s affected-test budget, and every later comment slice will do the same (LEAD-368).

**The parts, as the check settles them.** One commit: in \`scripts/sketch-fast.mjs\`, import \`diffTokenStreams\` and \`lexGd\` from \`./token-diff.mjs\`, add one private helper beside \`calledNames\` that ... Pin first: the new cases beside the existing selection proofs (...) fail on the base, then pass. Dry-run proof: ... One clause of \`CONTRIBUTING.md\`'s \`sketch:fast\` row says it; leave \`STRUCTURE-SWEEP.md\` to the Gate.`

const prompt = (u) => `You draft the brief of one unit, ${u.id}, for round ${args.round} of the Scrapkeep structure sweep. You write nothing to disk and change no repository: read-only git only, in ${REPO} (run every git command with -C that path after \`git -C ${REPO} fetch -q origin\`).

Read in full: \`git show ${args.scopesSha}:project-guide/handoff/shared/structure-sweep/briefs/scope-r${args.round}-${u.id.toLowerCase()}.md\`. It has the scout's scope and a second agent's check of it. Where the check corrects the scope, the check wins.${u.note ? ` The Gate has settled these choices, and they win over the scope and the check: ${u.note}` : ""} Also read the pool rows ${u.leads} in \`git show origin/entropy/gate:project-guide/handoff/shared/structure-sweep/pool.tsv\`, and the section "Rules for every writer" of \`git show origin/entropy/gate:project-guide/handoff/STRUCTURE-SWEEP.md\`, which every brief already carries, so do not repeat it.

Return the brief's unit-specific prose. The writer is a strong engineer with no context: every sentence must be concrete (files, functions, exact git grep patterns, counts), in plain words, with no term made up during the work. Settle every choice the check left open: pick one plan and say it; never write "either" or "consider". If the check found a wrong claim or a missed caller, the prose must carry the fix. Include: what to pin first and show failing on the base (a pin that fails on the base never gets a commit of its own: it goes in the same commit as the change that makes it pass, and the writer shows it red by running it against the base code before committing) (for a behaviour-preserving unit: a guard or case that would catch the regression), what to delete, the searches that prove the old form is gone, and what to leave with the reason. When a part replaces a check, name the property the old check proved and one planted fault (a code change in a scratch copy) that turns the old check red, and require the writer to show the new check red on that same fault; a replacement that only checks direction (a value dropped, a count moved) is weaker than one that checks size or count, so say which the old one did. Keep each field tight; the parts field may run to 350 words.

Fields:
- go: false only if the scope or check shows the unit is not worth doing or cannot be done safely by one writer in one session; say why in go_why.
- title: one sentence saying what is true after the unit lands, for the records table.
- why: one paragraph starting with "**Why.**", the problem and the lead id.
- parts: one paragraph starting with "**The parts, as the check settles them.**". Use the house style of this example (shortened): ${EXAMPLE}
- done: one sentence listing what is true when the unit is done, ending "no comment added; every check passes."
- kind: "node" if the unit changes no file under sketches/core-loop, else "godot". sketch:fast gives every change under sketches/core-loop a Godot stage, Markdown included.
- extra_checks: one or two sentences naming the focused test commands beyond the standard ones (for godot units: the extra \`npm run sketch:fast -- --base origin/entropy/gate --base-check --test <name> ...\` call for focused tests the plain call may not pick; for node units: the \`node --test <files>\` to run). If a file a formal model covers changes (\`.agents/skills/scrapkeep-verify-formal/SKILL.md\` lists them), name the model run here.
- owns: one clause listing the files this unit owns, for the in-flight paragraph other briefs carry, in the form "T35 (\`...\`, \`...\`)".
- gate_notes: anything the Gate must know that does not belong in the brief (order against other units, a delete candidate, a question only Andrew can answer). Empty string if none.`

if (!/^[0-9a-f]{40}$/.test(String(args.scopesSha))) throw new Error(`draft-units: scopesSha must be the full SHA of the pushed commit holding the scope pages, got ${args.scopesSha}`)
phase('Draft')
const out = await parallel(args.units.map((u) => () => agent(prompt(u), { label: `draft:${u.id}`, phase: 'Draft', schema: SHAPE })))
return out
