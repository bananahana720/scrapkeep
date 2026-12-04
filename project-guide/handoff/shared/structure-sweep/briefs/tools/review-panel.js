export const meta = {
  name: 'sweep-review-panel',
  description: 'Independent review of one structure-sweep pull request: three lens reviewers, three skeptics per blocking claim, one report',
  whenToUse: 'A structure-sweep unit has reported and its review brief is pushed on entropy/briefs',
  phases: [
    { title: 'Review', detail: 'three reviewers read the same brief, each through one lens' },
    { title: 'Verify', detail: 'three skeptics try to refute each blocking claim' },
    { title: 'Report', detail: 'one writer turns the surviving findings into the brief\'s report' },
  ],
}

const WORKER = 'Read /Users/hanabanana/.claude/plugins/cache/cursor-plugins/pstack/0.15.48/skills/poteto-mode/worker.md before anything else.'
const OVERRIDE = 'This kickoff overrides worker.md in so many words on one point: you write nothing, open no pull request and post nothing; you read with read-only git only.'
const STANDIN = 'You are a fresh Claude Opus 5.5 session at high effort. Gemini 4 Neon, whom the project names as reviewer, is out of quota; you stand in under ruling em in `project-guide/handoff/DECISIONS.md`.'

const a = args
for (const key of ['unit', 'pr', 'briefsSha', 'briefFile', 'head', 'base', 'gate']) {
  if (!a || !a[key]) throw new Error(`missing args.${key}`)
}
const BRIEF = `git show ${a.briefsSha}:project-guide/handoff/shared/structure-sweep/briefs/${a.briefFile.split('/').pop()}`
const COMMENTS = `git show ${a.briefsSha}:project-guide/handoff/shared/structure-sweep/briefs/tools/added-comments.mjs | node --input-type=module - ${a.base} ${a.head} ${a.gate}`

const LENSES = [
  {
    key: 'behaviour',
    focus: 'Behaviour kept. Read the whole diff `git diff BASE HEAD` and trace every changed function: what a player sees and hears, the run save and the profile on disk, the order and timing of each call, what a release build does where an assert is dropped, and every behaviour the brief says must not change. Check each item of the brief\'s "Done looks like" against the code.',
  },
  {
    key: 'callers',
    focus: 'Callers, names and scope. For every name the diff deletes, renames or changes the signature of, search the whole tree at HEAD and at the integration tip with `git grep -P` (never `-E` with a word boundary on this Mac): `sketches/core-loop/src`, `tools`, `tests` with `tests/support` and `tests/unit`, scene and resource files, strings passed to `call`, `has_method`, `get` or `set`, `scripts/`, and live pages. Check files touched outside the unit\'s area, forwarders or dead code left behind, a dependency hidden from the lint, and comments the diff adds: run `COMMENTS` and judge each line it prints against `CONTRIBUTING.md` ("Editing conventions": a comment survives only for an outside quirk, tagged `quirk:`, or a header a tool reads).',
  },
  {
    key: 'tests',
    focus: 'Tests, lists and records. For every test the diff changes or adds: does it pin behaviour a user of the code can observe, would it fail if the change were wrong, was any check weakened, deleted or renamed away. Check that `scripts/sketch-lint.baseline.json` only loses entries against the integration tip (`git diff GATE HEAD -- scripts/sketch-lint.baseline.json`), list each changed line of a file a formal model under `.agents/skills/scrapkeep-verify-formal` covers and whether it touches modelled state, and check every record or page the diff edits states the truth in plain words.',
  },
]

const FINDINGS = {
  type: 'object',
  properties: {
    verdict: { type: 'string', enum: ['PASS', 'FAIL'] },
    blocking: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          title: { type: 'string' },
          file: { type: 'string' },
          evidence: { type: 'string' },
          why_blocking: { type: 'string' },
          fix: { type: 'string' },
        },
        required: ['title', 'file', 'evidence', 'why_blocking', 'fix'],
      },
    },
    notes: {
      type: 'array',
      items: {
        type: 'object',
        properties: { title: { type: 'string' }, file: { type: 'string' }, detail: { type: 'string' }, gate_can_fix: { type: 'boolean' } },
        required: ['title', 'file', 'detail', 'gate_can_fix'],
      },
    },
    checked: { type: 'string' },
  },
  required: ['verdict', 'blocking', 'notes', 'checked'],
}

const VERDICT = {
  type: 'object',
  properties: { refuted: { type: 'boolean' }, reason: { type: 'string' } },
  required: ['refuted', 'reason'],
}

const fill = (text) => text.replaceAll('BASE', a.base).replaceAll('HEAD', a.head).replaceAll('GATE', a.gate).replaceAll('COMMENTS', COMMENTS)

