import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { applyPromiseBaseline, checkPromises, runPromiseCheck } from "./promise-check.mjs";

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

test("clean repo passes promise-check baseline and raw scan catches all known dead promises", () => {
  const clean = runPromiseCheck();
  assert.equal(clean.active.length, 0, `unexpected new findings: ${JSON.stringify(clean.active)}`);
  assert.equal(clean.stale.length, 0, `unexpected stale entries: ${JSON.stringify(clean.stale)}`);
  assert.ok(clean.baselineCount > 0);
  const ids = new Set(clean.rawFindings.map((f) => f.id));
  for (const expected of [
    "park:home_rows[].break",
    "park:home_rows[].break.by",
    "park:home_rows[].break.hp",
    "park:home_rows[].break.scrap",
    "park:home_rows[].reinforce",
    "park:home_rows[].reinforce.from_tier",
    "park:home_rows[].reinforce.every_s",
    "park:home_rows[].reinforce.max_alive",
    "park:destructible_rows[].shortcut",
    "park:event_rows[].route_change",
    "core:src/core/worlds.gd:ENDING.free_roll.skippable",
    "interactive:valve:park_pit:adit_valve",
    "interactive:valve:park_sinkhole:drift_valve",
    "interactive:cracked_wall:park_pit:sealed_portal",
    "interactive:cracked_wall:park_sinkhole:sealed_crosscut",
    "interactive:cracked_wall:park_crown:meander_wall",
    "interactive:glaze:park_sinkhole:tube_glaze",
    "interactive:glaze:park_islands:lookout_slipstream",
    "park:survival_rows",
    "park:weather_rows[].handling",
    "park:weather_rows[].sound",
    "park:weather_rows[].music_layer",
  ]) {
    assert.ok(ids.has(expected), `raw check missed known dead promise: ${expected}`);
  }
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

test("planted fault: a valve with vent: null and no cache fails as no-payoff", () => {
  const dir = makeTempSketch({
    "src/world/park/park_demo.json": basePark({
      contraption_rows: [
        {
          id: "empty_valve",
          kind: "valve",
          site: "demo",
          at: [10, 20],
          door: { at: [12, 22], size: [6, 4, 1], turn: 0 },
          vent: null,
        },
      ],
    }),
    "src/world/contraptions.gd":
      'extends Node\nfunc _ready():\n\tvar _c := "contraption_rows"\n\tprint(_c)\n',
  });
  try {
    const res = checkPromises(dir);
    const hit = res.findings.find((f) => f.id === "interactive:valve:park_demo:empty_valve");
    assert.ok(hit, `expected no-payoff for empty_valve, got: ${JSON.stringify(res.findings)}`);
    assert.equal(hit.kind, "no-payoff");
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
