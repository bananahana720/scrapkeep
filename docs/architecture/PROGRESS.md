# Architecture Entropy Reduction Progress

Quantitative baseline, serial integration receipt ledger, and live architectural entropy scoreboard for the `reduce_architectural_entropy` initiative.

Cross-references: [ARCHITECTURE-MAP.md](./ARCHITECTURE-MAP.md) · [OPTIMIZATION-POOL.md](./OPTIMIZATION-POOL.md) · [PENDING-DECISIONS.md](./PENDING-DECISIONS.md)

---

## Baseline Metrics (`HEAD` `aa5c74047`)

Measured on Mac Studio (`darwin` arm64, Node `v22+`, Godot `4.7.2.stable.official.ed1daf0bf`) prior to any refactoring edits:

### Toolchain & Test Baseline

| Check / Surface | Baseline Result (`aa5c74047`) | Wall Time | Notes |
| --- | --- | ---: | --- |
| `node scripts/import-stamp.mjs import` | `PASS` (1 pass, tree `efb5bca50`) | `20.80 s` | Isolated scratch `HOME` + `XDG_DATA_HOME`. |
| `npm run sketch:fast -- --test run_store_test --test profile_store_test` | `PASS` (`2/2` tests, `0` flaky, `0` base-red) | `3.27 s` | Cached import stamp; `safe_store_test` does not exist by that filename. |
| `npm test` (`scripts/ci/node-tests.mjs`) | `PASS` (`1,123` pass, `0` fail, `1` skipped `w15`) | `10.49 s` | `13` additional `scripts/**/*.test.mjs` files (`85` tests) were orphaned from `package.json#scripts.test` (`sitting-producers.test.mjs:476` failed due to live `KNOWN-FAILING.tsv` `2026-11-28` review dates; queued in [NG-1](./OPTIMIZATION-POOL.md#ng-1)). |
| `npm run lint:js` (`oxlint`) | `PASS` (`0` warnings, `0` errors across `200` files) | `0.23 s` | Excludes `.agents/hooks/` and `project-guide/handoff/sitting-kit/` at baseline. |
| `npm run format:check` (`oxfmt`) | `FAIL` (`68 / 261` files) | `0.21 s` | Directory args scan `.md`/`.json`/`.css` (`format-changed.mjs` filters `JS_FILE` only) + ~32 pre-Wave-44 JS/MJS files; queued in [NG-4](./OPTIMIZATION-POOL.md#ng-4). |
| `npm run check:project` | `PASS` (`27` Markdown files, `105` links, lockfile parity) | `0.18 s` | — |
| `npm run check:docs` | `PASS` (`47` Markdown files, `1,887` links, `0` failures) | `0.47 s` | Includes `check:skills` (`0.20s`), `check:agents` (`0.20s`), `wave-state`, `known-failing` (`15` `INFO` overdue review notes), and `DECISIONS.md` letters. |
| `npm run sketch:lint` | `PASS` (`0` findings, `3,881` player strings) | `1.19 s` | Baseline pins: `L1=15 L2=2 L3=2 L4=1 W1=0 W2=0 W4=0 W6=27 W7=1 S8=0`. |
| TLA+ Formal Sync (`11` specs, `38` `.gd` files) | `PASS` (`11/11` `drifted: NONE`) | `<0.50 s` | Verified via `scripts/gate/model-receipts.mjs` coverage diff against sync commits. |

### Architectural Entropy Baseline

| Entropy Metric | Baseline Count (`aa5c74047`) | Target Direction | Enforcing Guard |
| --- | ---: | --- | --- |
| Compile-time circular `preload` / `extends` / `class_name` SCCs | `6` SCCs (`SCC-1`..`SCC-6`, incl. `SCC-5` loader deadlock) | `0` SCCs | `sketch-lint` `L11a` (queued in [NG-3](./OPTIMIZATION-POOL.md#ng-3)) |
| Two-file `preload` + runtime `load()` cycles | `4` pairs | `0` pairs | `sketch-lint` `L11a` / review |
| Upward cross-layer `src -> src` dependency sites (vs 7-tier DAG) | `315` sites | Monotonic downward ratchet (`0` new) | `sketch-lint` `L11b` (queued in [NG-3](./OPTIMIZATION-POOL.md#ng-3)) |
| `tools/*.gd -> res://tests/` dependency sites | `12` sites | `0` sites | `sketch-lint` `L11b` (queued in [NG-3](./OPTIMIZATION-POOL.md#ng-3)) |
| Cross-file non-virtual private `_` reach-ins (`src/` + `tools/`) | `908` sites (`501` `src/`, `407` `tools/`) | Monotonic downward ratchet (`0` new) | `sketch-lint` `L12` (queued in [NG-3](./OPTIMIZATION-POOL.md#ng-3)) |
| `deep-sweep` full-tree leads (`D1` / `D2` / `D3` / `D4` / `D5`) | `2,346` (`D1=200, D2=876, D3=291, D4=960, D5=19`) | Net reduction every round | `scripts/deep-sweep.mjs` + `L12` |
| Orphaned `*.test.{js,mjs}` files outside `npm test` | `13` suites (`85` tests) | `0` orphaned suites | Rule `N1` ([NG-1](./OPTIMIZATION-POOL.md#ng-1)) |
| Godot-spawning scripts bypassing macOS+Linux scratch save isolation | `5` live-save leaks + `1` `/tmp` leak | `0` leaks | Rule `N2` + `safety-gate.mjs` ([NG-1](./OPTIMIZATION-POOL.md#ng-1), [NG-2](./OPTIMIZATION-POOL.md#ng-2)) |
| Duplicated `scripts/**/*.mjs` root / `isMain` / git / Godot-bin sites | `135` root + `70` `isMain` + `44` git + `14` bin | Canonical `scripts/lib/*` | Rule `N2` ([NG-2](./OPTIMIZATION-POOL.md#ng-2)) |

---

## Integrated Batches

Append-only ledger of reviewed, gate-verified batches landed serially onto `reduce_architectural_entropy`:

| Round | Batch ID | Integrated Commit | Owner | Reviewer Verdict | Complexity / Entropy Delta | Verification Receipt |
| :---: | --- | --- | --- | --- | --- | --- |
| `2` | **G-1** | `642b1bf56` | `gate-integrator` | `PASS` (`#27`) | Established canonical governance suite (`ARCHITECTURE-MAP.md`, `OPTIMIZATION-POOL.md`, `PROGRESS.md`, `PENDING-DECISIONS.md`) synthesizing all 6 Round 1 audits (`aa5c74047` baseline). | `npm run check:project` PASS, `npm run check:docs` PASS (`0` failures) |
| `2` | **NG-1** | `162e6fb12` *(from `78c14ec81`)* | `node-arch-guards` | `PASS` (`#27`) | Closed `.gitignore` symlink leak, hardened `safety-gate.mjs` (macOS live-save + lockfile/dep guards), closed `5` live-save + `1` `/tmp` leaks, decoupled `sitting-producers.test.mjs`, rescued `13` orphaned test suites (`+133` tests -> `1,257` total), and enforced Rule `N1`. | `npm test` (`1,257` total, `0` fail), `node-tests --shuffle`, `lint:js`, `format-changed`, `check:project`, `check:docs`, `check:agents`, `check:scope --no-build`, `pre-push` (`0.62s / 9s`) |
| `2` | **DC-1** | `c9c80cce9` *(from `5b64754bd`)* | `docs-curator` | `PASS` (`#34`) | Centralized all open inquiries, promise calls, 20 Gate/loop assumptions, and sitting prompts into `project-guide/handoff/OPEN-INQUIRIES.md`; condensed `15` handoff/decisions/lessons/promises docs (`526,260 B -> 185,228 B`, **`-341,032 B` / `-64.8%`**, `-943` net lines) preserving `102/102` active rulings and all anchors. | `check:docs`, `check:project`, `check:skills`, `check:agents`, `sketch:placeholders`, `npm test`, `pre-push` |
| `2` | **UP-1** | `a5624f827` *(from `b39e3489d`)* | `godot-ui-pres` | `PASS` (`#49`) | Extracted `tools/w12_side_rig.gd` (migrated 13 `w12_*side*.gd`), `src/ui/page_shell.gd` + `UiDraw.label()`, unified spatial WAV/RIFF onto `FoleyAudio` & 5x `_relative` onto `RecipeProps.relative_transform()`, broke `SCC-6` (`controls_diagram <-> field_notes`) + 2 intra-`presentation` cycles (`crew_lamp`, `codex_banner`); **`-4,187` net LOC** (`0` TLA+/SHA-pin touches). | `import-stamp.mjs import`, `sketch:lint`, focused UI/presentation `sketch:fast` tests, `check:project`, `check:docs`, `pre-push` |
| `2` | **DC-2 + DC-3 + DC-2-fix** | `ef2b53ce3`, `3031880a0`, `035f1bec5` *(from `90b7de26a`..`9c96fa095`)* | `docs-curator` | `PASS` (`#54`) | Condensed root docs (`BACKLOG`, `TRACKING`, `ORCHESTRATOR`, `CONTRIBUTING`, `README`, `BIBLE`, `AGENTS`, `adr/README` indexing both `TADR-011`s), pruned `DESIGN-NOTES`, `CONTRACTS`, 8 superseded `design-v3` plans, and 2 historical TSVs (`docs/decisions.tsv`, `lane-ledger.tsv`), harvested `DESIGN-NOTES` `L3018–3073`, and repaired all **`173` broken Markdown links** across `sketches/core-loop/**/*.md`; **`-2,425,866 B` / `-14,307` lines** (`-2.77 MB` / `-15,250` lines cumulative with `DC-1`, `0` file deletions). | `check:docs`, `check:project`, `check:skills`, `check:agents`, `sketch:lint`, `npm test`, `pre-push` |
| `2` | **NG-2** | `10ec918c7`, `45013f4f3` *(from `32bacb2bc`, `2b7338316`)* | `node-arch-guards` | `PASS` (`#60`) | Built canonical `scripts/lib/{cli,git,godot-runtime,fs-walk}.mjs`, migrated `63` scripts (`-622` net caller LOC), fixed `7` buggy `i += 2` receipt CLI loops and `6` additional macOS/live-save/temp-dir leaks, and enforced **Rules `N1` + `N2`** in `scripts/check-node-arch.mjs` (`119` non-test JS/MJS files, `0` findings). | `npm test` (`1,267` total, `0` fail), `node-tests --shuffle`, `lint:js`, `check:node-arch`, `check:project`, `check:docs`, `pre-push` |
| `2` | **NG-3a** *(pool `NG-4`)* | `cd6fbc55e` *(from `7809c2f2d`)* | `node-arch-guards` | `PASS` (`#67`) | Enforced **Rules `N3`–`N5`** (`/no-comments` across `215` JS/MJS files, web-proof/Orchard DAG isolation, `env-registry.mjs` `8/8` parity), achieved repo-wide `npm run format:check` `PASS` (`68 -> 0` failing files) + expanded `lint:js`, hardened `server/index.js`, `sitting-kit/serve.mjs`, and `safety-gate.mjs` read/search tools, and unified `scripts/lib/markdown.mjs` extending `check:docs` to `283` MD files (`handoff/` + `sketches/core-loop/`, `1,534` links + `npm run` script validation). | `lint:js`, `format:check`, `check:node-arch` (`N1`–`N5`), `check:project`, `check:docs` (`283` MD), `npm test` (`1,277` total), `npm run verify`, `pre-push` |
| `2` | **UP-2** | `1e096656c` *(from `df6c908b3`)* | `godot-ui-pres` | `PASS` (`#76`) | Extracted `tools/capture_rig.gd` (migrating all 10 Cluster A+B capture tools, `-664` net LOC across capture tools / **`-345` net LOC** commit-wide), eliminated **`78` intra-slice `D2` reach-ins** (`60` `BotDriver` facade + `18` UI/pres public methods), and decoupled all **`12 -> 0` `tools -> res://tests/*.gd` imports** via `tools/support/*` (`0` tracked files deleted, `0` TLA+/SHA-pin touches). | `import-stamp.mjs import`, `sketch:lint`, focused `sketch:fast` suite (`6/6`), `check:project`, `check:docs`, `pre-push` |
| `2` | **CS-1** | `ed03d8bef` *(from `a6af57b5b`)* | `godot-core-state` | `PASS` (`#79`) | Unified `RunLog`/`Codex`/`SafeStore` (`sketch-lint` `L2` `2 -> 1`) and `ScrapbookStore`, extracted `core/row_check.gd` & `core/stage_table.gd`, broke **`SCC-2`** (`ChallengeDials <-> PackPressure`), unified `StatCache`/`BuildSheet` + fixed W50 `Synergies.all_evolutions()` bug, deleted dead reroll fallback/unused preloads/self-`load()`s, hardened `7` `reset_for_tests()` hooks (**`-188` net LOC**, `0` TLA+ touches). | `import-stamp.mjs import`, `sketch:lint` (`L2=1`), focused `sketch:fast` suite, `check:project`, `check:docs`, `pre-push` |
| `2` | **SW-1** | `ee25d0410`..`823d2b56a` *(from `1a3bce506`..`000512b6f`)* | `godot-sim-world` | `PASS` (`#79`) | Unified `world/model_kit.gd` across 4 device loaders + broke **`SCC-4`** (`cracked_cache.gd`), encapsulated `Terrain` & `Warden`/`Enemy`/`WardenLook`/`WardenKit`/`Waking` public APIs (**`~48` `D2` reach-ins eliminated**, preserving SHA-pinned `warden_swarm.gd` & `Mind.warm_arena`), extracted `boss/arena_attacks.gd` (exact `seed + k * 104729` RNG parity) and `combat/sector_carver.gd` (`rivet_kit.gd` `1,761 -> 1,170` L, `D5` `19 -> 18`; **`-42` net LOC**, `0` TLA+ touches). | `import-stamp.mjs import`, `sketch:lint`, focused `sketch:fast` suite, `check:project`, `check:docs`, `pre-push` |
| `2` | **NG-3b** *(pool `NG-3`)* | `75baa200f` *(from `30f09e098`)* | `node-arch-guards` | `PASS` (`#84`) | Added mechanically enforced GDScript architecture guards in `scripts/sketch-lint-arch.mjs` + `scripts/sketch-lint.mjs` (`L11a` Tarjan compile-time SCC ratchet pinned at `3`, `L11b` unconditional `0`-baseline `src`/`tools -> res://tests/*.gd` ban + 7-tier DAG ratchet pinned at `312` sites, `L12` cross-file `_` reach-in ratchet pinned at `760` sites, monotonic `--sync-baseline` downward-only updater), expanded `lint:js`/`format:check` to `.agents/skills`, and polished `#67` notes (`sitting-kit/serve.mjs`, `check-project.mjs`). | `sketch:lint` (`1.28s`, `0` findings), `lint:js` (`219` files), `format:check` (`217` files), `check:node-arch` (`N1`–`N5`), `check:project`, `check:docs`, `npm test`, `pre-push` |
| `3` | **UP-3** | `20c4cc656` *(from `b8e848d9e`)* | `godot-ui-pres` | `PASS` (`#94`) | Broke **`SCC-1`** (`bake_look`, `enemy_motion`) & **`SCC-3`** (`arena_bowl_dress`) ratcheting `L11a` `3 -> 1`, migrated `hero_assets.gd`, `arena_waking_dress.gd`, and `park_props.gd` onto `SW-1` public APIs ratcheting **`L12` `760 -> 719`** (`-41` sites), and wired all `8` `CS-1`/`SW-1` `reset_for_tests()` hooks into `tools/test_batch_driver.gd` (`0` TLA+ touches). | `sketch-lint --sync-baseline` (`L11a=1`, `L12=719`), `import-stamp.mjs import`, focused `sketch:fast --shuffle`, `check:project`, `check:docs`, `pre-push` |
| `3` | **DC-4** | `626f582c7` *(from `e9ee1cab6`)* | `docs-curator` | `PASS` (`#104`) | Added `adr/TADR-012-enforced-architecture-and-toolchain.md` (`Status: Accepted`) codifying the 7-tier GDScript DAG (`L11a`/`L11b`/`L12` + `--sync-baseline`), canonical `scripts/lib/*` + `N1`–`N5` guards, and centralized `docs/architecture/*` + `OPEN-INQUIRIES.md` ownership; indexed `TADR-012` in `adr/README.md`. | `check:docs` (`284` MD, `1,548` links), `check:project`, `pre-push` |
| `3` | **CS-2** *(folded `CS-3`, `CS-4`)* | `4f981cc22` *(from `0cc1e8ad9`)* | `godot-core-state` | `PASS` (`#112`) | Broke final **`SCC-5`** (`player_ball <-> combat/weapons`, moving Kest constants to `tuning.gd` & `STRIKE_DAMAGE` to `contact.gd`) -> **`L11a` `1 -> 0` (ZERO compile-time SCCs repo-wide!)**; unified `Parts._roll_core` + `RollSpec` + full `reset_for_tests()`, extracted `core/app_shell.gd` & `core/bindings.gd`, thinned `game.gd` (`L11b` `312 -> 295`, `L12` `719 -> 714`), added `SafeStore.shape_ok`, `Profile` camp accessors, `RigidBall.has_floor_contact()`, and typed `RunState`/`Context` fields; synced `6` TLA+ coverage files (`11/11` `drifted: NONE`). | `sketch-lint --sync-baseline` (`L11a=0`, `L11b=295`, `L12=714`), `11/11` TLA+ `drifted: NONE`, `import-stamp.mjs import`, focused Godot tests, `check:project`, `check:docs`, `check:skills`, `pre-push` |
| `3` | **SW-2** *(folded `SW-3`)* | `67c4e3945`..`7a4638c95` *(from `f2f26001a`..`266f0d992`)* | `godot-sim-world` | `PASS` (`#125`) | Deepened `combat/actives/active_fx.gd` (`0` `combat._*` reach-ins in `actives/`), unified `18` crew/enemy scripts onto `combat/enemy_model_kit.gd` + `enemy_casting.gd`, extracted `combat/tally_kit.gd` (`790` L) & `combat/consumables_runtime.gd` (`475` L) trimming `combat.gd` by `-807` LOC (`7,609 -> 6,802` L), promoted `combat.gd`/`ultimate.gd` kit-host surface + world/rack/relic read accessors -> **`L12` `714 -> 520` (`-194` reach-ins, `-42.7%` vs baseline `908`)**; wired `EnemyModelKit`/`TallyKit`/`Swatter` resets into `test_batch_driver.gd`; synced `4` TLA+ coverage files (`11/11` `drifted: NONE`). | `sketch-lint --sync-baseline` (`L11a=0`, `L11b=295`, `L12=520`), `11/11` TLA+ `drifted: NONE`, `import-stamp.mjs import`, `test_batch_reset_test` + `--shuffle` suite, `check:skills`, `check:project`, `check:docs`, `pre-push` |

---

## Current Entropy Scoreboard

Updated on every serial integration commit onto `reduce_architectural_entropy`:

| Metric | Baseline (`aa5c74047`) | Current | Net Delta |
| --- | ---: | ---: | ---: |
| Orphaned Node test suites | `13` | `0` *(Rule `N1` enforced)* | `-13` (`-100%`) |
| Live-save / temp-dir isolation leaks | `12` *(6 in NG-1 + 6 in NG-2)* | `0` *(Rule `N2` + read/write `safety-gate`)* | `-12` (`-100%`) |
| JS/MJS formatting & `/no-comments` violations | `68` `format:check` fails + `25` commented files | `0` *(Rule `N3`–`N5` + `format:check` PASS across `217` files)* | `-100%` |
| Node `scripts/` migrated to `scripts/lib/` | `0` | `63` scripts + unified `markdown.mjs`, `env-registry.mjs`, `sketch-lint-arch.mjs` | `+63` unified |
| Project documentation bloat & link coverage (`DC-1`..`DC-4` + `NG-3a`) | `4,292,000+ B` (`51` MD checked) | `-2,766,898 B` pruned (`-15,250` L); `284` MD files checked | `-2.77 MB` (`0` broken links across `1,548` links) |
| `src`/`tools -> res://tests/*.gd` imports | `12` | `0` *(unconditionally banned by `L11b`)* | `-12` (`-100%`) |
| Compile-time GDScript SCCs (`L11a` enforced) | `6` | `0` *(all `SCC-1`..`SCC-6` eliminated!)* | `-6` (`-100%`) |
| Upward `src -> src` DAG sites (`L11b` enforced) | `315` | `295` *(ratcheted across `128` files)* | `-20` (`-6.3%`) |
| Two-file `preload` + `load()` cycles | `4` | `2` *(`crew_lamp`, `codex_banner` broken)* | `-2` (`-50%`) |
| Cross-file private `_` reach-ins (`L12` enforced) | `908` | `520` *(ratcheted via `--sync-baseline`)* | `-388` (`-42.7%`) |
| Giant files `>= 1,500` LOC (`D5`) | `19` | `18` *(`rivet_kit.gd` `1,761 -> 1,170` L; `combat.gd` `-807` L)* | `-1` |
| `sketch-lint` `L2` raw-IO baseline | `2` | `1` *(`codex.gd` removed)* | `-1` (`-50%`) |
| GDScript net LOC reduction (`sketches/core-loop/`) | `0` | `-4,152` | `-4,152` LOC |
| TLA+ formal models in sync | `11 / 11` | `11 / 11` | `0` drift |