const reviewPrompt = (lens) => `${WORKER}

${OVERRIDE}

${STANDIN}

You are one of three independent reviewers of pull request ${a.pr} (unit ${a.unit}) in the Scrapkeep repository, GitHub \`bananahana720/scrapkeep\`. Run \`git fetch origin\`, then read the review brief in full with \`${BRIEF}\` (it is long; read all of it, in parts if your tool cuts it off). It binds you: write nothing, use read-only git only (you may also pipe a file from \`git show\` into \`sh\` or \`node\` when this kickoff names it), start no sub-agent, run no test, no Godot and no lint.

Head \`${a.head}\`, base \`${a.base}\`, integration tip \`${a.gate}\`. Confirm the head with \`git rev-parse\` on the pull request's branch before you read; if it differs, say so in \`checked\` and review the head the brief names.

Your lens, the one you go deepest on: ${fill(lens.focus)}

Report anything else you see that would block the unit as well, but spend your effort on your lens. A blocking issue is a bug a player or a later unit would hit, a broken rule of the brief, a missed caller, a weakened test or a list that grows; quote the code or the command output that proves it. Everything else is a note; say whether the Gate can fix it while merging without another review. Return \`verdict\` FAIL only when \`blocking\` is not empty. In \`checked\`, say what you read and ran, in a few lines.`

const verifyPrompt = (lens, b, n) => `${WORKER}

${OVERRIDE}

${STANDIN}

A reviewer of pull request ${a.pr} (unit ${a.unit}) in the Scrapkeep repository says this blocks the unit. You are skeptic ${n} of three. Try to refute it by reading the code yourself with read-only git: head \`${a.head}\`, base \`${a.base}\`, integration tip \`${a.gate}\`. The unit's brief is \`${BRIEF}\`; read the parts that bear on the claim.

Claim (${lens}): ${b.title}
File: ${b.file}
Evidence given: ${b.evidence}
Why it would block: ${b.why_blocking}

Set \`refuted\` true when the claim is false, when the code at the head already handles it, or when it is real but not blocking under the brief (a note). Set it false when you confirm the claim from the code. If you cannot settle it from the code, set \`refuted\` false and say what you could not settle. Give your reason in a few lines with the code or output that decides it.`

const reviewed = await pipeline(
  LENSES,
  (lens) => agent(reviewPrompt(lens), { label: `review:${lens.key}`, phase: 'Review', schema: FINDINGS, effort: 'high' }),
  (found, lens) => {
    if (!found) return null
    return parallel(found.blocking.map((b) => () =>
      parallel([1, 2, 3].map((n) => () =>
        agent(verifyPrompt(lens.key, b, n), { label: `verify:${lens.key}:${n}`, phase: 'Verify', schema: VERDICT, effort: 'high' })))
        .then((votes) => {
          const cast = votes.filter(Boolean)
          const refuted = cast.filter((v) => v.refuted).length
          return { ...b, lens: lens.key, votes: cast, survives: cast.length > 0 && refuted < 2 }
        }))).then((blocking) => ({ lens: lens.key, verdict: found.verdict, blocking, notes: found.notes, checked: found.checked }))
  },
)

const lensReports = reviewed.filter(Boolean)
const missing = LENSES.map((l) => l.key).filter((k) => !lensReports.some((r) => r.lens === k))
if (missing.length) log(`lens reviewers that returned nothing: ${missing.join(', ')}`)

const report = await agent(`${WORKER}

${OVERRIDE}

${STANDIN}

You write the review report for pull request ${a.pr} (unit ${a.unit}) in the Scrapkeep repository from the findings of a review panel. Read the report format the review brief asks for with \`${BRIEF}\` (read the part on the report and receipt; the rest is context), and follow it exactly.

The panel: three reviewers, each through one lens (behaviour, callers, tests), read head \`${a.head}\` against base \`${a.base}\` and integration tip \`${a.gate}\`. Each blocking claim was then put to three skeptics; a claim survives only when fewer than two refuted it. Lenses that returned nothing: ${missing.length ? missing.join(', ') : 'none'}. A lens that returned nothing is a gap: say so, and do not call the review complete for that lens.

Findings, as data:
${JSON.stringify(lensReports, null, 1)}

Rules for the report:
- Lead with \`VERDICT: PASS\` or \`VERDICT: FAIL\`. FAIL if and only if a blocking claim survived. A gap in a lens is not a pass for that lens; if a lens is missing, lead with \`VERDICT: FAIL\` and name the gap as the blocking issue.
- List each surviving blocking issue with its evidence and the fix, then each claim the skeptics refuted in one line with the reason, then the notes merged and de-duplicated across lenses, each marked whether the Gate can fix it while merging without another review.
- You may read the code with read-only git to settle wording, but add no new finding of your own.
- End with the receipt the brief asks for: the panel's models and effort (every agent was Claude Opus 5.5 at high, standing in for Gemini 4 Neon under ruling em), the commits checked, the method (three lens reviewers, three skeptics per blocking claim, read-only git only), and what was not done (no test, Godot or lint run; no CI read).
- Write plain words, short sentences. Your final message is the report.`, { label: 'report', phase: 'Report', effort: 'high' })

return report
