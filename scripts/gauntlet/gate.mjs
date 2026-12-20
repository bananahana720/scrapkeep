import { createHash } from "node:crypto";
import { readFileSync, readdirSync, statSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const ROOT = path.join(os.homedir(), "scratch", "gauntlet");
const LANES = fileURLToPath(new URL("./lanes.json", import.meta.url));
const sha256 = (bytes) => createHash("sha256").update(bytes).digest("hex");

export function digest(value) {
  return sha256(
    JSON.stringify(value, (_, v) =>
      v && typeof v === "object" && !Array.isArray(v)
        ? Object.fromEntries(
            Object.keys(v)
              .sort()
              .map((key) => [key, v[key]]),
          )
        : v,
    ),
  );
}

const metrics = {
  speed_carve: { speed: 1, turn: 4, carved: 300 },
  smash_scrap: { enemy_struck: 5, enemy_killed: 10, scrap_collected: 1 },
  terrain_travel: { speed: 1, turn: 1 },
  boss_telegraph: {
    boss: 1,
    attack_cued: 100,
    boss_attack_telegraphed: 100,
    boss_phase_changed: 100,
    boss_weak_point_hit: 100,
  },
  crowd_25: { crowd: 1 },
  card_choice: { cards: 1, picked: 100, tree_picked: 100, focus: 10 },
  pilot_motion: { turn: 1, speed: 1, special_used: 100 },
  latch_swing: { line: 1, grapple_fired: 100, harpoon_bit: 100, harpoon_smashed: 100 },
  enemy_pressure: { near: 1, enemy_struck: 30 },
  camp_walk: { speed: 1, visit: 200 },
  title_focus: { focus: 1 },
  reward_choice: {
    run_ended: 50,
    boss_defeated: 100,
    reward_offered: 10,
    reward_chosen: 10,
    part_gained: 5,
    purchase: 5,
    core_gained: 5,
    panel_gained: 1,
    tree_picked: 5,
  },
  synergy_proc: {
    synergy_discovered: 100,
    evolution_fired: 100,
    procs: 30,
    active_fired: 30,
    special_used: 10,
    synergies: 1,
  },
  pilot_combat: { special_used: 10, enemy_struck: 5, shot_fired: 1 },
  site_approach: { station: 1, arrival: 100, event_started: 100, event_progress: 1 },
  station_trade: { station: 1, overtime: 1, arrival: 500, reward_chosen: 500, purchase: 500 },
};

function frameScore(metric, row) {
  if (metric === "crowd_25" && row.crowd < 25) return 0;

  let score = metric === "latch_swing" && row.line ? row.speed : 0;
  for (const [field, weight] of Object.entries(metrics[metric])) {
    const count = row[field] ?? 0;
    if (!Number.isFinite(count) || count < 0) throw new Error(`invalid sample field ${field}`);
    score += count * weight;
  }
  return score;
}

export function loadLanes(file = LANES) {
  const { manifest_sha256, ...manifest } = JSON.parse(readFileSync(file, "utf8"));
  const { lanes } = manifest;
  if (
    manifest.schema_version !== 2 ||
    lanes?.length !== 20 ||
    new Set(lanes.map((l) => l.key)).size !== lanes.length
  )
    throw new Error("expected 20 unique v2 lanes");
  for (const { frozen_sha256, ...lane } of lanes) {
    const { key, seeds, script, highlight_metric } = lane;
    if (
      !/^[a-z0-9_]+$/.test(key) ||
      !Object.hasOwn(metrics, highlight_metric) ||
      !Array.isArray(seeds) ||
      seeds.length < 3 ||
      new Set(seeds).size !== seeds.length ||
      !seeds.every(Number.isSafeInteger)
    )
      throw new Error(`invalid metric, key or seeds for ${key}`);
    const commands = script.split(";").map((s) => s.trim());
    const [mark, sample, end, quit] = commands.slice(-4);
    const frames = Number(sample?.split(" ")[2]);
    if (
      commands[0] !== "seed {seed}" ||
      commands
        .slice(1, -4)
        .some(
          (c) =>
            !/^(?:wait \d+|run 1|pilot [a-z_]+|camp|hud on|pick [123]|stage [a-z]+|boss)$/.test(c),
        ) ||
      mark !== `mark ${key}` ||
      sample !== `highlight ${key} ${frames}` ||
      !Number.isInteger(frames) ||
      frames <= 180 ||
      frames > 3600 ||
      end !== "mark end" ||
      quit !== "quit"
    )
      throw new Error(`unsafe script or invalid highlight window for ${key}`);
    if (digest(lane) !== frozen_sha256) throw new Error(`frozen_sha256 mismatch for ${key}`);
  }
  if (digest(manifest) !== manifest_sha256) throw new Error("manifest_sha256 mismatch");
  return lanes.map((l) => ({ ...l, manifest_sha256 }));
}

export function verifyBarProvenance(laneKey, root = ROOT) {
  const dir = path.join(root, "refs", laneKey);
  const { lane, clips } = JSON.parse(readFileSync(path.join(dir, "bar.json"), "utf8"));
  const packs = readdirSync(dir)
    .filter((d) => /^r\d+$/.test(d))
    .sort((a, b) => Number(a.slice(1)) - Number(b.slice(1)));
  if (lane !== laneKey || !packs.length || !Array.isArray(clips) || clips.length !== packs.length)
    throw new Error(`incomplete bar.json for ${laneKey}`);
  return packs.map((pack, i) => {
    const row = clips.find((c) => c.pack_dir === pack);
    const dest = path.join(dir, pack);
    if (
      pack !== `r${i + 1}` ||
      row?.verified_by_eye !== true ||
      !["game", "source_url", "what_it_shows", "why_bar"].every(
        (k) => typeof row[k] === "string" && row[k].trim(),
      )
    )
      throw new Error(`invalid bar.json provenance for ${dest}`);
    const source = new URL(row.source_url);
    if (
      !["http:", "https:", "file:"].includes(source.protocol) ||
      (source.protocol === "file:" && sha256(readFileSync(source)) !== row.source_sha256)
    )
      throw new Error(`invalid source for ${dest}`);
    for (const [file, hash] of [
      ["strip.png", row.strip_sha256],
      ["clip.mp4", row.clip_sha256],
    ]) {
      const full = path.join(dest, file);
      if (
        !statSync(full).size ||
        ((file === "strip.png" || hash !== undefined) && sha256(readFileSync(full)) !== hash)
      )
        throw new Error(`missing or mismatched ${full}`);
    }
    return dest;
  });
}

export function honestFlags({ profile, hud_visible: hud, god, calm } = {}) {
  if (profile !== "default" || hud !== true || calm !== false || god !== false)
    throw new Error("dishonest or missing runtime flags");
  return { profile, hud, god, calm };
}

export function selectHighlight(lane, runs, frames = 180) {
  if (runs.length !== lane.seeds.length) throw new Error("missing samples");
  const seed_scores = runs.map(({ seed, start, samples, flags, pilot, lane: key }, i) => {
    honestFlags(flags);
    if (
      seed !== lane.seeds[i] ||
      key !== lane.key ||
      !Number.isInteger(start) ||
      start < 0 ||
      samples.length < frames ||
      (key === "pilots_cast" && (!pilot || pilot === "pylon_engineer"))
    )
      throw new Error(`invalid sample for ${key} seed ${seed}`);
    const scores = samples.map((row) => frameScore(lane.highlight_metric, row));
    let best = -Infinity,
      offset = 0,
      score = 0;
    for (let j = 0; j < scores.length; j++) {
      score += scores[j] - (scores[j - frames] ?? 0);
      if (j >= frames - 1 && score > best) {
        best = score;
        offset = j + 1 - frames;
      }
    }
    return {
      seed,
      window_start_frame: start + offset,
      window_end_frame: start + offset + frames,
      highlight_score: +best.toFixed(3),
    };
  });
  const winner = seed_scores.reduce((a, b) => (b.highlight_score > a.highlight_score ? b : a));
  if (!Number.isFinite(winner.highlight_score) || winner.highlight_score <= 0)
    throw new Error(`no ${lane.highlight_metric} highlight in sampled seeds`);
  const { seed: best_seed, ...window } = winner;
  return { best_seed, ...window, seed_scores };
}
