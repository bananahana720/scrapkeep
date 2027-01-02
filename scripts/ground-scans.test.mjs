import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";

const PARK = path.join(REPO_ROOT, "sketches/core-loop/assets/park");
const grounds = readdirSync(PARK)
  .filter((name) => name.endsWith(".gdshaderinc"))
  .map((name) => [name, readFileSync(path.join(PARK, name), "utf8")])
  .filter(([, text]) => /\b(?:world|quarry)_ground\(/.test(text) && /\bworld_rock\(/.test(text));

const BLEND =
  /1\.0 - smoothstep\(([\d.]+), ([\d.]+), (\w+\.y) \+ ([\d.]+) \* \(\w+\.occlusion - \w+\.occlusion\)\)/;

function faults(text) {
  const blend = BLEND.exec(text);
  if (!blend) return ["its blend of soil and rock is not read by this test"];
  const [, rock, soil, flat, uneven] = blend.map((word, i) => (i && i !== 3 ? Number(word) : word));
  const found = [];
  const soilAt = /world_soil_shows\((\w+\.y), ([\d.]+), ([\d.]+)\)/.exec(text);
  const rockAt = /world_rock_shows\((.+?), ([\d.]+), ([\d.]+), \w+\.occlusion\)/.exec(text);
  if (soilAt?.[1] !== flat || Number(soilAt[2]) !== rock || Number(soilAt[3]) !== uneven)
    found.push("soil is left out by other edges than it fades by");
  if (!rockAt?.[1].includes(flat) || Number(rockAt[2]) !== soil || Number(rockAt[3]) !== uneven)
    found.push("rock is left out by other edges than it fades by");
  for (const call of text.matchAll(/^(\t*).*\b(?:world_ground|quarry_ground|world_rock)\(/gm))
    if (call[1] === "") found.push(`computed where it may not show: ${call[0].trim()}`);
  return found;
}

test("a ground computes soil and rock only where they show, by the edges it fades them by", () => {
  assert.ok(grounds.length >= 6, `${grounds.length} grounds`);
  for (const [name, text] of grounds) assert.deepEqual(faults(text), [], name);
});

test("a moved edge and an unguarded scan are found", () => {
  const [, text] = grounds.find(([name]) => name === "track_floor.gdshaderinc");
  assert.equal(faults(text.replace("smoothstep(0.62, 0.82", "smoothstep(0.58, 0.82")).length, 1);
  assert.equal(faults(text.replace("smoothstep(0.62, 0.82", "smoothstep(0.62, 0.9")).length, 1);
  assert.equal(faults(`${text}\nSurface more = world_rock(p, face, 0.6, 0.0);`).length, 1);
});
