# Core-loop design documents

[DESIGN-V3](DESIGN-V3.md) owns current gameplay direction. The live plan and handoff are [GRAPH](../../../project-guide/handoff/START-HERE.md) and [ROADMAP](../../../project-guide/handoff/ROADMAP.md); rulings are in [DECISIONS](../../../project-guide/handoff/DECISIONS.md). [ALPHA-PLAN](ALPHA-PLAN.md) and [HANDOFF](../../../project-guide/handoff/START-HERE.md) are historical (1 to 10 Oct). D1 marks historical sources for archival, but this unit keeps every externally referenced file and preserves the storyboard package because its non-Markdown references cannot be repaired inside this fence.

## Current documents

- [ALPHA-PLAN.md](ALPHA-PLAN.md): Historical plan (1 to 10 Oct): authorized scope and milestone definitions.
- [DESIGN-V3.md](DESIGN-V3.md): Single current gameplay design and D1 disposition table.
- [HANDOFF.md](../../../project-guide/handoff/START-HERE.md): Historical handoff log (3 to 10 Oct). The live handoff is [GRAPH](../../../project-guide/handoff/START-HERE.md).
- [HOOK-CHAIN.md](HOOK-CHAIN.md): Detailed chain contract and acceptance work.
- [POLES-FLAILS.md](POLES-FLAILS.md): Wave 20 proposal for poles and flails on the harpoon.
- [SIGHT-PERSONA.md](SIGHT-PERSONA.md): The look persona (9 Nov; year picked 10 Nov): the artist, her habits, how the four makers are told apart, the year, 2010, and how a model, clip or effect gets checked.
- [LEGIBILITY.md](LEGIBILITY.md): Accepted presentation grammar and measurement references.
- [MACHINE-VFX.md](MACHINE-VFX.md): Enemy and boss effects, the specials' tell contract and their budget.
- [TRAVERSAL.md](TRAVERSAL.md): Traversal measurements and definitions consumed by code and tests.
- [TESTING.md](TESTING.md): Test method and historical runner measurements.
- [ROADMAP.md](ROADMAP.md): Historical milestone definitions. The live roadmap is [project-guide/coord/ROADMAP.md](../../../project-guide/handoff/ROADMAP.md).
- OWNER-INTERVIEW-2026-10-02.md (`OWNER-INTERVIEW-2026-10-02.md`): Accepted owner answers and provenance.
- [LORE-TONE-SAMPLE.md](LORE-TONE-SAMPLE.md): Lore tone sample retained by the unit instruction.
- [park/AREA-BLUEPRINT.md](park/AREA-BLUEPRINT.md): Proposed area-authoring blueprint (19 Nov): how a map is split into areas, what each area states, and the loop that builds and checks one, for worlds 2 and 3.
- [STORY-MAP.md](STORY-MAP.md): What the world is and what every place, system, enemy and item means in it, with what each should look, sound and play like. Owns story facts and meaning; read before any design, art or sound work.
- [ABILITY-MUTATIONS.md](ABILITY-MUTATIONS.md): Wave 45 W45-B2 research-first proposal for World 1 kit-swap relics (Tarn, Tally, Cannon), live `ShotBits` plumbing, verb-rewriting items and three evolutions (ruling eg).
- [HEFT-DESTRUCTIBLES.md](HEFT-DESTRUCTIBLES.md): Wave 45 W45-C research-first proposal for heft-scaled destructible props, shortcuts and capped light loot under `BACKLOG.md#q-p22` (ruling eh).
- [WORLD1-DEMO-CATALYST.md](WORLD1-DEMO-CATALYST.md): Approved World 1 Demo creative & technical catalyst spec (`W46-C1` to `W46-C5`), Souls-like difficulty scaling & clutch-mastery contract, working-backwards verification plan, and World 1 Demo release post (ruling ei).
- [PILOT-CADENCE.md](PILOT-CADENCE.md): Single home for how each of the six pilots' weapons fires, timers, ceilings, `hold_auto` fallbacks, rear-of-ball/reticle tells and Depth-1 keystone pairs (ruling ek).
- [WAYFINDING.md](WAYFINDING.md): Finding your way without a mini-map — four distances, command cables, visited flips, `ICE` frost vs uranium-green seams, and park keys (ruling ek).

## Archived documents

Paths preserve the original subfolders. Each reason below comes from D1's closing table.

