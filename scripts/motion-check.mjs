#!/usr/bin/env node
import { readFileSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { readGlb } from "./lib/glb-motion.mjs";
import { against } from "./lib/motion-against.mjs";
import * as measure from "./lib/motion-measure.mjs";

const HELP = `Check how a model moves. Reads the .glb alone, without the engine, in seconds.

  node scripts/motion-check.mjs assets/models/pilot_rivet_craft.glb
  node scripts/motion-check.mjs assets/models/pilot_rivet_craft.glb smash unlock
  node scripts/motion-check.mjs assets/models/pilot_rivet_craft.glb --angles
  node scripts/motion-check.mjs assets/models/brindle.glb --against <motion.json of the references>

--against holds the joints of all clips you name to the reference, so name the walk when the reference is a walk. Its move "walk"
is compared with the first clip that walks: speed_m_s, stride_m, cadence_hz (steps a second) and planted_fraction.
A path may be inside sketches/core-loop or anywhere else. Without clip names it checks every clip.
What it finds, each with clip, moment and joint:
  limit     an angle outside scripts/motion-limits.json. Machines and Wardens have hinges there: one axis turns, the others stay
  speed     a joint turns faster than its limit there
  snap      a joint jumps ${measure.SNAP_DEG} degrees or more between two keys and is calm before and after, or is off for one key
  loop      where a loop starts again: a pose stands, the pose jumps, or the speed of a joint breaks.
            A last key equal to the first is right when it lies at the clip's end: the engine shows that moment once
  slip      a foot moves over the ground while it stands on it. Prints how fast the game must move a walk on the spot
  grip      a hand leaves what it holds (grips are written down per clip in the limits file, holds per model: where and when)
  through   a hand or forearm sinks into the body. What is built that way in the rest pose does not count
It only tells, and does not judge: how big the model is and where its lowest point lies, clips or not; the order in which shoulder, elbow and wrist are fastest (loose parts follow).

The angles, in degrees: bend = between this bone and the one before it, 0 is straight, below 0 bends the wrong way.
side = how far it leaves the plane its hinge bends in. turn = away from the rest pose. x y z = the same about one axis of the joint.
  --angles   the smallest and largest of every angle and the top speed of every joint, over all clips and per clip
  --loop     treat the named clips as loops. Else those called loop, idle, move, walk, crawl or scurry
  --json     everything as JSON
  --known    leave out what scripts/motion-known.json lists, unless it is worse than there
Ends with 1 when it found something, 3 when the tool itself failed.

It sees only what is in the file. What code moves, blends or bakes onto a machine shows in the game alone: scripts/clip-look.mjs
draws a clip, attack-film.mjs a machine in play.`;

const LOOPS = /loop$|^idle$|^move$|walk$|^crawl$|^scurry$/;
const WALKS = /walk$|^move$|^run$|^crawl$|^scurry$/;
const read = (file) => JSON.parse(readFileSync(path.join(REPO_ROOT, "scripts", file), "utf8"));

export const TABLE = read("motion-limits.json");

export function check(rig, { model = "", clips = [], loop = false, table = TABLE } = {}) {
  for (const name of clips)
    if (!rig.clips.has(name))
      throw new Error(`no clip '${name}'. It has: ${[...rig.clips.keys()].join(", ")}`);
  const rows = measure.tableFor(rig, table, model);
  measure.checkHolds(rig, rows.holds);
  const box = measure.box(rig);
  const tall = measure.height(rig);
  const out = { model, family: rows.family, tall, box, clips: [] };
  for (const clip of rig.clips.values()) {
    if (clips.length && !clips.includes(clip.name)) continue;
    if (!clip.length) continue;
    const own = rows.clips[clip.name] ?? {};
    const found = measure.angles(rig, clip, rows.joints);
    const loops = loop || (own.loop ?? LOOPS.test(clip.name));
    const seam = loops ? measure.seam(rig, clip) : null;
    const walk = (own.walk ?? WALKS.test(clip.name)) && measure.feet(rig, clip, rows.feet, tall);
    out.clips.push({
      name: clip.name,
      seconds: Number(clip.length.toFixed(3)),
      joints: found.joints.map((j) => ({
        joint: j.joint,
        speed: Math.round(Math.max(0, ...j.steps) / (found.at[1] - found.at[0])),
        ...Object.fromEntries(Object.entries(j.seen).map(([k, v]) => [k, measure.range(j.at, v)])),
      })),
      seam,
      walk: walk || null,
      arms: measure.armOrder(found, rows.arms),
      rests: measure.restsOf(rig, clip, ["hand.L", "hand.R"], tall),
      faults: [
        ...measure.limitFaults(found, own),
        ...measure.snapFaults(found, tall),
        ...(seam ? measure.seamFaults(seam, clip) : []),
        ...measure.feetFaults(walk, tall, own.slip_m),
        ...measure.gripFaults(rig, clip, [
          ...(own.grips ?? []),
          ...measure.holdsOf(rows.holds, clip),
        ]),
        ...measure.throughFaults(rig, clip, rows.through, tall),
      ],
    });
  }
  return out;
}

export const keyOf = (clip, fault) =>
  [clip, fault.kind, fault.joint, fault.how].filter((part) => part !== undefined).join(" ");

const WORSE = 1.1;
const LITTLE = 0.5;

export function withoutKnown(report, known = read("motion-known.json")) {
  const rows = known[report.model] ?? {};
  const seen = new Set();
  for (const clip of report.clips)
    clip.faults = clip.faults.filter((f) => {
      const key = keyOf(clip.name, f);
      seen.add(key);
      if (!(key in rows)) return true;
      if (f.much <= Math.max(rows[key] * WORSE, rows[key] + LITTLE)) return false;
      f.text += `; worse than the ${rows[key]} that motion-known.json lists`;
      return true;
    });
  report.gone = Object.keys(rows).filter((key) => !seen.has(key));
  return report;
}

function angleLines(clips) {
  const all = new Map();
  for (const clip of clips)
    for (const { joint, speed, ...seen } of clip.joints) {
      if (!all.has(joint)) all.set(joint, { speed: { max: 0, clip: "" } });
      const row = all.get(joint);
      if (speed > row.speed.max) row.speed = { max: speed, clip: clip.name };
      for (const [what, r] of Object.entries(seen)) {
        row[what] ??= { min: Infinity, max: -Infinity };
        if (r.min < row[what].min) Object.assign(row[what], { min: r.min, minClip: clip.name });
        if (r.max > row[what].max) Object.assign(row[what], { max: r.max, maxClip: clip.name });
      }
    }
  return [...all].map(([joint, { speed, ...seen }]) => {
    const parts = Object.entries(seen).map(([what, r]) => {
      const where =
        clips.length > 1 && ["bend", "turn"].includes(what) ? ` (${r.minClip}, ${r.maxClip})` : "";
      return `${what} ${r.min}..${r.max}${where}`;
    });
    return `  ${joint}: ${parts.join("  ")}  speed ${speed.max}/s${clips.length > 1 ? ` (${speed.clip})` : ""}`;
  });
}

const s = (n) => `${n.toFixed(2)} s`;

function print(report, withAngles) {
  const count = report.clips.reduce((n, c) => n + c.faults.length, 0);
  console.log(
    `${report.model}: ${report.clips.length} clips, ${count || "no"} finding${count === 1 ? "" : "s"} (limits for: ${report.family})`,
  );
  if (report.box) {
    const [wide, high, deep] = report.box.size.map((n) => n.toFixed(2));
    const low = report.box.lowest;
    const foot =
      Math.abs(low) < 0.005 ? "at" : `${Math.abs(low).toFixed(2)} m ${low < 0 ? "under" : "above"}`;
    console.log(
      ` ${wide} m wide, ${high} m high, ${deep} m deep at rest (the ball is 2 m across); its lowest point is ${foot} its origin`,
    );
  }
  if (withAngles) {
    console.log(" all clips together, in brackets the clips of the smallest and the largest");
    for (const line of angleLines(report.clips)) console.log(line);
  }
  for (const clip of report.clips) {
    const notes = [];
    if (clip.seam) notes.push(`new start ${clip.seam.verdict}`);
    if (clip.walk)
      notes.push(
        `feet go ${clip.walk.speed} m/s: the game must move it as fast (stride ${clip.walk.stride} m, ${clip.walk.cadence} steps/s, planted ${Math.round(100 * clip.walk.planted)} %)`,
      );
    const stiff = clip.arms.filter((a) => !a.follows);
    if (stiff.length)
      notes.push(
        stiff
          .map(({ arm, peaks }) =>
            new Set(peaks).size === 1
              ? `arm ${arm} moves all at once`
              : `arm ${arm} out of order (shoulder ${peaks
                  .map(s)
                  .join(", elbow ")
                  .replace(/, elbow (?=[^e]*$)/, ", wrist ")})`,
          )
          .join(", "),
      );
    if (withAngles)
      for (const r of clip.rests) notes.push(`${r.joint} stands ${s(r.from)} to ${s(r.to)}`);
    if (notes.length || clip.faults.length || withAngles)
      console.log(
        ` ${clip.name} (${clip.seconds} s)${notes.length ? `: ${notes.join("; ")}` : ""}`,
      );
    if (withAngles) for (const line of angleLines([clip])) console.log(`  ${line}`);
    for (const f of clip.faults)
      console.log(
        `   ${f.kind.toUpperCase()} at ${s(f.at)}: ${f.joint ? `${f.joint} ` : ""}${f.text}`,
      );
  }
}

function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      angles: { type: "boolean", default: false },
      against: { type: "string" },
      loop: { type: "boolean", default: false },
      json: { type: "boolean", default: false },
      known: { type: "boolean", default: false },
      help: { type: "boolean" },
    },
  });
  const files = positionals.filter((p) => p.endsWith(".glb"));
  if (values.help || !files.length) {
    console.log(HELP);
    process.exitCode = values.help ? 0 : 3;
    return;
  }
  const clips = positionals.filter((p) => !p.endsWith(".glb"));
  const reports = files.map((file) => {
    const inGame = path.join(REPO_ROOT, "sketches/core-loop", file.replace(/^res:\/\//, ""));
    let rig;
    try {
      rig = readGlb(inGame);
    } catch (err) {
      if (err.code !== "ENOENT") throw err;
      rig = readGlb(file);
    }
    const report = check(rig, { model: path.basename(file, ".glb"), clips, loop: values.loop });
    if (values.against)
      report.against = against(
        rig,
        report,
        JSON.parse(readFileSync(values.against, "utf8")),
        TABLE,
      );
    return values.known ? withoutKnown(report) : report;
  });
  if (values.json) console.log(JSON.stringify(reports, null, 1));
  else
    for (const report of reports) {
      print(report, values.angles);
      for (const row of report.against ?? [])
        console.log(
          ` ${row.ok === null ? "not compared" : row.ok ? "as the reference" : row.sourced ? "OFF" : "off an estimate"}: ${row.text}`,
        );
    }
  const bad = (r) =>
    r.clips.some((c) => c.faults.length) ||
    r.against?.some((row) => row.ok === false && row.sourced);
  process.exitCode = reports.some(bad) ? 1 : 0;
}

if (isMain(import.meta.url))
  try {
    main();
  } catch (err) {
    console.error(err.message);
    process.exitCode = 3;
  }
