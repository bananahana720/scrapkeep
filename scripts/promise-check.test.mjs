import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  applyPromiseBaseline,
  checkPromises,
  indexGdSource,
  runPromiseCheck,
} from "./promise-check.mjs";

function makeTempSketch(files) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "promise-check-"));
  for (const [rel, content] of Object.entries(files)) {
    const abs = path.join(dir, rel);
    mkdirSync(path.dirname(abs), { recursive: true });
    writeFileSync(abs, typeof content === "string" ? content : JSON.stringify(content, null, 2));
  }
  return dir;
}

function basePark(overrides = {}) {
  return {
    schema: "scrapkeep-park/1",
    map: "park_demo",
    size_m: 1000,
    play_rect: [-500, -500, 1000, 1000],
    spawn: { at: [0, 0], heading_deg: 0 },
    landmark: { id: "demo_dam", beacon: [0, 100], reach_m: 50 },
    waymarks: [],
    routes: [],
    park_rows: [],
    home_rows: [],
    event_rows: [],
    contraption_rows: [],
    weather_rows: [{ id: "clear_day", kind: "clear", sky: "clear" }],
    activity_rows: [],
    destructible_rows: [],
    ...overrides,
  };
}

test("the repo matches the baseline: nothing new is dead and every baselined promise is still found", () => {
  const clean = runPromiseCheck();
  assert.equal(clean.active.length, 0, `unexpected new findings: ${JSON.stringify(clean.active)}`);
  assert.equal(clean.stale.length, 0, `unexpected stale entries: ${JSON.stringify(clean.stale)}`);
  assert.ok(clean.baselineCount > 0);
});

test("planted fault: a key whose name is read on a different table still fails", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [{ id: "clear_day", kind: "clear", sky: "clear", charge: 10 }],
    }),
    "src/world/events/weather.gd":
      'extends RefCounted\nfunc _ready():\n\tvar _w := "weather_rows"\n\tprint(look({"sky":"clear"}))\nfunc look(row):\n\treturn row.sky\n',
    "src/world/contraptions.gd":
      'extends Node\nfunc _ready():\n\tvar _c := "contraption_rows"\n\tprint(step_pad({"charge": 5}))\nfunc step_pad(spec):\n\treturn spec.charge\n',
  });
  try {
    const res = checkPromises(dir);
    const hit = res.findings.find((f) => f.id === "park:weather_rows[].charge");
    assert.ok(
      hit,
      `expected weather_rows[].charge to fail despite contraptions.gd reading charge, got: ${JSON.stringify(res.findings)}`,
    );
    assert.equal(hit.kind, "unread-key");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("planted fault: a new key nobody reads fails as unread-key", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [{ id: "clear_day", kind: "clear", sky: "clear", mystery_wind: 42 }],
    }),
    "src/world/events/weather.gd":
      "extends RefCounted\nfunc _ready():\n\tpass\nfunc look(row):\n\treturn row.sky\nfunc entry():\n\treturn look({})\n",
    "src/game.gd":
      'extends Node\nconst W = preload("res://src/world/events/weather.gd")\nfunc _ready():\n\tW.new().entry()\n',
  });
  try {
    const res = checkPromises(dir);
    const hit = res.findings.find((f) => f.id === "park:weather_rows[].mystery_wind");
    assert.ok(hit, `expected unread-key for mystery_wind, got: ${JSON.stringify(res.findings)}`);
    assert.equal(hit.kind, "unread-key");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("planted fault: removing a real key's only reader fails as unread-key", () => {
  const withReader = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [{ id: "clear_day", kind: "clear", sky: "clear" }],
    }),
    "src/world/events/weather.gd":
      'extends RefCounted\nfunc _ready():\n\tvar _w := "weather_rows"\n\tprint(look({"sky": "clear"}))\nfunc look(row):\n\treturn row["sky"]\n',
  });
  const withoutReader = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [{ id: "clear_day", kind: "clear", sky: "clear" }],
    }),
    "src/world/events/weather.gd":
      'extends RefCounted\nfunc _ready():\n\tvar _w := "weather_rows"\n\tprint(look({}))\nfunc look(_row):\n\treturn "fixed"\n',
  });
  try {
    const before = checkPromises(withReader);
    assert.equal(
      before.findings.some((f) => f.id === "park:weather_rows[].sky"),
      false,
      `sky should be alive with reader, got: ${JSON.stringify(before.findings)}`,
    );
    const after = checkPromises(withoutReader);
    const hit = after.findings.find((f) => f.id === "park:weather_rows[].sky");
    assert.ok(
      hit,
      `sky should fail once its reader is removed, got: ${JSON.stringify(after.findings)}`,
    );
    assert.equal(hit.kind, "unread-key");
  } finally {
    rmSync(withReader, { recursive: true, force: true });
    rmSync(withoutReader, { recursive: true, force: true });
  }
});

