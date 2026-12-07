# Scrapkeep

Scrapkeep is a 3D physics-rolling roguelite built in Godot 4.7.2 + Jolt at `sketches/core-loop`, spanning three worlds (the Spillway, the Dig, and the Highdraft).

See [AGENTS.md](AGENTS.md) for domain guidelines and verification rules.

## Quick commands

```bash
npm run worktree:deps                         # link node_modules in a fresh worktree
npm run sketch:lint                           # GDScript lint, layer & word-budget checks
npm run sketch:fast -- --base main --shuffle  # diff-scoped Godot tests + lint + docs
npm run check:docs                            # markdown links, rules, and hooks
npm run check:project                         # repo metadata, links, and Node arch checks
npm test                                      # Node toolchain tests
```

## Preserved browser proofs

Earlier browser proofs (`/` and `/orchard.html`, under `src/` and `public/`) remain preserved as separate reference proofs and do not qualify the native Godot game:

```bash
npm run dev     # local Vite dev server
npm run verify  # browser proof build and test suite
```
