# Scrapkeep

Scrapkeep is a 3D physics-rolling roguelite built in Godot 4.7.2 + Jolt at `sketches/core-loop`, spanning three worlds (the Spillway, the Dig, and the Highdraft) on the road to a finished-feeling Linux alpha.

## Start here

- **Agent & contributor rules:** [AGENTS.md](AGENTS.md) and [CONTRIBUTING.md](CONTRIBUTING.md)
- **Live orientation & state:** [START-HERE.md](project-guide/handoff/START-HERE.md), [STATE.md](project-guide/handoff/STATE.md), and [ROADMAP.md](project-guide/handoff/ROADMAP.md)
- **Product rulings & open questions:** [DECISIONS.md](project-guide/handoff/DECISIONS.md) and [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md)
- **Architecture & backlog:** [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md), [adr/README.md](adr/README.md), [BIBLE.md](BIBLE.md), and [BACKLOG.md](BACKLOG.md)

## Quick commands

```bash
# Link node_modules in a fresh worktree and install the fast (<9 s) pre-push hook
npm run worktree:deps
npm run hooks:install

# Fast diff-scoped Godot + lint + doc checks
npm run sketch:fast -- --base main

# Documentation, skills, agent config, and Node tests
npm run check:docs
npm run check:project
npm run check:skills
npm run check:agents
npm test
```

See [CONTRIBUTING.md](CONTRIBUTING.md#verification) and [DEVICES.md](project-guide/handoff/DEVICES.md) for full headless Godot runs, save isolation, and RTX 4080 capture commands.

## Preserved browser proofs

The earlier browser proofs — the yard prototype (`/`) and the Iron Orchard combat proof (`/orchard.html`, under `src/` and `public/`) — remain preserved in this repository as separate reference proofs and do not qualify the native Godot game.

```bash
npm run dev     # local Vite dev server for / and /orchard.html
npm run verify  # browser proof build and test suite
```