const DEAD_PROPS = [
  {
    row: { id: "empty_valve", kind: "valve", at: [10, 20], vent: null },
    alive: { cache: { at: [12, 24] } },
    kind: "no-payoff",
  },
  {
    row: { id: "bare_wall", kind: "cracked_wall", at: [10, 20] },
    alive: { cache: { at: [12, 24] } },
    kind: "no-payoff",
  },
  { row: { id: "bare_strip", kind: "glaze" }, alive: { sheen: "sluice" }, kind: "invisible" },
  { row: { id: "blind_launcher", kind: "launcher" }, alive: { target: [0, 9] }, kind: "no-payoff" },
  {
    row: { id: "loose_cable", kind: "cable", from: [1, 1], to: [1, 1] },
    alive: { to: [9, 9] },
    kind: "no-payoff",
  },
  { row: { id: "flat_lift", kind: "lift", rise: 0 }, alive: { rise: 6 }, kind: "no-payoff" },
];

function deadPropIds(row) {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({ contraption_rows: [row] }),
    "src/world/contraptions.gd":
      'extends Node\nfunc _ready():\n\tvar _c := "contraption_rows"\n\tprint(_c)\n',
  });
  try {
    const id = `interactive:${row.kind}:park_demo:${row.id}`;
    return checkPromises(dir).findings.filter((f) => f.id === id);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

for (const { row, alive, kind } of DEAD_PROPS) {
  test(`planted fault: a ${row.kind} that gives the player nothing fails as ${kind}`, () => {
    const hits = deadPropIds(row);
    assert.equal(hits.length, 1);
    assert.equal(hits[0].kind, kind);
    assert.deepEqual(deadPropIds({ ...row, ...alive }), []);
  });
}

test("planted fault: an event whose effect nothing plays fails as no-payoff", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      event_rows: [{ id: "quiet_event", kind: "demo", effect: { nobody_plays_this: true } }],
    }),
    "src/world/events/events.gd":
      'extends Node\nfunc _ready():\n\tvar _e := "event_rows"\n\tprint(_e)\n',
  });
  try {
    const hit = checkPromises(dir).findings.find(
      (f) => f.id === "interactive:event:park_demo:quiet_event",
    );
    assert.equal(hit?.kind, "no-payoff");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("planted fault: a reader inside a function nobody calls fails as dead-func", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [{ id: "clear_day", kind: "clear", ghost_gust: 12 }],
    }),
    "src/world/events/weather.gd":
      'extends RefCounted\nfunc _ready():\n\tvar _w := "weather_rows"\n\tprint(_w)\nfunc never_called_reader(row):\n\treturn row["ghost_gust"]\n',
  });
  try {
    const res = checkPromises(dir);
    const hit = res.findings.find((f) => f.id === "park:weather_rows[].ghost_gust");
    assert.ok(hit, `expected dead-func for ghost_gust, got: ${JSON.stringify(res.findings)}`);
    assert.equal(hit.kind, "dead-func");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("baseline ratchet fails when a baselined promise comes alive", () => {
  const applied = applyPromiseBaseline(
    [],
    [
      {
        id: "park:weather_rows[].handling",
        kind: "unread-key",
        path: "park_*.json",
        key: "weather_rows[].handling",
      },
    ],
  );
  assert.equal(applied.stale.length, 1);
  assert.equal(applied.stale[0].kind, "stale-baseline");
});

test("a park file that is a list is reported and does not stop the check", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": [{ stamp: 1 }],
    "src/world/a.gd": "extends Node\nfunc _ready():\n\tprint(self.stamp)\n",
  });
  try {
    assert.ok(checkPromises(dir).findings.some((item) => item.key === "[].stamp"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a park key that starts with a line break is looked for on past the line it was found on", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": { "\nab": [{ stamp: 1 }] },
    "src/world/a.gd": "extends Node\nab = 1\nfunc _ready():\n\tprint(self.stamp)\n",
  });
  try {
    assert.ok(Array.isArray(checkPromises(dir).findings));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("deadFuncs worklist preserves mutually recursive cycles while killing acyclic chains and self-only recursion", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [
        { id: "clear_day", kind: "clear", sky: "clear", cycle_key: 1, chain_key: 2, self_key: 3 },
      ],
    }),
    "src/world/events/weather.gd": [
      "extends RefCounted",
      "func _ready():",
      '\tvar _w := "weather_rows"',
      "\tprint(_w)",
      "func cycle_a(row):",
      "\tcycle_b(row)",
      '\treturn row["cycle_key"]',
      "func cycle_b(row):",
      "\tcycle_a(row)",
      "func dead_into_cycle(row):",
      "\tcycle_a(row)",
      "func dead_root(row):",
      "\tdead_mid(row)",
      "func dead_mid(row):",
      "\treturn dead_leaf(row)",
      "func dead_leaf(row):",
      '\treturn row["chain_key"]',
      "func only_self(row):",
      "\tonly_self(row)",
      '\treturn row["self_key"]',
      "",
    ].join("\n"),
  });
  try {
    const idx = indexGdSource(dir);
    assert.equal(idx.deadFuncs.has("cycle_a"), false, "cycle_a must remain alive");
    assert.equal(idx.deadFuncs.has("cycle_b"), false, "cycle_b must remain alive");
    assert.equal(idx.deadFuncs.has("dead_into_cycle"), true, "caller outside cycle dies");
    assert.equal(idx.deadFuncs.has("dead_root"), true, "dead_root must die");
    assert.equal(idx.deadFuncs.has("dead_mid"), true, "dead_mid must die");
    assert.equal(idx.deadFuncs.has("dead_leaf"), true, "dead_leaf must die");
    assert.equal(idx.deadFuncs.has("only_self"), true, "self-only recursion must die");

    const res = checkPromises(dir);
    assert.equal(
      res.findings.some((f) => f.id === "park:weather_rows[].cycle_key"),
      false,
      "key read inside mutually recursive cycle must stay alive",
    );
    assert.equal(
      res.findings.find((f) => f.id === "park:weather_rows[].chain_key")?.kind,
      "dead-func",
    );
    assert.equal(
      res.findings.find((f) => f.id === "park:weather_rows[].self_key")?.kind,
      "dead-func",
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("indexGdSource keeps full readIndex when wantedKeys is omitted and filters accurately when supplied", () => {
  const dir = makeTempSketch({
    "src/world/events/weather.gd": [
      "extends RefCounted",
      "func _ready():",
      "\tvar x = self.row.sky",
      "\tvar y = weather.current",
      "\tvar z = other.unwanted_prop",
      "\tprint(x, y, z)",
      "",
    ].join("\n"),
  });
  try {
    const full = indexGdSource(dir);
    assert.equal(full.readIndex.has("sky"), true);
    assert.equal(full.readIndex.has("row.sky"), true);
    assert.equal(full.readIndex.has("weather.current"), true);
    assert.equal(full.readIndex.has("current"), true);
    assert.equal(full.readIndex.has("unwanted_prop"), true);

    const filtered = indexGdSource(dir, new Map(), new Set(["sky", "weather.current"]));
    assert.equal(filtered.readIndex.has("sky"), true);
    assert.equal(filtered.readIndex.has("weather.current"), true);
    assert.equal(filtered.readIndex.has("current"), false);
    assert.equal(filtered.readIndex.has("row.sky"), false);
    assert.equal(filtered.readIndex.has("unwanted_prop"), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("wantedKeys filtering matches full indexGdSource with zero diffs on hardcoded keys and core tables", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [
        { id: "clear_day", kind: "clear", sky: "clear", sound: "wind", music_layer: "low" },
      ],
      destructible_rows: [{ id: "gate_1", shortcut: true }],
    }),
    "src/core/worlds.gd": [
      "extends RefCounted",
      'const ENDING = {"free_roll": {"alive_field": 1, "dead_field": 2}}',
      "",
    ].join("\n"),
    "src/core/stage_beats.gd": [
      "extends RefCounted",
      'const WORLD_TWO_BEATS = [{"beat_tag": "intro"}]',
      "",
    ].join("\n"),
    "src/world/events/weather.gd": [
      "extends RefCounted",
      "var current := {}",
      "func _ready():",
      '\tvar _w := "weather_rows"',
      "\tvar row := {}",
      "\tprint(self.row.sky, row.sound, row.music_layer)",
      "",
    ].join("\n"),
    "src/world/audio_bridge.gd": [
      "extends Node",
      "func _ready():",
      "\tprint(weather.current)",
      "",
    ].join("\n"),
    "src/world/destructibles.gd": [
      "extends Node",
      "func _ready():",
      '\tvar _d := "destructible_rows"',
      "\tvar row := {}",
      "\tprint(row.shortcut)",
      "",
    ].join("\n"),
    "src/world/ending_view.gd": [
      "extends Node",
      "func _ready():",
      '\tvar _e := "ENDING"',
      "\tprint(free_roll.alive_field)",
      "",
    ].join("\n"),
  });
  try {
    const withWanted = checkPromises(dir);
    const withFull = checkPromises(dir, undefined, { useWantedKeys: false });
    assert.deepEqual(withWanted, withFull);
    assert.equal(
      withWanted.findings.some((f) => f.id === "park:weather_rows[].sound"),
      false,
    );
    assert.equal(
      withWanted.findings.some((f) => f.id === "park:destructible_rows[].shortcut"),
      false,
    );
    assert.equal(
      withWanted.findings.some(
        (f) => f.id === "core:src/core/worlds.gd:ENDING.free_roll.alive_field",
      ),
      false,
    );
    assert.equal(
      withWanted.findings.some(
        (f) => f.id === "core:src/core/worlds.gd:ENDING.free_roll.dead_field",
      ),
      true,
    );
    assert.equal(
      withWanted.findings.some(
        (f) => f.id === "core:src/core/stage_beats.gd:WORLD_TWO_BEATS.beat_tag",
      ),
      true,
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
