#!/usr/bin/env node
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { formatJson, isMain, parseCliArgs } from "./lib/cli.mjs";

export const USAGE =
  "usage: node scripts/telemetry-report.mjs <folder> [--runs 20] [--out file.md] [--mode play|bot|test|all] [--include-sandbox] [--through-world N] [--show-everything] [--json]";

export const SCHEMA = 1;
const MODES = ["play", "bot", "test", "unknown"];
const MODE_NAMES = {
  play: "Hand play",
  bot: "Bots",
  test: "Test runs",
  unknown: "Runs with no known mode",
};
const KINDS = new Set(
  "run enter clear hit death offer pick skip item stage sandbox end".split(" "),
);
const OUTCOMES = new Set(["won", "lost", "abandoned"]);
const SHIPPED_TABLES = new Set(["park", "beyond"]);
const CORE_MOVES = new Set(["jump", "boost", "dash", "slam", "grapple", "harpoon"]);
const DASH = "-";

export const LIMITS = {
  findings: 6,
  runs: 3,
  attempts: 5,
  hits: 20,
  offers: 5,
  lowTake: 0.1,
  highTake: 0.8,
  chanceFactor: 1.5,
  abilityMinutes: 10,
  abilityGapMinutes: 5,
  clears: 5,
  spread: 2,
  fights: 3,
  low1Fps: 60,
};

const num = (value) => (typeof value === "number" && Number.isFinite(value) ? value : null);
const count = (value) => Math.max(0, num(value) ?? 0);
const text = (value) => (typeof value === "string" ? value : "");
const isObject = (value) =>
  value !== null && typeof value === "object" && Array.isArray(value) === false;
const entriesOf = (value) => (isObject(value) ? Object.entries(value) : []);
const idList = (value) =>
  Array.isArray(value) ? [...new Set(value.map(text).filter((id) => id !== ""))] : [];
const compare = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
const sum = (values) => values.reduce((total, value) => total + value, 0);
const known = (values) => values.filter((value) => value !== null);

export function quantile(values, q) {
  const sorted = known(values).sort((a, b) => a - b);
  if (sorted.length === 0) return null;
  const at = (sorted.length - 1) * q;
  const low = Math.floor(at);
  return sorted[low] + (sorted[Math.ceil(at)] - sorted[low]) * (at - low);
}

function groupBy(items, keyOf) {
  const groups = new Map();
  for (const item of items) {
    const key = JSON.stringify(keyOf(item));
    if (groups.has(key)) groups.get(key).push(item);
    else groups.set(key, [item]);
  }
  return [...groups.values()];
}

export function parseRun(file, body) {
  const log = { file, run: null, rows: [], end: null, broken: 0, unknown: 0, sandbox: false };
  for (const line of body.split("\n")) {
    if (line.trim() === "") continue;
    let row = null;
    try {
      row = JSON.parse(line);
    } catch {
      row = null;
    }
    if (!isObject(row)) {
      log.broken += 1;
      if (/"k"\s*:\s*"sandbox"/.test(line)) log.sandbox = true;
    } else if (!KINDS.has(row.k)) log.unknown += 1;
    else if (row.k === "run") log.run ??= row;
    else {
      if (row.k === "end") log.end = row;
      log.rows.push(row);
    }
  }
  const has = (row) => row?.sandbox === true;
  log.sandbox ||= has(log.run) || log.rows.some((row) => row.k === "sandbox" || has(row));
  log.mode = MODES.includes(log.run?.mode) ? log.run.mode : "unknown";
  log.oddSchema = log.run !== null && log.run.v !== SCHEMA;
  return log;
}

function rowIds(row) {
  switch (row.k) {
    case "enter":
      return [row.map];
    case "hit":
    case "death":
      return [row.src, row.atk, row.by];
    case "offer":
    case "skip":
      return idList(row.ids);
    case "pick":
      return [row.id, ...idList(row.over)];
    case "item":
      return [row.id];
    case "stage":
      return [...entriesOf(row.uses), ...entriesOf(row.slid)].map(([id]) => id);
    default:
      return [];
  }
}

// quirk: the yard, test tables, dev and sandbox runs put late things into "world 1", and a cut line may
// hide that mark, so none of them vouches for a name
function vouches(log) {
  if (log.sandbox || log.broken > 0 || log.run?.dev !== false) return false;
  if (log.rows.some((row) => row.map === "yard")) return false;
  const stages = text(log.run.table);
  if (log.mode === "bot") return SHIPPED_TABLES.has(stages);
  return log.mode === "play" && (stages === "" || SHIPPED_TABLES.has(stages));
}

// quirk: a bot may play a pilot nobody has unlocked, with that pilot's cards and moves, so it vouches only
// for the places and machines of its world
const placeIds = (row) =>
  row.k === "enter" ? [row.map] : row.k === "hit" || row.k === "death" ? [row.by] : [];

