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

test("a row field read in a function that is only handed on with bind counts as read; without the bind it is dead", () => {
  const files = (job) => ({
    "src/world/park/park_demo.json": basePark({
      weather_rows: [{ id: "clear_day", kind: "clear", sky: "clear", gust: 3 }],
    }),
    "src/world/events/weather.gd": `extends RefCounted\nfunc _ready():\n\tvar _w := "weather_rows"\n\tprint(look({"sky":"clear"}))\n\t${job}\nfunc look(row):\n\treturn row.sky\nfunc blow(row):\n\treturn row.gust\n`,
  });
  for (const [job, dead] of [
    ["jobs.append(blow.bind({}))", false],
    ["pass", true],
  ]) {
    const dir = makeTempSketch(files(job));
    try {
      const hit = checkPromises(dir).findings.some((f) => f.id === "park:weather_rows[].gust");
      assert.equal(hit, dead, job);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});
