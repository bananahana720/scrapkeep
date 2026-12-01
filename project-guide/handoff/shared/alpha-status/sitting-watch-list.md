# Sitting watch list

Human-only checks for Andrew's World 1 and Full-Alpha playtest sittings (`ruling co`): feel, by-ear audio, and real hardware (`ahana` RTX 4080, Hyprland, gamepad).

- **Full context, open product inquiries, and overturnable Gate assumptions** are centralized in [OPEN-INQUIRIES.md](../../OPEN-INQUIRIES.md) (§3 holds the complete sitting breakdown).
- **Screen legibility and look checks** go through the player's-eye film pass first ([scripts/redteam/README.md](../../../../scripts/redteam/README.md)) and track open defects in [PLAY-FINDINGS.tsv](../../PLAY-FINDINGS.tsv).

## World 1 sitting (Spillway: Title, Camp, Dam, Flume, Slag Bowl)

- **Run-start briefing & menus (`ruling cl`):** Free cursor on paused kit + start-pick cards; `1–3`, click, `V` reroll, and stick+confirm; no carried confirm between pages; instant mouse-look on roll; 6-rung tier gauges (`Crowd`, `Hits`, `Regen`, `Pay`) readable by mouse and pad; `Esc`/`P`/`Start` pauses cleanly over the tier card and returns `Esc` on summary to Camp (`tests/start_card_pointer_test.gd`).
- **Hardware, windowing & frame feel:** Hyprland workspace switch and controller unplug auto-pause cleanly; build stamp shows in Settings and boot card; cold launch and Flume entry drop (`~58 ms` + frames `+1..+5`) feel like one landing beat on the 4080; `Reduce flashes` toggle (`FlashGuard`) keeps every active readable.
- **Gamepad layout:** D-pad down fires the racked active (`F` glyph shown on the 6th bar slot) while radio next-track is keyboard-only (`.`) — keep active on D-pad down, and add D-pad glyphs?
- **Run clock & difficulty calibration (`rulings ag, ax, cu`):** Record human completionist and skipper wall times against bot medians (`20.8 min` / `7.2 min`; Flume `154 s` vs `180 s` band floor).
- **Dam & Flume fights and terrain:** Dispatcher unanswered escalation (`chaser -> hooker -> brute`); Dam Warden slanted water sheet from east (`~39°`) and slow-roll (`~4 m/s`) entry (`ruling cm`); 1-in-7 water-topped `4 s` Dam break window; roll-off at Dam `eye_fin_east` (`98, 103, 137`) and Flume pre-gate ledge (`271, 0.4, 480`).
- **Brindle boss duel (`rulings bs, bv, cf, ed`):** Arrival arc (`1.4 s`), slow-mo comic inset (`0.3x`, `2.3 s`), phase-turn camera glance (`0.7 s`), brass banked damage on `28/24/22 s` held floors, light-build Furnace pace, phase-3 `"Make him hit walls"` read (vs adding an amber wall-hit mark), and rout scooter flight (`1.2 s`).
- **HUD & world legibility at speed:** Velocity-led objective line + `1.6 s` completion tick; fight brackets (`MAGNET`, `VENT CAP`, `COCKPIT`); `HEALTH`/`ARMOUR` + 3-step `THREAT` blink; overhead danger diamond (`danger_mark.gd`); single dashed wall-kick/slingshot aim line; world-stamped grey panel popups; `RUN OVER` `"cogs left"`.
- **Look, contrast & sightlines:** Brindle petrol/bone hull over Fleet oxide arena; Dam oxide machines in dawn shade; Shift Boss vs lobber silhouette at `30 m`; shrink-out death debris; Dam lime beam (`PF-28`); Flume canal `2–17 cm` liner seam; `80–100 m` far-prop LOD darkening; half-height summary comic (`450 px`); cursed stage-card repeat line; Flume crew hello resuming after Warden reveal card.
- **Music & voices by ear:** Roam-to-Warden 1-beat drum pivot; reactive Warden track form vs `--warden-form=loop`; loop joins and stretch across roam/boss/title tracks; 6+ kill chain bar-locked cymbal crash; mouth-babble voices (Moss bench pitch, no low growl, 2-note caller chirps); first-run Radio box track name fit.

## Worlds 2 and 3 (Full-Alpha sitting: The Dig & The Highdraft)

- **The Dig (`park_pit`, `park_sinkhole`, Waking):** Cutting Torch 2-burn heavy-plate feel; Sinkhole lava floor (`1.5 s` grace, `4 hull/s` non-lethal) and glazed tube push (`7 m/s²`) plus Sable flyer skip; Waking brawler early stagger (`35–46 s`); Stage 3 hive rare ranged-only camper break (`~1/16` seeds).
- **The Highdraft (`park_islands`, `park_crown`, Mind):** Stage 6 Crown exit gates (`5 m` from `25 m` drop); Mind `"All hands"` crew-log lines, `HIRED` victory stamp, and epitaph voice.