export function namer(logs, { throughWorld = 1, showEverything = false } = {}) {
  const safe = new Set();
  for (const log of logs) {
    if (!vouches(log)) continue;
    const early = log.rows.filter(
      (row) => Number.isInteger(row.world) && row.world >= 1 && row.world <= throughWorld,
    );
    const idsOf = log.mode === "play" ? rowIds : placeIds;
    for (const row of early) for (const id of idsOf(row)) safe.add(id);
    if (log.mode === "play" && early.length > 0) safe.add(log.run.pilot);
  }
  const hidden = new Map();
  const name = (value) => {
    const id = text(value);
    if (id === "" || showEverything || safe.has(id)) return id;
    if (!hidden.has(id)) hidden.set(id, `hidden ${hidden.size + 1}`);
    return hidden.get(id);
  };
  return { name, hidden };
}

const blowOf = (row, name) => ({ by: name(row.by), atk: name(row.atk), src: name(row.src) });
const placeOf = (row) => ({ world: num(row.world), stage: num(row.stage) });

function framesOf(value) {
  if (!isObject(value)) return null;
  const { n, p50_ms, p99_ms, low1_fps, worst_ms } = value;
  const frames = {
    n: num(n),
    p50_ms: num(p50_ms),
    p99_ms: num(p99_ms),
    low1_fps: num(low1_fps),
    worst_ms: num(worst_ms),
  };
  return known(Object.values(frames)).length > 1 ? frames : null;
}

function readOffers(rows, name) {
  const offers = [];
  const open = (row, ids) => {
    const offer = { ...placeOf(row), ids, taken: null, closed: false };
    offers.push(offer);
    return offer;
  };
  const same = (offer, ids) =>
    offer.ids.length === ids.length && ids.every((id) => offer.ids.includes(id));
  const waiting = (row, test) =>
    offers.findLast((offer) => !offer.closed && offer.stage === num(row.stage) && test(offer));
  for (const row of rows) {
    if (row.k === "offer") {
      const ids = idList(row.ids).map(name);
      if (ids.length > 0 && !waiting(row, (offer) => same(offer, ids))) open(row, ids);
    } else if (row.k === "pick" && text(row.id) !== "") {
      const taken = name(row.id);
      const ids = [...new Set([taken, ...idList(row.over).map(name)])];
      const offer =
        waiting(row, (each) => same(each, ids)) ??
        waiting(row, (each) => each.ids.includes(taken)) ??
        open(row, ids);
      offer.taken = taken;
      offer.closed = true;
    } else if (row.k === "skip") {
      const ids = idList(row.ids).map(name);
      if (ids.length === 0) continue;
      (waiting(row, (offer) => same(offer, ids)) ?? open(row, ids)).closed = true;
    }
  }
  return offers;
}

function readAttempts(rows, name) {
  const attempts = [];
  const start = (row) => {
    const attempt = {
      ...placeOf(row),
      map: name(row.map),
      clear: null,
      clearSeen: false,
      died: false,
      deathSeen: false,
      end: null,
      uses: [],
      slid: [],
      frames: { all: null, fight: null },
      spikes: [],
    };
    attempts.push(attempt);
    return attempt;
  };
  const current = (row, free) => {
    const last = attempts.at(-1);
    return last !== undefined && last.stage === num(row.stage) && free(last) ? last : start(row);
  };
  for (const row of rows) {
    if (row.k === "enter") start(row);
    else if (row.k === "clear") {
      const attempt = current(row, (last) => !last.clearSeen);
      attempt.clearSeen = true;
      attempt.clear = { s: num(row.s), engage: num(row.engage_s) };
    } else if (row.k === "death") {
      const attempt = current(row, (last) => !last.deathSeen);
      attempt.deathSeen = true;
      attempt.died = true;
    } else if (row.k === "stage") {
      const attempt = current(row, (last) => last.end === null);
      attempt.end = { s: count(row.s) };
      attempt.died ||= row.outcome === "died";
      if (row.outcome === "cleared") attempt.clear ??= { s: num(row.s), engage: null };
      attempt.uses = entriesOf(row.uses).map(([id, uses]) => [name(id), count(uses)]);
      attempt.slid = entriesOf(row.slid).map(([id, slid]) => [name(id), count(slid)]);
      attempt.frames = { all: framesOf(row.frames?.all), fight: framesOf(row.frames?.fight) };
      attempt.spikes = (Array.isArray(row.spikes) ? row.spikes : [])
        .filter((spike) => num(spike?.ms) !== null)
        .map((spike) => ({ s: num(spike.s), ms: spike.ms, alive: num(spike.alive) }));
    }
  }
  return attempts;
}

