---
trigger: glob
globs: "**/src/**/*.js, **/index.html, **/orchard.html, **/server/**/*.js, **/project-guide/handoff/sitting-kit/*, **/project-guide/handoff/sitting-kit/**/*"
description: "Preserved browser proofs and Sitting Kit rules."
---

# Browser Proofs & Sitting Kit Rules

- **Keep separate from Godot:** `/` and `/orchard.html` are preserved browser proofs; their checks never qualify `sketches/core-loop/`.
- **Orchard layering:** Keep state in `src/orchard/simulation.js`, rendering in `scene.js`, geometry in `models.js`, and input/UI in `main.js`. Damage and telegraphs share committed geometry.
- **Web checks:** Use `modern-web-guidance` for non-trivial DOM/CSS work, run `npm run verify`, and use `scrapkeep-verify-web` to inspect rendered browser UI.
