# Scrapkeep

3D physics-rolling roguelite in Godot 4.7.2 + Jolt (`sketches/core-loop/`).

See [AGENTS.md](AGENTS.md) for working rules and checks, and the principles behind the game: [product](docs/PRODUCT.md), [design](docs/DESIGN.md), [security](docs/SECURITY.md).

Some of the game's music is made with [ACE Music](https://acemusic.ai) (acemusic.ai). Its notice is in [sketches/core-loop/NOTICE](sketches/core-loop/NOTICE).

## Commands

```bash
npm run worktree:deps                                  # link node_modules in a fresh worktree
npm run sketch:lint                                    # GDScript lint, layer & word checks
npm run sketch:fast -- --base origin/t3/trunk --shuffle # diff-scoped Godot tests + lint + docs
npm run dev:console -- recipe combat-visual-check      # drawn combat/HUD/FlashGuard visual check
npm run gauntlet:eyes                                  # verify lane hashes, reference packs and three headless runs
npm run gauntlet:eyes -- lane roll --out artifacts/local/roll  # film the best six seconds with audio
npm run sketch:ui-audit                                # UI/playtest findings ledger check
npm run check:docs                                     # markdown links, agents, and handoff checks
npm run check:project                                  # metadata, links & Node arch checks
npm test                                               # Node toolchain tests
```