function digest(log, index, name) {
  const run = log.run ?? {};
  const rows = log.rows;
  const last = rows.findLast((row) => num(row.stage) !== null);
  const outcome =
    log.end === null ? "cut off" : OUTCOMES.has(log.end.outcome) ? log.end.outcome : "other";
  const id = index + 1;
  const mark = (item) => Object.assign(item, { run: id });
  return {
    id,
    file: /^run-(\d{8}T\d{6})-[\w-]+\.jsonl$/.exec(log.file)?.[1] ?? "odd file name",
    mode: log.mode,
    sandbox: log.sandbox,
    build: /^(dev|[0-9a-f]{4,40})$/.test(run.build) ? run.build : "unknown",
    pilot: name(run.pilot) || DASH,
    seed: /^-?\d+$/.test(String(run.seed)) ? String(run.seed) : DASH,
    headless: run.headless === true,
    outcome,
    ...placeOf(last ?? {}),
    seconds: num(log.end?.s) ?? Math.max(0, ...rows.map((row) => count(row.t))),
    dropped: count(log.end?.dropped),
    attempts: readAttempts(rows, name).map(mark),
    hits: rows
      .filter((row) => row.k === "hit")
      .map((row) => mark({ ...blowOf(row, name), lost: count(row.lost) })),
    deaths: rows
      .filter((row) => row.k === "death")
      .map((row) => mark({ ...blowOf(row, name), ...placeOf(row), s: num(row.s) })),
    offers: readOffers(rows, name).map(mark),
    gains: rows.filter((row) => row.k === "item" && text(row.id) !== "").map((row) => name(row.id)),
  };
}

const runsIn = (items) => new Set(items.map((item) => item.run)).size;
const byPlace = (a, b) =>
  (a.world ?? 0) - (b.world ?? 0) || (a.stage ?? 0) - (b.stage ?? 0) || compare(a.map, b.map);
const byBlow = (a, b) => compare(a.by, b.by) || compare(a.atk, b.atk) || compare(a.src, b.src);

function stageRows(attempts) {
  return groupBy(attempts, (each) => [each.world, each.stage, each.map])
    .map((group) => {
      const clears = known(group.map((each) => each.clear));
      const times = clears.map((clear) => clear.s);
      const deaths = group.filter((each) => each.died).length;
      return {
        world: group[0].world,
        stage: group[0].stage,
        map: group[0].map,
        runs: runsIn(group),
        attempts: group.length,
        clears: clears.length,
        median_s: quantile(times, 0.5),
        p25_s: quantile(times, 0.25),
        p75_s: quantile(times, 0.75),
        deaths,
        deaths_per_attempt: deaths / group.length,
        warden_s: quantile(
          clears.map((clear) => clear.engage),
          0.5,
        ),
      };
    })
    .sort(byPlace);
}

function damageRows(runs) {
  const hits = runs.flatMap((run) => run.hits);
  const deaths = runs.flatMap((run) => run.deaths);
  const total = sum(hits.map((hit) => hit.lost));
  const blows = [
    ...hits.map((hit) => ({ ...hit, hit: 1, death: 0 })),
    ...deaths.map((death) => ({ ...death, lost: 0, hit: 0, death: 1 })),
  ];
  return groupBy(blows, (blow) => [blow.by, blow.atk, blow.src])
    .map((group) => {
      const lost = sum(group.map((blow) => blow.lost));
      const landed = sum(group.map((blow) => blow.hit));
      return {
        by: group[0].by,
        atk: group[0].atk,
        src: group[0].src,
        hits: landed,
        lost,
        share: total > 0 ? lost / total : null,
        hits_per_run: landed / runs.length,
        deaths: sum(group.map((blow) => blow.death)),
      };
    })
    .sort((a, b) => b.lost - a.lost || b.hits - a.hits || b.deaths - a.deaths || byBlow(a, b));
}

function tally(pairs) {
  const totals = new Map();
  for (const [id, amount] of pairs) totals.set(id, (totals.get(id) ?? 0) + amount);
  return [...totals]
    .map(([id, total]) => ({ id, count: total }))
    .sort((a, b) => b.count - a.count || compare(a.id, b.id));
}

function deathRows(deaths) {
  return groupBy(deaths, (each) => [each.by, each.atk, each.src, each.world, each.stage])
    .map((group) => {
      const times = known(group.map((each) => each.s));
      const { by, atk, src, world, stage } = group[0];
      return {
        by,
        atk,
        src,
        world,
        stage,
        deaths: group.length,
        median_s: quantile(times, 0.5),
        first_s: quantile(times, 0),
        last_s: quantile(times, 1),
      };
    })
    .sort((a, b) => b.deaths - a.deaths || byPlace(a, b) || byBlow(a, b));
}

