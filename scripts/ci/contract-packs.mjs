export const CONTRACT_PACK_IDS = Object.freeze(["C1", "C2", "C3", "C4", "C5", "C6", "C7"]);

const SKETCH_PREFIX = "sketches/core-loop/";
const TOP_LEVEL_TEST_RE = /^tests\/[^/*?[\]]+\.gd$/;

function freezePack(pack) {
  return Object.freeze({
    id: pack.id,
    name: pack.name,
    triggers: Object.freeze([...pack.triggers]),
    tests: Object.freeze([...pack.tests]),
    required: pack.required,
  });
}

export const CONTRACT_PACKS = Object.freeze([
  freezePack({
    id: "C1",
    name: "Park Geometry, Grounding, Collider & Sightline",
    triggers: [
      /^src\/world\/park\//,
      /^src\/world\/(?:activities|catch_net|terrain|park_[^/]+|map_[^/]+|flume_[^/]+|crown_[^/]+|pit_[^/]+|breather_rows)\.gd$/,
      /^src\/core\/(?:park_defs|shape_bounds)\.gd$/,
      /^tools\/park_graph\.gd$/,
      /^assets\/park\//,
      /^assets\/models\/park\//,
      /^tools\/blender\/park\//,
      /^scripts\/(?:lib\/linings|park-bakes|park-places)\.mjs$/,
    ],
    tests: [
      "tests/park_footings_test.gd",
      "tests/park_feature_census_test.gd",
      "tests/park_collider_parity_test.gd",
      "tests/park_regions_test.gd",
      "tests/park_fight_bowl_test.gd",
    ],
    required: true,
  }),
  freezePack({
    id: "C2",
    name: "60/90/120 Hz & Crowd-Cadence Matrix",
    triggers: [
      /^src\/movement\//,
      /^src\/combat\/(?:combat|enemy|enemy_footprint|chaser|spatial_hash|pit_fight|pit_hoist_rig|horde_soa|horde_pool|attack_budget|landing_book|waiting_places|elite_affixes|mag_trapper)\.gd$/,
      /^src\/presentation\/(?:enemy_motion|machine_body|enemy_gait|pilot_antics)\.gd$/,
      /^src\/build\/(?:element_field|shot_bits|run_clock)\.gd$/,
      /^src\/core\/(?:sim_clock|work_tick|challenge_dials|damage_rule)\.gd$/,
      /^src\/world\/director\.gd$/,
      /^native\//,
    ],
    tests: [
      "tests/stepped_cadence_hz_test.gd",
      "tests/work_tick_test.gd",
      "tests/clock_third_tier_test.gd",
      "tests/historical_crowd_properties_test.gd",
      "tests/clock_hz_matrix_contract_test.gd",
    ],
    required: true,
  }),
  freezePack({
    id: "C3",
    name: "UI, HUD, 25-Item Stress, CVD, Reduced-Motion & hide_ui",
    triggers: [
      /^src\/ui\//,
      /^src\/core\/(?:palette|colour_meanings|word_budget|flash_guard|motion_prefs|cosmetics|objectives|event_kinds|line_rows|lore_rows)\.gd$/,
      /^src\/presentation\/(?:presentation|flourish_cues|flourish_player|machine_fx|player_fx|spillway_fx|hero_assets|pilot_antics|enemy_motion)\.gd$/,
      /^tools\/flash_capture\.gd$/,
      /^assets\/ui\//,
      /^design-v3\/ui-audit\//,
    ],
    tests: [
      "tests/colour_cvd_test.gd",
      "tests/ui_text_floor_test.gd",
      "tests/ui_tokens_test.gd",
      "tests/ui_edge_marker_incoming_test.gd",
      "tests/flash_rate_measure_test.gd",
      "tests/ui_stress_and_motion_contract_test.gd",
    ],
    required: true,
  }),
  freezePack({
    id: "C4",
    name: "Save/Continue Corruption Fuzz & Legacy Schema",
    triggers: [
      /^src\/core\/(?:safe_store|profile|run_store|run_state|run_log|run_progress|progress|flow|park_given|codex|scrapbook_store)\.gd$/,
      /^src\/boot\/boot\.gd$/,
      /^src\/ui\/(?:settings_store|ui_profile|pause_menu)\.gd$/,
      /^src\/presentation\/reward_ceremony\.gd$/,
      /^src\/world\/(?:fender_run|trade_pockets)\.gd$/,
      /^src\/build\/(?:shop|fabricators)\.gd$/,
      /^tests\/fixtures\/profile\//,
    ],
    tests: [
      "tests/profile_store_test.gd",
      "tests/run_store_test.gd",
      "tests/historical_save_properties_test.gd",
      "tests/persistence_truncation_test.gd",
      "tests/run_state_reset_contract_test.gd",
    ],
    required: true,
  }),
  freezePack({
    id: "C5",
    name: "Audio Bus, Mix, Warning-Cancel & Test-Silence",
    triggers: [
      /^src\/presentation\/(?:audio|mix_rows|stop_warning|warning_queue|sound_twins|music_[^/]+|sfx_[^/]+|ace_[^/]+|synth|harmony|deck_moves|deck_fx|melody_lease|phase_music|warden_music|foley_audio|weather_audio|special_audio|jolt_layer_audio|experimental_audio_bank|voice_bank|menu_sounds|skill_sounds|tube_sound|works_sound)\.gd$/,
      /^src\/presentation\/world_fx\/world_fx_sound\.gd$/,
      /^src\/core\/(?:deep_beat|stage_beats|ambient_kinds)\.gd$/,
      /^src\/world\/(?:beat_rows|beat_watch)\.gd$/,
      /^assets\/(?:audio|radio)\//,
      /^assets\/music_ace\/.*\.json$/,
    ],
    tests: [
      "tests/audio_now_row_test.gd",
      "tests/audio_music_picks_test.gd",
      "tests/music_rows_test.gd",
      "tests/ambient_sounds_test.gd",
      "tests/audio_bus_silence_contract_test.gd",
    ],
    required: true,
  }),
  freezePack({
    id: "C6",
    name: "--shuffle Multi-Run Reset & Stage-Swap Leak Soak",
    triggers: [
      /^src\/game\.gd$/,
      /^src\/core\/(?:flow|run_state|signal_lifetime|background_loads|layered_textures|context|game_events)\.gd$/,
      /^src\/world\/(?:world|terrain|contraptions)\.gd$/,
      /^src\/world\/park\/park_recipes\.gd$/,
      /^src\/presentation\/(?:bake_warm|first_draws|weapon_rig_fx|hero_assets)\.gd$/,
      /^src\/build\/(?:scrap_field|element_field)\.gd$/,
      /^src\/ui\/tuning_panel\.gd$/,
      /^src\/movement\/tuning\.gd$/,
      /^tools\/test_batch_driver\.gd$/,
    ],
    tests: [
      "tests/tuning_reset_flags_test.gd",
      "tests/teardown_material_test.gd",
      "tests/wall_reset_test.gd",
      "tests/test_batch_reset_test.gd",
      "tests/reset_orphan_contract_test.gd",
    ],
    required: true,
  }),
  freezePack({
    id: "C7",
    name: "Combat, Boss, Telegraph, Momentum & Formal TLA+ Invariants",
    triggers: [
      /^src\/combat\//,
      /^src\/boss\//,
      /^src\/movement\//,
      /^src\/build\//,
      /^src\/core\/(?:beacon|damage_rule)\.gd$/,
      /^src\/presentation\/launch_take\.gd$/,
      /^src\/world\/(?:destructibles|stage_locks|lock_rows|overtime|event_director|contraptions|director|trade_pockets)\.gd$/,
      /^src\/world\/events\//,
      /^formal\//,
    ],
    tests: [
      "tests/damage_rule_test.gd",
      "tests/telegraph_slope_test.gd",
      "tests/warning_bound_containment_test.gd",
      "tests/hazards_hit_everyone_test.gd",
      "tests/reward_once_routes_test.gd",
    ],
    required: true,
  }),
]);

export function normalizeContractPath(file) {
  let normalized = String(file ?? "")
    .trim()
    .replace(/\\/g, "/")
    .replace(/^\.\//, "")
    .replace(/^res:\/\//, "");
  if (normalized.startsWith(SKETCH_PREFIX)) {
    normalized = normalized.slice(SKETCH_PREFIX.length);
  }
  if (normalized.endsWith(".uid")) {
    normalized = normalized.slice(0, -".uid".length);
  }
  return normalized;
}

export function matchContractPacks(changedPaths, packs = CONTRACT_PACKS) {
  const normalized = [];
  const seen = new Set();
  for (const raw of changedPaths ?? []) {
    const file = normalizeContractPath(raw);
    if (!file || seen.has(file)) continue;
    seen.add(file);
    normalized.push(file);
  }
  if (normalized.length === 0) return [];
  const matched = [];
  for (const pack of packs ?? []) {
    const triggers = Array.isArray(pack?.triggers) ? pack.triggers : [];
    const matchedPaths = normalized.filter((file) =>
      triggers.some((pattern) => pattern instanceof RegExp && pattern.test(file)),
    );
    if (matchedPaths.length === 0) continue;
    matched.push({
      id: pack.id,
      name: pack.name,
      required: pack.required === true,
      tests: [...(pack.tests ?? [])],
      matchedPaths,
      pack,
    });
  }
  return matched;
}

export function contractPackTests(changedPaths, packs = CONTRACT_PACKS) {
  const matched = matchContractPacks(changedPaths, packs);
  const tests = new Map();
  for (const entry of matched) {
    const reason = `contract ${entry.id} (${entry.name}): ${entry.matchedPaths[0]}`;
    for (const test of entry.tests) {
      const prior = tests.get(test);
      if (!prior) {
        tests.set(test, {
          required: entry.required,
          packIds: [entry.id],
          reasons: [reason],
        });
      } else {
        prior.required = Boolean(prior.required || entry.required);
        if (!prior.packIds.includes(entry.id)) {
          prior.packIds = [...prior.packIds, entry.id].sort();
        }
        prior.reasons.push(reason);
      }
    }
  }
  return { packs: matched, tests };
}

function normalizeKnownFailingName(entry) {
  const cleaned = normalizeContractPath(entry);
  if (!cleaned) return "";
  if (cleaned.startsWith("tests/") && cleaned.endsWith(".gd")) return cleaned;
  const stem = cleaned.replace(/^tests\//, "").replace(/\.gd$/, "");
  return `tests/${stem}.gd`;
}

export function validateContractPacks(
  packs = CONTRACT_PACKS,
  { existingTests = null, knownFailing = null } = {},
) {
  const errors = [];
  if (!Array.isArray(packs)) {
    return ["CONTRACT_PACKS must be an array"];
  }
  const existingSet =
    existingTests === null
      ? null
      : new Set([...existingTests].map((t) => normalizeContractPath(t)));
  const failingSet =
    knownFailing === null
      ? null
      : new Set([...knownFailing].map((t) => normalizeKnownFailingName(t)).filter(Boolean));
  const seenIds = new Set();
  const expectedIds = new Set(CONTRACT_PACK_IDS);

  for (let i = 0; i < packs.length; i++) {
    const pack = packs[i];
    const label = pack && typeof pack.id === "string" && pack.id ? pack.id : `pack[${i}]`;
    if (!pack || typeof pack !== "object") {
      errors.push(`${label}: must be an object`);
      continue;
    }
    if (typeof pack.id !== "string" || !expectedIds.has(pack.id)) {
      errors.push(
        `${label}: unknown or invalid pack id (expected one of ${CONTRACT_PACK_IDS.join(", ")})`,
      );
    } else if (seenIds.has(pack.id)) {
      errors.push(`${pack.id}: duplicate pack id`);
    } else {
      seenIds.add(pack.id);
    }
    if (typeof pack.name !== "string" || pack.name.trim().length === 0) {
      errors.push(`${label}: name must be a non-empty string`);
    }
    if (pack.required !== true) {
      errors.push(`${label}: required must be true (un-skippable domain contract pack)`);
    }
    if (!Array.isArray(pack.triggers) || pack.triggers.length === 0) {
      errors.push(`${label}: triggers must be a non-empty RegExp array`);
    } else {
      for (let j = 0; j < pack.triggers.length; j++) {
        if (!(pack.triggers[j] instanceof RegExp)) {
          errors.push(`${label}: trigger[${j}] must be a RegExp`);
        }
      }
    }
    if (!Array.isArray(pack.tests) || pack.tests.length === 0) {
      errors.push(`${label}: tests must be a non-empty array`);
    } else {
      const seenTests = new Set();
      for (const test of pack.tests) {
        if (typeof test !== "string" || !TOP_LEVEL_TEST_RE.test(test)) {
          errors.push(
            `${label}: invalid test path "${String(test)}" (expected concrete tests/<name>.gd)`,
          );
          continue;
        }
        if (seenTests.has(test)) {
          errors.push(`${label}: duplicate test "${test}"`);
          continue;
        }
        seenTests.add(test);
        if (existingSet !== null && !existingSet.has(test)) {
          errors.push(`${label}: missing test on disk "${test}"`);
        }
        if (failingSet !== null && failingSet.has(test)) {
          errors.push(`${label}: test "${test}" is quarantined in KNOWN-FAILING.tsv`);
        }
      }
    }
  }

  for (const id of CONTRACT_PACK_IDS) {
    if (!seenIds.has(id)) {
      errors.push(`missing required contract pack ${id}`);
    }
  }

  return errors;
}