- STAGES-2-3-LOOPS.md (`archive/STAGES-2-3-LOOPS.md`, archived in git history): Historical world-one loop layouts do not define the three-world alpha.
- STRESS-CAPTURE-1.md (`archive/STRESS-CAPTURE-1.md`, archived in git history): Historical stress evidence is preserved without claiming current performance.
- SYSTEMS-CHAOS.md (`archive/SYSTEMS-CHAOS.md`, archived in git history): Older systems proposals no longer provide independent alpha scope.
- research/PURPOSE-AUDIT-1.md (`archive/research/PURPOSE-AUDIT-1.md`, archived in git history): Historical research informs the consolidated rules; it grants no scope.
- research/R1-why-stay-and-windows.md (`archive/research/R1-why-stay-and-windows.md`, archived in git history): Historical research informs the consolidated rules; it grants no scope.
- research/R2-five-games-replay-juice.md (`archive/research/R2-five-games-replay-juice.md`, archived in git history): Historical research informs the consolidated rules; it grants no scope.
- research/R3-adaptive-music.md (`archive/research/R3-adaptive-music.md`, archived in git history): Historical research informs the consolidated rules; it grants no scope.
- research/R3-tools-and-expertise.md (`archive/research/R3-tools-and-expertise.md`, archived in git history): Historical research informs the consolidated rules; it grants no scope.
- research/economy/ECONOMY.md (`archive/research/economy/ECONOMY.md`, archived in git history): Historical research informs the consolidated rules; it grants no scope.
- stages/stage2.svg (`archive/stages/stage2.svg`, archived in git history): Diagram of the retired world-one loop layout.
- stages/stage3.svg (`archive/stages/stage3.svg`, archived in git history): Diagram of the retired world-one loop layout.

## Kept in place because referenced

The filename scan covers every external `.gd`, `.mjs`, `.json`, `.tsv` and `.md`, including hidden and ignored files. One matching basename is enough to keep a file. Locations below give one reference per file; common basenames can refer to unrelated files and still trigger the keep rule.

- [AUDIO-V3.md](AUDIO-V3.md): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 961; 9 matching lines.
- [E1-DENSITY.md](E1-DENSITY.md): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 1081; 9 matching lines.
- [FEEL-READABILITY.md](FEEL-READABILITY.md): referenced by [docs/decisions.tsv](../../../docs/decisions.tsv) at line 75; 7 matching lines.
- [HANDOFF.md](../../../project-guide/handoff/START-HERE.md): referenced by [TRACKING.md](../../../TRACKING.md) at line 912; 2 matching lines.
- [LEGIBILITY.md](LEGIBILITY.md): referenced by [TRACKING.md](../../../TRACKING.md) at line 911; 25 matching lines.
- [LOOP-REDESIGN.md](LOOP-REDESIGN.md): referenced by [sketches/core-loop/CONTRACTS.md](../CONTRACTS.md) at line 692; 4 matching lines.
- OWNER-INTERVIEW-2026-10-02.md (`OWNER-INTERVIEW-2026-10-02.md`): referenced by [BIBLE.md](../../../BIBLE.md) at line 5; 5 matching lines.
- [STRATEGY-SPINE.md](STRATEGY-SPINE.md): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 987; 4 matching lines.
- [TRAVERSAL.md](TRAVERSAL.md): referenced by [TRACKING.md](../../../TRACKING.md) at line 919; 10 matching lines.
- research/CODEX-REVIEW-1.md (`research/CODEX-REVIEW-1.md`): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 881; 1 matching lines.
- research/CODEX-REVIEW-2-systems.md (`research/CODEX-REVIEW-2-systems.md`): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 987; 1 matching lines.
- [research/attack-reads/ATTACK-READS.md](research/attack-reads/ATTACK-READS.md): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 1184; 4 matching lines.
- [research/build-systems/BUILD-SYSTEMS.md](research/build-systems/BUILD-SYSTEMS.md): referenced by [sketches/core-loop/DESIGN-NOTES.md](../DESIGN-NOTES.md) at line 1174; 36 matching lines.
- [storyboards/.gitignore](storyboards/.gitignore): referenced by [BACKLOG.md](../../../BACKLOG.md) at line 658; 133 matching lines.
- [storyboards/HANDOFF.md](storyboards/HANDOFF.md): referenced by [TRACKING.md](../../../TRACKING.md) at line 912; 2 matching lines.
- [storyboards/index.html](storyboards/index.html): referenced by [BACKLOG.md](../../../BACKLOG.md) at line 668; 85 matching lines.
- [storyboards/manifest.json](storyboards/manifest.json): referenced by [CONTRIBUTING.md](../../../CONTRIBUTING.md) at line 55; 139 matching lines.