function itemRows(runs) {
  const items = new Map();
  const at = (id) => {
    if (!items.has(id)) items.set(id, { shown: [], gained: 0 });
    return items.get(id);
  };
  for (const offer of runs.flatMap((run) => run.offers))
    for (const id of offer.ids) at(id).shown.push(offer);
  for (const id of runs.flatMap((run) => run.gains)) at(id).gained += 1;
  return [...items]
    .map(([id, { shown, gained }]) => {
      const answered = shown.filter((offer) => offer.closed);
      const chances = answered.map((offer) => 1 / offer.ids.length);
      const taken = answered.filter((offer) => offer.taken === id).length;
      const expected = sum(chances);
      const spread = Math.sqrt(sum(chances.map((chance) => chance * (1 - chance))));
      return {
        id,
        runs: runsIn(shown),
        offered: shown.length,
        taken,
        skipped: answered.length - taken,
        unanswered: shown.length - answered.length,
        take_rate: answered.length > 0 ? taken / answered.length : null,
        chance_rate: answered.length > 0 ? expected / answered.length : null,
        surprise: spread > 0 ? Math.abs(taken - expected) / spread : 0,
        gained,
      };
    })
    .sort((a, b) => b.offered - a.offered || b.taken - a.taken || compare(a.id, b.id));
}

function abilityRows(runs) {
  const rows = [];
  for (const crew of groupBy(runs, (run) => run.pilot)) {
    const abilities = new Set(
      crew.flatMap((run) => run.attempts.flatMap((each) => each.uses.map(([id]) => id))),
    );
    for (const id of abilities) {
      const spans = crew
        .map((run) => {
          const ended = run.attempts.filter((each) => each.end !== null);
          const from = CORE_MOVES.has(id)
            ? 0
            : ended.findIndex((each) => each.uses.some(([used]) => used === id));
          return from < 0 ? [] : ended.slice(from);
        })
        .filter((span) => span.length > 0);
      const uses = sum(
        spans.flat().flatMap((each) => each.uses.map(([used, times]) => (used === id ? times : 0))),
      );
      const minutes = sum(spans.flat().map((each) => each.end.s)) / 60;
      rows.push({
        pilot: crew[0].pilot,
        id,
        runs: spans.length,
        uses,
        minutes,
        per_minute: minutes > 0 ? uses / minutes : null,
      });
    }
  }
  return rows.sort(
    (a, b) =>
      compare(a.pilot, b.pilot) || (b.per_minute ?? 0) - (a.per_minute ?? 0) || compare(a.id, b.id),
  );
}

function frameRows(attempts) {
  const rows = [];
  for (const part of ["all", "fight"])
    for (const group of groupBy(
      attempts.filter((each) => each.frames[part] !== null),
      (each) => [each.world, each.stage, each.map],
    )) {
      const read = (key) => group.map((each) => each.frames[part][key]);
      const worst = group.toSorted(
        (a, b) =>
          (a.frames[part].low1_fps ?? Infinity) - (b.frames[part].low1_fps ?? Infinity) ||
          a.run - b.run,
      )[0];
      rows.push({
        world: group[0].world,
        stage: group[0].stage,
        map: group[0].map,
        part,
        runs: runsIn(group),
        attempts: group.length,
        p50_ms: quantile(read("p50_ms"), 0.5),
        p99_ms: quantile(read("p99_ms"), 0.5),
        low1_fps: quantile(read("low1_fps"), 0.5),
        worst: { run: worst.run, ...worst.frames[part] },
      });
    }
  return rows.sort((a, b) => byPlace(a, b) || compare(a.part, b.part));
}

function spikeRows(attempts) {
  return attempts
    .flatMap((each) =>
      each.spikes.map((spike) => ({
        run: each.run,
        world: each.world,
        stage: each.stage,
        map: each.map,
        ...spike,
      })),
    )
    .sort((a, b) => b.ms - a.ms || a.run - b.run || byPlace(a, b) || (a.s ?? 0) - (b.s ?? 0))
    .slice(0, 10);
}

const fixed = (value, digits = 1) => (value === null ? DASH : value.toFixed(digits));
const percent = (value) => (value === null ? DASH : `${(value * 100).toFixed(0)} %`);
const plural = (n, word) => `${n} ${word}${n === 1 ? "" : word === "pass" ? "es" : "s"}`;
const stageName = (row) =>
  `world ${row.world ?? "?"} stage ${row.stage ?? "?"}${row.map ? ` (${row.map})` : ""}`;
const blowName = (row) => {
  const parts = [...new Set([row.by, row.atk, row.src])].filter((part) => part !== "");
  return parts.length > 0 ? parts.join(" / ") : "unnamed source";
};

function rule(name, rows, enough, claims) {
  if (rows.length === 0) return { name, claims: [], short: null };
  const ready = rows.filter(enough);
  return {
    name,
    claims: claims(ready),
    short: ready.length === 0 ? name : null,
  };
}

