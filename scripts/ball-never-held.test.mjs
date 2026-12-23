import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import test from "node:test";

// Nothing a player meets stops, slows, holds or turns the ball. The door for that is `_catch` and `_pull`
// in counter.gd (to holds.gd). Only machines that no park sends ("world": 0 in the roster) may go through it.

const src = path.resolve(import.meta.dirname, "../sketches/core-loop/src");
const DOOR = new Set(["combat/counter.gd", "combat/holds.gd"]);
const CALL = /(?<!func )(?<![\w.])_(?:catch|pull)\(|\bholds\.(?:catch|pull)\(/;
const OWN = /^(?:static )?func _(?:catch|pull)\(/m;

function sources() {
  const out = {};
  for (const entry of readdirSync(src, { recursive: true })) {
    if (entry.endsWith(".gd"))
      out[entry.split(path.sep).join("/")] = readFileSync(
        path.join(src, entry),
        "utf8",
      );
  }
  return out;
}

// Each roster row with its world and whether it holds.
function rows(files) {
  const out = {};
  for (const file of Object.keys(files).filter((name) =>
    /^combat\/roster\w*\.gd$/.test(name),
  )) {
    for (const [, kind, body] of files[file].matchAll(
      /^\t"(\w+)": (\{"faction"[\s\S]*?\}),?$/gm,
    )) {
      out[kind] = {
        world: Number(/"world": (\d+)/.exec(body)?.[1] ?? -1),
        holds: /"holds": true/.test(body),
      };
    }
  }
  return out;
}

function faults(files) {
  const roster = rows(files);
  const unmet = new Set(
    Object.keys(roster).filter((kind) => roster[kind].world === 0),
  );
  const found = [];
  for (const [file, text] of Object.entries(files)) {
    if (
      DOOR.has(file) ||
      OWN.test(text) ||
      unmet.has(path.basename(file, ".gd"))
    )
      continue;
    text.split("\n").forEach((line, i) => {
      if (CALL.test(line.replace(/#.*/, ""))) found.push(`${file}:${i + 1}`);
    });
  }
  for (const [kind, row] of Object.entries(roster))
    if (row.holds && !unmet.has(kind)) found.push(`roster: ${kind} holds`);
  return found;
}

test("no machine a park sends catches or pulls the ball", () => {
  const files = sources();
  const roster = rows(files);
  assert.ok(Object.keys(roster).length > 30, "the roster was read");
  assert.equal(roster.netcaster.world, 0);
  assert.equal(roster.pit_jaw.world > 0, true);
  assert.deepEqual(faults(files), []);
});

test("a pull or a hold put back into a met machine is found", () => {
  const files = sources();
  files["combat/pit_jaw.gd"] += "\nfunc _x() -> void:\n\t_pull(Vector3.UP)\n";
  files["combat/boom_tender.gd"] +=
    "\nfunc _x() -> void:\n\tif _catch(1.0):\n\t\tpass\n";
  files["combat/roster.gd"] = files["combat/roster.gd"].replace(
    /("mag_trapper": \{[^}]*"holds": )false/,
    "$1true",
  );
  const found = faults(files);
  assert.equal(found.length, 3, found.join(", "));
  assert.match(found.join(" "), /pit_jaw.*boom_tender|boom_tender.*pit_jaw/);
  assert.ok(found.includes("roster: mag_trapper holds"));
});
