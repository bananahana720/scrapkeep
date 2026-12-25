#!/usr/bin/env node
import { readFileSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";

const usage = `Usage: node scripts/run-shape.mjs <folder of run-arc> [more folders]
Tells the shape of whole runs in the parks a player gets: minutes per park and fight, choices, empty stretches,
danger, the wait after a win. Ends with 1 when a run breaks a limit in LIMITS.`;

export const LIMITS = Object.freeze({
  choiceAfterArrivalS: 10,
  emptyS: 45,
  stillS: 15,
  afterWinS: 20,
  lines: 5,
});
const NEWS = new Set([
  "pack_arrived",
  "evolution_fired",
  "synergy_discovered",
  "tree_offered",
  "reward_offered",
  "activity_done",
  "event_started",
  "warden_sighted",
  "warden_engaged",
  "boss_arena_entered",
  "boss_phase_changed",
  "fight_phase_changed",
  "boss_defeated",
  "rescue_completed",
  "radio_take_found",
  "interaction_found",
  "stage_entered",
  "beacon_unsealed",
  "achievement_earned",
  "part_gained",
  "ultimate_started",
  "enemy_spawned",
  "world_fact",
  "launched",
]);
const CHOICES = new Set(["tree_offered", "reward_offered"]);

export function rowsOf(text) {
  return text
    .split("\n")
    .filter(Boolean)
    .flatMap((line) => {
      try {
        return [JSON.parse(line)];
      } catch {
        return [];
      }
    });
}

// One leg is one park with its Warden, or one big boss; a retry of the same leg belongs to it.
export function legsOf(rows) {
  const legs = [];
  let boss = false;
  let stage = null;
  for (const row of rows) {
    if (row.stage !== stage) boss = false;
    stage = row.stage;
    if (row.row === "stage_entered") boss = row.args?.[1] === true;
    if (row.row === "boss_arena_entered") boss = true;
    const id = `${row.stage}${boss ? " boss" : ""}`;
    if (legs.at(-1)?.id !== id)
      legs.push({ id, from: row.t, to: row.t, rows: [] });
    const leg = legs.at(-1);
    leg.to = row.t;
    leg.rows.push(row);
  }
  return legs;
}

function longest(rows, held) {
  let from = null;
  let best = { s: 0, at: 0 };
  for (const row of rows) {
    if (!held(row)) from = null;
    else {
      from ??= row.t;
      if (row.t - from > best.s) best = { s: row.t - from, at: from };
    }
  }
  return best;
}

export function shapeOf(rows) {
  const legs = legsOf(rows).map((leg) => {
    const seconds = leg.rows.filter((r) => r.row === "s");
    const events = leg.rows.filter((r) => r.row !== "s");
    const play = seconds.filter((r) => !r.paused);
    const news = [
      leg.from,
      ...events.filter((r) => NEWS.has(r.row)).map((r) => r.t),
      leg.to,
    ];
    let empty = { s: 0, at: leg.from };
    for (let i = 1; i < news.length; i++)
      if (news[i] - news[i - 1] > empty.s)
        empty = { s: news[i] - news[i - 1], at: news[i - 1] };
    const won = events.findLast(
      (r) => r.row === "beacon_unsealed" || r.row === "boss_defeated",
    );
    const share = (list, test) =>
      list.length ? list.filter(test).length / list.length : 0;
    return {
      id: leg.id,
      from: leg.from,
      s: leg.to - leg.from,
      fightS: seconds.filter((r) => r.fight).length,
      alone: share(play, (r) => !r.near && !r.fight),
      lowest: Math.min(
        1,
        ...seconds.filter((r) => r.max > 0).map((r) => r.hp / r.max),
      ),
      taken: seconds.reduce((sum, r) => sum + (r.taken ?? 0), 0),
      done: events.filter((r) => r.row === "activity_done").length,
      deaths: events.filter((r) => r.row === "player_died").length,
      choices: events
        .filter((r) => CHOICES.has(r.row))
        .map((r) => r.t - leg.from),
      lines: Math.max(0, ...play.map((r) => r.lines ?? 0)),
      empty,
      still: longest(play, (r) => r.top < 1),
      afterWin: won ? leg.to - won.t : 0,
    };
  });
  return { legs, s: legs.reduce((sum, leg) => sum + leg.s, 0) };
}

export function faultsOf(shape, limits = LIMITS) {
  const faults = [];
  shape.legs.forEach((leg) => {
    const say = (at, words) => faults.push({ leg: leg.id, at, words });
    if (leg.empty.s > limits.emptyS)
      say(leg.empty.at, `nothing new for ${leg.empty.s.toFixed(0)} s`);
    if (leg.still.s > limits.stillS)
      say(leg.still.at, `the ball stands for ${leg.still.s.toFixed(0)} s`);
    if (leg.afterWin > limits.afterWinS)
      say(
        leg.from + leg.s - leg.afterWin,
        `${leg.afterWin.toFixed(0)} s between the win and the next place`,
      );
    if (leg.lines > limits.lines)
      say(leg.from, `${leg.lines} lines of words at once`);
  });
  return faults;
}

// The bot takes a choice the moment it is owed and never sees its card, so an early one is a place to look at by hand.
// The first choice of a new run is made before the ball rolls.
export function earlyChoicesOf(shape, limits = LIMITS) {
  return shape.legs.flatMap((leg, i) =>
    leg.choices
      .filter((t) => t < limits.choiceAfterArrivalS && !(i === 0 && t === 0))
      .map((t) => ({
        leg: leg.id,
        at: leg.from + t,
        words: `a choice is owed ${t.toFixed(1)} s after arriving; look when its card opens`,
      })),
  );
}

const clock = (s) =>
  `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;

export function report(name, shape, faults) {
  const out = [`${name}: ${clock(shape.s)} in the run`];
  for (const leg of shape.legs)
    out.push(
      `  ${leg.id.padEnd(7)} ${clock(leg.from).padStart(5)} long ${clock(leg.s)} fight ${clock(leg.fightS)} alone ${Math.round(leg.alone * 100)}% lowest ${Math.round(leg.lowest * 100)}% lost ${Math.round(leg.taken)} jobs ${leg.done} deaths ${leg.deaths} choices at ${leg.choices.map((t) => t.toFixed(0)).join(",") || "-"} empty ${leg.empty.s.toFixed(0)} s after-win ${leg.afterWin.toFixed(0)} s`,
    );
  for (const fault of faults)
    out.push(`  FAULT ${clock(fault.at)} in ${fault.leg}: ${fault.words}`);
  for (const look of earlyChoicesOf(shape))
    out.push(`  LOOK  ${clock(look.at)} in ${look.leg}: ${look.words}`);
  return out.join("\n");
}

function main(folders) {
  if (!folders.length) throw new Error(usage);
  let bad = 0;
  for (const folder of folders) {
    const shape = shapeOf(
      rowsOf(readFileSync(path.join(folder, "arc.ndjson"), "utf8")),
    );
    if (!shape.legs.length) throw new Error(`${folder} holds no rows`);
    const faults = faultsOf(shape);
    bad += faults.length;
    console.log(report(path.basename(folder), shape, faults));
  }
  process.exitCode = bad ? 1 : 0;
}

if (isMain(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 2;
  }
}