export function findings(group) {
  const { stages, damage, items, abilities, frames, runs } = group;
  const hits = sum(damage.map((row) => row.hits));
  const hitRuns = group.hit_runs;
  const rules = [
    rule(
      `which stage kills most (needs ${LIMITS.attempts} attempts in ${LIMITS.runs} runs)`,
      stages,
      (row) => row.attempts >= LIMITS.attempts && row.runs >= LIMITS.runs,
      (rows) =>
        rows
          .filter((row) => row.deaths > 0)
          .sort((a, b) => b.deaths_per_attempt - a.deaths_per_attempt || byPlace(a, b))
          .slice(0, 1)
          .map(
            (row) =>
              `Deadliest stage: ${stageName(row)} killed the player in ${row.deaths} of ${row.attempts} attempts (${percent(row.deaths_per_attempt)}; ${plural(row.runs, "run")}).`,
          ),
    ),
    rule(
      `what hurts most (needs ${LIMITS.hits} hits in ${LIMITS.runs} runs)`,
      damage.filter((row) => row.hits > 0),
      () => hits >= LIMITS.hits && hitRuns >= LIMITS.runs,
      (rows) =>
        rows
          .filter((row) => row.share !== null)
          .slice(0, 1)
          .map(
            (row) =>
              `Biggest source of damage: ${blowName(row)} dealt ${percent(row.share)} of all health lost (${fixed(row.lost, 0)} in ${plural(row.hits, "hit")}; ${plural(hits, "hit")} from every source, ${plural(hitRuns, "run")}).`,
          ),
    ),
    rule(
      `fight frame rate (needs ${LIMITS.fights} attempts with frame data)`,
      frames.filter((row) => row.part === "fight" && row.low1_fps !== null),
      (row) => row.attempts >= LIMITS.fights,
      (rows) =>
        rows
          .filter((row) => row.low1_fps < LIMITS.low1Fps)
          .sort((a, b) => a.low1_fps - b.low1_fps || byPlace(a, b))
          .map(
            (row) =>
              `Slow fights: ${stageName(row)} has a 1 % low of ${fixed(row.low1_fps, 0)} fps in fights (median of ${row.attempts} attempts; worst ${fixed(row.worst.low1_fps, 0)} fps in run ${row.worst.run}).`,
          ),
    ),
    rule(
      `item choices (needs ${LIMITS.offers} answered offers of one item in ${LIMITS.runs} runs)`,
      items.filter((row) => row.offered > 0),
      (row) => row.taken + row.skipped >= LIMITS.offers && row.runs >= LIMITS.runs,
      (rows) =>
        rows
          .filter(
            (row) =>
              (row.take_rate < LIMITS.lowTake &&
                row.take_rate * LIMITS.chanceFactor < row.chance_rate) ||
              (row.take_rate > LIMITS.highTake &&
                row.take_rate > row.chance_rate * LIMITS.chanceFactor),
          )
          .sort((a, b) => b.surprise - a.surprise || compare(a.id, b.id))
          .map(
            (row) =>
              `${row.take_rate < LIMITS.lowTake ? "Rarely taken" : "Nearly always taken"}: ${row.id} was taken ${row.taken} of ${row.taken + row.skipped} times it was offered (${percent(row.take_rate)}; ${percent(row.chance_rate)} expected by chance from the cards shown; ${plural(row.runs, "run")}).`,
          ),
    ),
    rule(
      `ability use (needs ${LIMITS.abilityMinutes} minutes in ${LIMITS.runs} runs)`,
      abilities,
      (row) => row.minutes >= LIMITS.abilityMinutes && row.runs >= LIMITS.runs,
      (rows) =>
        rows
          .filter((row) => row.per_minute * LIMITS.abilityGapMinutes < 1)
          .sort((a, b) => a.per_minute - b.per_minute || compare(a.id, b.id))
          .map(
            (row) =>
              `Hardly used: ${row.pilot} used ${row.id} ${plural(row.uses, "time")} in ${fixed(row.minutes, 0)} minutes (${plural(row.runs, "run")}).`,
          ),
    ),
    rule(
      `clear time spread (needs ${LIMITS.clears} clears of one stage in ${LIMITS.runs} runs)`,
      stages.filter((row) => row.clears > 0),
      (row) => row.clears >= LIMITS.clears && row.runs >= LIMITS.runs && row.p25_s > 0,
      (rows) =>
        rows
          .filter((row) => row.p75_s / row.p25_s >= LIMITS.spread)
          .sort((a, b) => b.p75_s / b.p25_s - a.p75_s / a.p25_s || byPlace(a, b))
          .map(
            (row) =>
              `Uneven clear times: ${stageName(row)} takes ${fixed(row.p25_s, 0)} s to ${fixed(row.p75_s, 0)} s for the middle half of ${row.clears} clears (median ${fixed(row.median_s, 0)} s).`,
          ),
    ),
  ];
  const ranked = rules
    .flatMap(({ claims }, order) => claims.map((line, rank) => ({ line, rank, order })))
    .sort((a, b) => a.rank - b.rank || a.order - b.order)
    .map(({ line }) => line);
  const short = rules
    .filter((each) => each.short !== null)
    .map((each) => `Too few runs to say: ${each.short}; ${plural(runs.length, "run")} read.`);
  return [...ranked.slice(0, LIMITS.findings - short.length), ...short];
}

