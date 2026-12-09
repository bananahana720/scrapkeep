# Handoff: Scrapkeep Phase 2 ("Reach the Stars") Swarm Buildout

- **Status**: Waves 0–6 bold illustrated overhaul is merged and verified on `cand/ahana-consolidated` (`b99dbb27f`, clean working tree, `assets/registry.json` folded with `2,179` assets, Godot 4.7.2 imports stamped `c877e9127`, `main` untouched). Phase 2 reframing, `/sharpen`, and a 4-track codebase inventory of 39 atomic TODOs are complete.
- **Decisions**:
  - Continue using **Nano Banana 3** (`gemini-nano-banana-3`) for 4-angle pilot/enemy turnaround sheets, expression/telegraph plates, and W1/W2/W3 moodboards before asset/UI/lighting builds.
  - Fix broken engine pipes and prototype all 8 measurable tradeoffs (`EXP-01`..`EXP-08`) in Waves 0–1 before scaling content in Waves 2–3.
  - Hold hard invariants: `60+ fps` (`p95 < 12 ms`, `p99 <= 16.7 ms`, `0` hitches `> 50 ms`) at `60–100+` live enemies, zero rendering glitches at any distance, sacred ball momentum (no hitstop or swarmer braking), `60/90/120 Hz` determinism, clean `_reset()`, and legacy JSON save compatibility.
- **Exact paths**:
  - Full Phase 2 Agent-Team Plan, 39-TODO Ledger, Prototype Matrix & Starter Prompt: `/home/andrew/.gemini/antigravity/brain/348421a1-a1a9-4cba-9125-30c5684e8aad/phase2_starshot_plan.md`
  - Track A (Pilots/Rig/NB3): `sketches/core-loop/src/presentation/{ink_outline.gd:253,bake_look.gd:248,hero_assets.gd:1704,pilot_liveliness.gd}`, `tools/blender/{pilot_tarn.py:25,rig_pilot.py,pilot_clips.py,verify_pilot_clips.py}`, `tools/nano_banana/reference_manifest.json`
  - Track B (Feel/Grapple/Enemy Rigs): `sketches/core-loop/src/{game.gd:685,presentation/juice.gd:22,presentation/enemy_clips.gd:23,combat/enemy.gd:340,movement/harpoon.gd:22,presentation/line_view.gd:128,presentation/grapple_rig.gd:1107,presentation/mix_rows.gd:41,presentation/vfx.gd:375}`
  - Track C (Builds/Proc/Chemistry): `sketches/core-loop/src/build/{triggers.gd:11,elements.gd:41,element_field.gd:108,parts.gd:23,build.gd:365}`, `src/experimental/jury_rig_synergies.gd`, `src/ui/{why_callout.gd:147,build_readout.gd:405}`
  - Track D (Hordes/Perf/W1-W3 Maps): `sketches/core-loop/src/world/{director.gd:56,park/risk_sites.gd:12,interactables.gd:71,interact.gd:66,trade_pockets.gd:23,pockets/pocket_draw.gd:129}`, `src/core/secrets.gd:4`, `src/combat/attack_budget.gd:3`, `tools/perf_bench.gd:20`
- **Open risks / blockers**:
  - 9 product/preference choices in Section 3 of `phase2_starshot_plan.md` cannot be settled by experiment (pilot sculpt bar, Cannon rigid vs flex, Patch playable vs hidden, `Ctrl` split, procedural vs baked clips for Wardens/Rogues, proc-chain depth `2` vs `3`, elemental layer RPS, curse depth, horde silhouette & W2 lighting mood) — lock with Andrew upfront via `ask_question` before Wave 2 content buildout.
  - Never touch live saves (`~/.local/share/godot/app_userdata/core-loop`), `sketches/core-loop/package.json`, or `main`; keep Vulkan captures off active workspace.
- **Next step**: Read `/home/andrew/.gemini/antigravity/brain/348421a1-a1a9-4cba-9125-30c5684e8aad/phase2_starshot_plan.md`, verify `git status -s` on `cand/ahana-consolidated`, ask Andrew to confirm the Section 3 preference calls (defaults recommended), then spawn the Wave 0 `/swarm` workers (NB3 plates, engine pipe fixes, and `s4_horde60`/`s5_horde100` perf harness).
