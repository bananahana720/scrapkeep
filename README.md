# Scrapkeep

3D physics-rolling roguelite in Godot 4.7.2 + Jolt (`sketches/core-loop/`).

See [AGENTS.md](AGENTS.md) for guidelines and verification commands.

## Commands

```bash
npm run worktree:deps                         # link node_modules
npm run sketch:lint                           # GDScript lint & word checks
npm run sketch:fast -- --base main --shuffle  # diff-scoped Godot tests
npm run check:docs                            # docs, rules, and hooks
npm run check:project                         # metadata & Node arch
npm test                                      # Node toolchain tests
```