function summariseGroup(mode, runs) {
  const attempts = runs.flatMap((run) => run.attempts);
  const group = {
    mode,
    title: MODE_NAMES[mode],
    runs: runs.map(({ attempts: _a, hits: _h, deaths: _d, offers: _o, gains: _g, ...run }) => run),
    outcomes: tally(runs.map((run) => [run.outcome, 1])),
    builds: tally(runs.map((run) => [run.build, 1])),
    hit_runs: runs.filter((run) => run.hits.length > 0).length,
    stages: stageRows(attempts),
    damage: damageRows(runs),
    slid: tally(attempts.flatMap((each) => each.slid)),
    deaths: deathRows(runs.flatMap((run) => run.deaths)),
    items: itemRows(runs),
    abilities: abilityRows(runs),
    frames: frameRows(attempts),
    spikes: spikeRows(attempts),
  };
  return { ...group, findings: findings(group) };
}

export function buildReport(logs, options = {}) {
  const {
    runs = 20,
    mode = "all",
    includeSandbox = false,
    throughWorld = 1,
    showEverything = false,
  } = options;
  const ordered = logs.toSorted((a, b) => compare(b.file, a.file));
  const wanted = ordered.filter((log) => mode === "all" || log.mode === mode);
  const clean = wanted.filter((log) => includeSandbox || !log.sandbox);
  const chosen = clean.slice(0, runs);
  const { name, hidden } = namer(logs, { throughWorld, showEverything });
  const digests = chosen.map((log, index) => digest(log, index, name));
  return {
    schema: SCHEMA,
    warning: showEverything
      ? "This report shows every name, including parks, enemies and items from worlds the player may not have reached."
      : null,
    through_world: throughWorld,
    hidden_names: hidden.size,
    log: {
      files: logs.length,
      used: chosen.length,
      other_mode: logs.length - wanted.length,
      sandbox_left_out: wanted.length - clean.length,
      sandbox_included: chosen.filter((log) => log.sandbox).length,
      older: clean.length - chosen.length,
      no_run_row: chosen.filter((log) => log.run === null).length,
      cut_off: chosen.filter((log) => log.end === null).length,
      broken_lines: sum(chosen.map((log) => log.broken)),
      unknown_rows: sum(chosen.map((log) => log.unknown)),
      unknown_schema: chosen.filter((log) => log.oddSchema).length,
      dropped_rows: sum(digests.map((run) => run.dropped)),
    },
    groups: MODES.map((each) => [each, digests.filter((run) => run.mode === each)])
      .filter(([, group]) => group.length > 0)
      .map(([each, group]) => summariseGroup(each, group)),
    limits: LIMITS,
  };
}

