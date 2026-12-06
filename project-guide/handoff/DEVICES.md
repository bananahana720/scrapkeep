# Machines, environments and save isolation

Operational rules for the Mac Studio (Gate), Andrew's Linux PC (`ahana`), and overflow cloud containers. Never compare Mac timings, frame readings, or simulation hashes directly against Linux ones; cross-platform pins live side by side via `sketches/core-loop/tests/support/platform_pin.gd` (`pick(linux, mac)`).

## 1. The Mac Studio (Coordinator & Gate — `ruling eb`)

- **Hardware & checkout:** Apple M5 Max (18 cores, 36 GB unified memory, macOS), dedicated to agent/Gate execution (`~/projects/scrapkeep` plus isolated worktrees; run `npm run worktree:deps` in fresh worktrees).
- **Required shell env (export `GODOT_BIN` *before* changing `HOME`):**
  ```bash
  export PATH="/opt/homebrew/opt/openjdk/bin:/opt/homebrew/bin:$PATH"
  export GODOT_BIN="/Users/hanabanana/Applications/Godot_4.7.2.app/Contents/MacOS/Godot"
  export HOME="$PWD/artifacts/local/godot-home"
  export XDG_DATA_HOME="$PWD/artifacts/local/xdg-data"
  ```
  *Why:* Non-interactive shells omit `/opt/homebrew/bin`, and macOS Godot ignores `XDG_DATA_HOME`, resolving `user://` under `$HOME/Library/Application Support/Godot/app_userdata/core-loop`. Automated runners (`sketch-fast.mjs`, `sketch-smoke.mjs`, `gate/pc.mjs`, `tests/trees/child_runs.gd`) isolate `HOME` via `scripts/godot-home.mjs`; manual Godot commands must set `HOME` to `artifacts/local/` explicitly.
- **Imports & TLA+ formal checks:** Stamp fresh worktrees with `node scripts/import-stamp.mjs import` (`L71`). `scripts/gate/model-receipts.mjs` requires OpenJDK on `PATH` and an absolute `TLA2TOOLS=/path/to/tla2tools-1.7.4.jar` (or `--jar`), since scratch `HOME` hides `~`-relative jars.
- **Off-screen rendering & macOS quirks:** Run drawn probes/stills only through `node scripts/gate/display-run.mjs --offscreen <qualified-script> -- <args>` so no window steals focus ([picture-proof.md](../../.agents/skills/scrapkeep-verify/references/picture-proof.md), [W1-144.md](../../docs/promises/W1-144.md)). Headless macOS exits print benign RID/resource leak lines skipped on Darwin by the test runner (`BACKLOG MG-01`). Packed macOS builds (`npm run sketch:export-mac`) require Andrew's go-ahead (`OI-05`).

## 2. The Linux PC (`ahana` — GPU & Linux build hardware)

- **Hardware & access:** Arch Linux (Omarchy), single **RTX 4080** (`device 0`, 355 W via `nvidia-tune.service`; RTX 3060 `device 1` removed — dual-GPU checks fall back to `device 0` when `1` is absent), checkout `/home/andrew/Projects/scrapkeep`, reachable from Mac via `ssh ahana 'bash -lc "..."'` (mise shims require login shell; fetch and work detached or in a worktree without disturbing local edits).
- **Standing scope (Andrew, 19 Nov 2026):** Free hardware for tests, `sketch:fast`, gate shards, builds, renders, and GPU readings. **Still requires go-ahead:** installing system packages (e.g., `xorg-server-xvfb`), installing builds onto Andrew's desktop, force-pushing, or touching `~/.local/share/godot/app_userdata/core-loop`.
- **Godot & save isolation on Linux:**
  ```bash
  export GODOT_BIN="/usr/bin/godot"
  export XDG_DATA_HOME="$PWD/artifacts/local/test-home"
  ```
- **GPU & capture rules:**
  - **RTX 4080 (`device 0`) owns all frame-time grading** via headless `gamescope` (`--capture=mangohud` or engine CSV via `scripts/frametime-check.mjs`). Readings count only on an idle 4080 (void if Andrew is playing, `mpvpaper` is unpaused — launch via a binary named `godot` — or music/render jobs touch the card).
  - **Previously used `RTX 3060 (device 1)`** (removed from `ahana`; stem splits, music renders, and Cycles stills now share `device 0`, and never overlap with active 4080 frame/film runs: `tools/blender/cycles_device.py`; single-4080 adaptive beats dual-GPU unless adaptive sampling is off via `SCRAPKEEP_CYCLES=all`).
  - After an Arch NVIDIA driver update (`Driver/library version mismatch`), ask Andrew for a reboot; never hold/pin pacman packages. Keep interactive PC waits `<= 45 min` per turn (`ruling dn`).
- **Gitignored ACE Oggs:** Tests use procedural synth without Oggs; Linux release exports require synced 20 ms-repaged stems matching `STEMS.sha256` (`repage.py apply` + `scripts/music/mx stem-hashes`).

## 3. Overflow cloud containers

Setup lives in [tools/cloud/CLOUD-SETUP.md](../../tools/cloud/CLOUD-SETUP.md) (`.claude/hooks/session-start.sh` installs Godot 4.7.2, Blender 5.2.2 shim `scripts/cloud/blender`, and npm deps on 4 vCPU / 15 GB RAM CPU-only boxes). Suitable for unit/smoke shards (`<= 6` concurrent Godot lanes), headless win-proof exports, and deterministic CPU Blender rebuilds. Cloud frame/perf timings never count (`L18`, `L55–L58`), and `artifacts/local/` disappears when idle containers recycle.
