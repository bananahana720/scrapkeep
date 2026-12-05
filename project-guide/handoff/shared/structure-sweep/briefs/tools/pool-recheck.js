export const meta = {
  name: 'sweep-pool-recheck',
  description: 'Check every open structure-sweep pool row against the current integration tip, then propose the next units',
  whenToUse: 'Before writing the next round of structure-sweep work orders. Args: {tip, batches: [[ids]], flight?: text naming the units in flight and their files}',
  phases: [
    { title: 'Check', detail: 'eight readers, each checking about fourteen open rows against the tree' },
    { title: 'Plan', detail: 'one planner groups the confirmed rows into the next units' },
  ],
}

const WORKER = 'Read /Users/hanabanana/.claude/plugins/cache/cursor-plugins/pstack/0.15.48/skills/poteto-mode/worker.md before anything else.'
const OVERRIDE = 'This kickoff overrides worker.md in so many words on one point: you write nothing, open no pull request and post nothing; you read with read-only git and read-only shell commands only.'
const TIP = args.tip
const POOL = `git show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv`
const FLIGHT = args.flight ?? `Units already in flight, whose files a new unit must not take: F3 (src/core/flow.gd and the files that hand things to it; the seven loads from src/core named in LEAD-155), K2 (raw group and layer strings on single lines of about twenty scripts under src/, gravity constants in presentation/prop_kicks.gd and combat/ultimate.gd, basis lines in presentation/juice.gd, presentation/vfx.gd, combat/dispatcher.gd, presentation/craft/enemy_boss_craft.gd), U5 (the loads of src/ui/ui_fonts.gd, icons.gd, screen_regions.gd and ui_tokens.gd from lower layers; boss/mind_dress.gd, world/camp_hub.gd, world/victory_lap.gd), G19 (lint rules L14 and L21 in scripts/sketch-lint.mjs, src/core/model_file.gd reset, tests/unit/model_loads_case.gd, unused reset_for_tests functions under src/), G20 (new scripts/lib/comment-lines.mjs and scripts/strip-comments.mjs; comment lines of .mjs files under scripts/), N4 (comment lines in eight files, src/movement/player_ball.gd shove_planar, tests/hold_play_test.gd). Later and planned: a tree-wide comment removal in slices with the G20 codemod, and a formal-model sync unit run on the Linux PC that collects every "formal-model sync" row.`

const ROW = {
  type: 'object',
  properties: {
    id: { type: 'string' },
    state: { type: 'string', enum: ['true', 'partly true', 'already done', 'wrong', 'cannot tell'] },
    facts: { type: 'string' },
    files: { type: 'array', items: { type: 'string' } },
    size: { type: 'string', enum: ['small', 'medium', 'large'] },
    risk: { type: 'string', enum: ['low', 'medium', 'high'] },
    needs_godot: { type: 'boolean' },
    overlaps: { type: 'string' },
    recommend: { type: 'string', enum: ['unit now', 'later', 'close', 'waits on Andrew', 'fold into planned unit'] },
    reason: { type: 'string' },
  },
  required: ['id', 'state', 'facts', 'files', 'size', 'risk', 'needs_godot', 'overlaps', 'recommend', 'reason'],
}
const BATCH = { type: 'object', properties: { rows: { type: 'array', items: ROW } }, required: ['rows'] }

const checkPrompt = (ids, n) => `${WORKER}

${OVERRIDE}

Goal: the Scrapkeep repository (GitHub bananahana720/scrapkeep, checkout in your working directory) is in a structure sweep that reduces duplicate code, wrong-way dependencies and unowned facts in the Godot game under sketches/core-loop. Its task pool lists findings; many were written days ago and some are now done, wrong in detail, or smaller than they read. You check batch ${n} of the open rows against the integration tip so the next work orders start from facts.

Run \`git fetch origin\`. Read the rows with \`${POOL}\` (tab-separated: id, survey file, kind, risk, status, unit, finding). Your rows: ${ids.join(', ')}. A row whose survey file is not "leads" has more detail in \`git show ${TIP}:project-guide/handoff/shared/structure-sweep/<survey file>\`; search it for the id. Kind letters: A two implementations, B dead code, C reach-in or wrong-way dependency, D shallow module, E a fact with no owner, F state several modules change, G several solutions to one problem or a missing check, H oversized file with a seam, S stale page.

For each row, read the code at \`${TIP}\` with \`git show ${TIP}:<path>\` and \`git grep -P ... ${TIP} -- <paths>\` (never \`git grep -E\` with a word boundary; it matches nothing on this Mac). Confirm or refute every concrete claim: names, counts, callers, files. Say what is true today in \`facts\` with the evidence (a count, a function name, a short quote), and list the files a fix would change in \`files\`.

${FLIGHT}

Set \`overlaps\` to the in-flight unit whose files the row shares, or "none". Recommend "close" only when the row is already done or wrong, with the evidence; "waits on Andrew" only for a product or ruling call no code can settle; "fold into planned unit" for a formal-model sync row or a comment row. Start no sub-agent, run no test, no Godot and no lint. Return one entry per row id, in the order given.`

const checked = await parallel(args.batches.map((ids, i) => () =>
  agent(checkPrompt(ids, i + 1), { label: `check:${i + 1}`, phase: 'Check', schema: BATCH, effort: 'high' })))

const rows = checked.filter(Boolean).flatMap((b) => b.rows)
const asked = args.batches.flat()
const missing = asked.filter((id) => !rows.some((r) => r.id === id))
if (missing.length) log(`rows no reader returned: ${missing.join(', ')}`)

const plan = await agent(`${WORKER}

${OVERRIDE}

Goal: plan the next units of the Scrapkeep structure sweep from rows just checked against the integration tip \`${TIP}\`. Read the sweep's page \`git show ${TIP}:project-guide/handoff/STRUCTURE-SWEEP.md\` and the layer record \`git show ${TIP}:adr/TADR-014-source-layer-order.md\` for the method and the rules (one owner per fact, callers migrated and the old code deleted in the same unit, no file moved where a list merely gets shorter, no dependency hidden from the lint).

${FLIGHT}

The checked rows, as data:
${JSON.stringify(rows, null, 1)}

Rows no reader returned (treat as unchecked): ${missing.length ? missing.join(', ') : 'none'}.

Return a plan in plain words, in this order:
1. Rows to close now, each with the one-line evidence.
2. Rows whose text is wrong, each with the corrected finding in one or two sentences.
3. The next units, best value first, at most eight. For each: a short name, the rows it takes, the files it changes, whether it needs Godot checks or is Node-only, size, risk, the parts in the order a writer should do them, what "done" means in one sentence a reviewer can check, and the in-flight unit it must wait for if any. Group rows that share an owner or files; never put two units on the same files; prefer units that delete code or move callers onto one owner over units that add checks. At most three of the eight may need Godot checks to start at once, since the Mac runs few Godot jobs at a time.
4. Rows left for later, grouped, with the reason.
Do not invent rows; every claim comes from the checked data or from code you read.`, { label: 'plan', phase: 'Plan', effort: 'high' })

return { plan, rows, missing }