const cell = (value) =>
  String(value === "" || value === null ? DASH : value)
    // oxlint-disable-next-line no-control-regex
    .replace(/[\u0000-\u001f]+/g, " ")
    .replace(/[\\|`*<>[\]]/g, "\\$&");

function table(heads, rows, empty) {
  if (rows.length === 0) return [empty, ""];
  const line = (cells) => `| ${cells.join(" | ")} |`;
  return [line(heads), line(heads.map(() => "---")), ...rows.map((row) => line(row.map(cell))), ""];
}

function limitRows() {
  return [
    [
      "Deadliest stage",
      `${LIMITS.attempts} attempts, ${LIMITS.runs} runs`,
      "most deaths per attempt",
    ],
    [
      "Biggest source of damage",
      `${LIMITS.hits} hits, ${LIMITS.runs} runs`,
      "largest share of health lost",
    ],
    [
      "Slow fights",
      `${LIMITS.fights} attempts with frame data`,
      `median 1 % low under ${LIMITS.low1Fps} fps`,
    ],
    [
      "Rarely / nearly always taken",
      `${LIMITS.offers} answered offers, ${LIMITS.runs} runs`,
      `take rate under ${percent(LIMITS.lowTake)} or over ${percent(LIMITS.highTake)}, and at least ${LIMITS.chanceFactor} times away from chance`,
    ],
    [
      "Hardly used",
      `${LIMITS.abilityMinutes} minutes, ${LIMITS.runs} runs`,
      `less than once per ${LIMITS.abilityGapMinutes} minutes`,
    ],
    [
      "Uneven clear times",
      `${LIMITS.clears} clears, ${LIMITS.runs} runs`,
      `75th percentile at least ${LIMITS.spread} times the 25th`,
    ],
  ];
}

function renderGroup(group) {
  const place = (row) => [row.world, row.stage, row.map];
  const { runs, builds } = group;
  const out = [`## ${group.title}`, "", "### Runs", ""];
  out.push(
    `${plural(runs.length, "run")}: ${group.outcomes.map((row) => `${row.count} ${row.id}`).join(", ")}.`,
    `Builds: ${builds.map((row) => `${row.id} (${row.count})`).join(", ")}.`,
  );
  if (builds.length > 1)
    out.push(
      `**Warning: ${builds.length} different builds are mixed here. A difference between runs may come from the build.**`,
    );
  out.push(
    "",
    ...table(
      ["Run", "File", "Build", "Pilot", "Seed", "Outcome", "World", "Stage", "Minutes"],
      runs.map((run) => [
        run.sandbox ? `${run.id} (sandbox)` : run.id,
        run.file,
        run.build,
        run.pilot,
        run.seed,
        run.outcome,
        run.world,
        run.stage,
        fixed(run.seconds / 60),
      ]),
      "No runs.",
    ),
    "### Stage clear times",
    "",
    ...table(
      "World,Stage,Map,Attempts,Clears,Median s,p25-p75 s,Deaths,Median s to the Warden".split(","),
      group.stages.map((row) => [
        ...place(row),
        row.attempts,
        row.clears,
        fixed(row.median_s),
        row.clears > 0 ? `${fixed(row.p25_s)}-${fixed(row.p75_s)}` : DASH,
        row.deaths,
        fixed(row.warden_s),
      ]),
      "No stage was entered.",
    ),
    "Clear times and time to the Warden come from cleared attempts only.",
    "",
    "### Damage taken by enemy and attack",
    "",
    ...table(
      "Enemy,Attack,Source,Hits,Health lost,Share,Hits per run,Deaths caused".split(","),
      group.damage.map((row) => [
        row.by,
        row.atk,
        row.src,
        row.hits,
        fixed(row.lost),
        percent(row.share),
        fixed(row.hits_per_run),
        row.deaths,
      ]),
      "No hits recorded.",
    ),
    "Blows that slid off (cost nothing, not counted above):",
    "",
    ...table(
      ["Source", "Slid off"],
      group.slid.map((row) => [row.id, row.count]),
      "None recorded.",
    ),
    "### Death causes",
    "",
    ...table(
      "Enemy,Attack,Source,World,Stage,Deaths,Median s into stage,Earliest-latest s".split(","),
      group.deaths.map((row) => [
        row.by,
        row.atk,
        row.src,
        row.world,
        row.stage,
        row.deaths,
        fixed(row.median_s),
        row.first_s === null ? DASH : `${fixed(row.first_s)}-${fixed(row.last_s)}`,
      ]),
      "No deaths recorded.",
    ),
    "### Items",
    "",
    ...table(
      "Item,Offered,Taken,Skipped,No answer,Take rate,By chance,Gained by any route".split(","),
      group.items.map((row) => [
        row.id,
        row.offered,
        row.taken,
        row.skipped,
        row.unanswered,
        percent(row.take_rate),
        percent(row.chance_rate),
        row.gained,
      ]),
      "No items offered or gained.",
    ),
    "Skipped: another card was taken, or the offer closed with nothing taken. No answer: the log ended with the offer open; not in the rates. By chance: the rate if each offer's cards were equally likely and one was always taken.",
    "",
    "### Abilities",
    "",
    ...table(
      "Pilot,Ability,Runs,Uses,Minutes,Uses per minute".split(","),
      group.abilities.map((row) => [
        row.pilot,
        row.id,
        row.runs,
        row.uses,
        fixed(row.minutes),
        fixed(row.per_minute, 2),
      ]),
      "No ability use recorded.",
    ),
    "Built-in moves count every finished stage. Other abilities count from the first stage they were used in, so one that was carried and never used does not show here.",
    "",
    "### Frame time",
    "",
    ...table(
      "World,Stage,Map,Part,Attempts,Median ms,p99 ms,1 % low fps,Worst attempt: 1 % low fps,Worst attempt: slowest ms,Worst attempt: run".split(
        ",",
      ),
      group.frames.map((row) => [
        ...place(row),
        row.part === "all" ? "whole stage" : "fights",
        row.attempts,
        fixed(row.p50_ms),
        fixed(row.p99_ms),
        fixed(row.low1_fps, 0),
        fixed(row.worst.low1_fps, 0),
        fixed(row.worst.worst_ms),
        row.worst.run,
      ]),
      "No frame data (headless runs and short stages have none).",
    ),
    "Median ms, p99 ms and 1 % low are the median of runs (one value per stage attempt), not one figure over all frames.",
    "",
    "Worst spikes in fights:",
    "",
    ...table(
      "Run,World,Stage,Map,At s,ms,Machines alive".split(","),
      group.spikes.map((row) => [row.run, ...place(row), fixed(row.s), fixed(row.ms), row.alive]),
      "None recorded.",
    ),
  );
  return out;
}

export function renderMarkdown(report) {
  const { log, groups } = report;
  const out = ["# Playtest telemetry report", ""];
  if (report.warning !== null) out.push(`**WARNING, SPOILERS: ${report.warning}**`, "");
  out.push("## What to look at first", "");
  if (groups.length === 0) out.push("No runs to report on.", "");
  for (const group of groups) {
    out.push(`**${group.title}** (${plural(group.runs.length, "run")})`, "");
    if (group.findings.length === 0) out.push("Nothing crossed a threshold.");
    out.push(...group.findings.map((line, index) => `${index + 1}. ${cell(line)}`), "");
  }
  if (report.hidden_names > 0)
    out.push(
      `${plural(report.hidden_names, "name")} not seen in clean hand play of the shipped stages up to world ${report.through_world} ${report.hidden_names === 1 ? "is" : "are"} shown as "hidden 1", "hidden 2" and so on. To show more, pass \`--through-world N\` for the furthest world the player has reached, or \`--show-everything\`.`,
      "",
    );
  out.push(
    "## What was read",
    "",
    `- ${plural(log.files, "log file")} in the folder, ${log.used} used.`,
    `- Left out: ${plural(log.sandbox_left_out, "sandbox run")}, ${log.other_mode} of another mode, ${log.older} older than the newest ${log.used}.`,
    `- Cut-off runs (no end row: a crash or a kill): ${log.cut_off}.`,
    `- Tolerated: ${plural(log.broken_lines, "broken line")}, ${plural(log.unknown_rows, "row")} of an unknown kind, ${plural(log.unknown_schema, "file")} with an unknown schema version, ${plural(log.no_run_row, "file")} without a run row, ${plural(log.dropped_rows, "row")} dropped at the size cap.`,
  );
  if (log.sandbox_included > 0)
    out.push(`- **${plural(log.sandbox_included, "sandbox run")} included in the numbers below.**`);
  out.push("", ...groups.flatMap(renderGroup), "## Thresholds", "");
  out.push(...table(["Line", "Needs at least", "Said when"], limitRows(), ""));
  return `${out.join("\n").trimEnd()}\n`;
}

export function readFolder(folder) {
  return readdirSync(folder)
    .filter((file) => /^run-.*\.jsonl$/.test(file) && statSync(path.join(folder, file)).isFile())
    .sort()
    .map((file) => parseRun(file, readFileSync(path.join(folder, file), "utf8")));
}

function whole(value, name, fallback, least) {
  if (value === undefined) return fallback;
  if (!/^\d+$/.test(value) || Number(value) < least)
    throw new Error(`--${name} needs a whole number of ${least} or more`);
  return Number(value);
}

export function parseArgs(argv) {
  const { values, positionals } = parseCliArgs(argv, {
    flags: ["include-sandbox", "show-everything", "json"],
    values: ["runs", "out", "mode", "through-world"],
    allowPositionals: true,
  });
  if (positionals.length !== 1) throw new Error("name exactly one telemetry folder");
  const mode = values.mode ?? "all";
  if (!["play", "bot", "test", "all"].includes(mode))
    throw new Error("--mode is play, bot, test or all");
  if (values.out?.endsWith(".jsonl")) throw new Error("--out must not name a .jsonl log");
  return {
    folder: positionals[0],
    out: values.out ?? null,
    json: values.json,
    mode,
    runs: whole(values.runs, "runs", 20, 1),
    throughWorld: whole(values["through-world"], "through-world", 1, 0),
    includeSandbox: values["include-sandbox"],
    showEverything: values["show-everything"],
  };
}

function main(argv) {
  let options = null;
  try {
    options = parseArgs(argv);
    if (!existsSync(options.folder) || !statSync(options.folder).isDirectory())
      throw new Error("the telemetry folder does not exist");
  } catch (error) {
    console.error(`${error.message}\n${USAGE}`);
    return 2;
  }
  const report = buildReport(readFolder(options.folder), options);
  const body = options.json ? formatJson(report) : renderMarkdown(report);
  if (options.out === null) process.stdout.write(body);
  else writeFileSync(options.out, body);
  return 0;
}

if (isMain(import.meta.url)) process.exitCode = main(process.argv.slice(2));
