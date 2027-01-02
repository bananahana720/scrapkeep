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

const SHADERS = path.join(REPO_ROOT, "sketches/core-loop/assets/shaders");
const number = (text, name) => Number(new RegExp(`const float ${name} = ([\\d.]+);`).exec(text)[1]);

function unread(text, limits) {
  const found = [];
  let guards = 0;
  const lines = text.split("\n");
  lines.forEach((line, i) => {
    const guard = /^\t(?=if )if \((.*world_over_shows\((\w+), (.+)\))\) \{$/.exec(line);
    if (!guard) return;
    const [, whole, under, bound] = guard;
    const body = lines.slice(i + 1, lines.indexOf("\t}", i));
    const blend = body.map((l) => /= world_blend\(\w+, (.+), (.+?)\);$/.exec(l)).find(Boolean);
    let amount = /world_blend\((?:\w+), (?:\w+\(.*?\)|\w+), (.+)\);/.exec(blend[0])[1];
    const own = body.map((l) => new RegExp(`float ${amount} = (.+);`).exec(l)).find(Boolean);
    if (own) amount = own[1];
    guards += 1;
    const js = (words) =>
      words
        .replaceAll(`${under}.ah.a`, "low")
        .replace(/\b[a-z]\w*\.ah\.a\b/g, "high")
        .replace(/\b(?!low|high)[a-z]\w*(?:\.\w+)?/g, "put");
    const blended = new Function("low", "high", "put", `return ${js(amount)}`);
    const most = new Function("low", "put", `return ${js(bound)}`);
    const asked = new RegExp("^\\w+(?:\\.\\w)? > 0\\.0 && ").test(whole);
    for (let low = 0; low <= 1; low += 0.05) {
      const shows = (put) =>
        !(asked && put <= 0) && most(low, put) + (1 - low) * limits.height > limits.under;
      if (shows(0)) found.push(`${guard[0].trim()} lays something where nothing is asked for`);
      for (let put = 0.01; put <= 1; put += 0.03)
        for (let high = 0; high <= 1; high += 0.05)
          if (
            !shows(put) &&
            blended(low, high, put) + (high - low) * limits.height > limits.under + 1e-9
          )
            found.push(`${guard[0].trim()} leaves out something that shows`);
    }
  });
  return { guards, found: [...new Set(found)] };
}

test("a scan is left unread only where its blend would hide it", () => {
  const world = readFileSync(path.join(SHADERS, "world_surface.gdshaderinc"), "utf8");
  const quarry = readFileSync(path.join(SHADERS, "quarry_surface.gdshaderinc"), "utf8");
  const limits = { under: number(world, "BLEND_UNDER"), height: number(world, "BLEND_HEIGHT") };
  assert.ok(
    Math.abs(limits.under + number(world, "BLEND_OVER") - 1) < 1e-9,
    "near and far are swapped freely",
  );
  assert.deepEqual(unread(world, limits), { guards: 7, found: [] });
  assert.deepEqual(unread(quarry, limits), { guards: 4, found: [] });
  assert.equal(unread(world.replace("masks.r > 0.0 && ", ""), limits).found.length, 1);
  assert.equal(
    unread(world.replace("masks.g * (0.38 + 1.16)", "masks.g * 0.38"), limits).found.length,
    1,
  );
  assert.equal(
    unread(quarry.replace("road + 0.41 * (1.0 - dirt.ah.a)", "road"), limits).found.length,
    1,
  );
});