- [ALPHA-PLAN.md](ALPHA-PLAN.md): referenced by [BIBLE.md](../../../BIBLE.md) at line 5; 9 matching lines.
- [DESIGN-V3.md](DESIGN-V3.md): referenced by [sketches/core-loop/tools/coordinator/lane-ledger.tsv](../tools/coordinator/lane-ledger.tsv) at line 53; 1 matching lines.
- [HOOK-CHAIN.md](HOOK-CHAIN.md): referenced by [docs/decisions.tsv](../../../docs/decisions.tsv) at line 182; 16 matching lines.
- [TESTING.md](TESTING.md): referenced by [TRACKING.md](../../../TRACKING.md) at line 910; 4 matching lines.

## Other retained historical files

These files have no external match in the required scan, but the retained storyboard package references them from JSON or its packaging script. Moving them would require forbidden non-Markdown repairs. The verification JSON also stays under the explicit JSON restriction.

- [storyboards/CRITIQUE.md](storyboards/CRITIQUE.md): Referenced by sketches/core-loop/design-v3/storyboards/verification/package-checks.json:44. D1 reason: Historical storyboard guidance or review evidence stays with its package.
- [storyboards/PROP-APPEARANCE.md](storyboards/PROP-APPEARANCE.md): Referenced by sketches/core-loop/design-v3/storyboards/verification/package-checks.json:46. D1 reason: Historical storyboard guidance or review evidence stays with its package.
- [storyboards/VIEWED-IMAGES.md](storyboards/VIEWED-IMAGES.md): Referenced by sketches/core-loop/design-v3/storyboards/verification/package-checks.json:47. D1 reason: Historical storyboard guidance or review evidence stays with its package.
- [storyboards/build_package.py](storyboards/build_package.py): Referenced by sketches/core-loop/design-v3/storyboards/verification/package-checks.json:48. D1 reason: Historical storyboard packaging tool, preserved with its package.
- [storyboards/catalog.json](storyboards/catalog.json): Referenced by sketches/core-loop/design-v3/storyboards/verification/package-checks.json:49. D1 reason: Historical storyboard inventory and provenance remain with the package.
- storyboards/prompts/01-entry-v1.txt (`storyboards/prompts/01-entry-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:16. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/01-entry-v2.txt (`storyboards/prompts/01-entry-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:25. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/02-chute-v1.txt (`storyboards/prompts/02-chute-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:47. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/03-window-v1.txt (`storyboards/prompts/03-window-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:69. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/03-window-v2.txt (`storyboards/prompts/03-window-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:78. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/04-impact-v1.txt (`storyboards/prompts/04-impact-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:100. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/04-impact-v2.txt (`storyboards/prompts/04-impact-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:109. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/04-impact-v3.txt (`storyboards/prompts/04-impact-v3.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:118. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/05-return-v1.txt (`storyboards/prompts/05-return-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:140. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/05-return-v2.txt (`storyboards/prompts/05-return-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:149. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/05-return-v3.txt (`storyboards/prompts/05-return-v3.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:158. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/06-choice-v1.txt (`storyboards/prompts/06-choice-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:180. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/06-choice-v2.txt (`storyboards/prompts/06-choice-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:189. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/07-warden-states-v1.txt (`storyboards/prompts/07-warden-states-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:232. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/07-warden-states-v2.txt (`storyboards/prompts/07-warden-states-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:241. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/08-interactables-v1.txt (`storyboards/prompts/08-interactables-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:284. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/08-interactables-v2.txt (`storyboards/prompts/08-interactables-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:293. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/09-anticipation-v1.txt (`storyboards/prompts/09-anticipation-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:328. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/09-anticipation-v2.txt (`storyboards/prompts/09-anticipation-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:337. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/10-sable-v1.txt (`storyboards/prompts/10-sable-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:359. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/11-rivet-v1.txt (`storyboards/prompts/11-rivet-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:381. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/11-rivet-v2.txt (`storyboards/prompts/11-rivet-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:390. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/12-kest-v1.txt (`storyboards/prompts/12-kest-v1.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:412. D1 reason: Historical image prompt preserves provenance for an older concept round.
- storyboards/prompts/12-kest-v2.txt (`storyboards/prompts/12-kest-v2.txt`): Referenced by sketches/core-loop/design-v3/storyboards/catalog.json:421. D1 reason: Historical image prompt preserves provenance for an older concept round.
- [storyboards/verification/package-checks.json](storyboards/verification/package-checks.json): The unit forbids changing JSON files; keep the storyboard verification with its retained package. D1 reason: Historical package check receipt, not current gameplay acceptance.

The lane ledger and every TSV remain in place. README is the navigation index; its presence does not change D1's design dispositions.
