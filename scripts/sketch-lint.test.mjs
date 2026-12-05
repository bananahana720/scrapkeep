import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import "./lib/cli.test.mjs";
import { git } from "./lib/git.mjs";
import "./lib/game-defs.test.mjs";
import "./lib/git.test.mjs";
import "./lib/walk.test.mjs";
import {
  BASELINE_RULES,
  FAULT_SWITCHES,
  L13_ALLOWED,
  LAYERS,
  applyBaseline,
  baselineFrom,
  baselineGrowth,
  baselineText,
  buildScriptGraph,
  formatFinding,
  layerReport,
  lintL1,
  lintL2,
  lintL3,
  lintL4,
  lintL5,
  lintL6,
  lintL6Owners,
  lintL7,
  lintL8,
  lintL9,
  lintL10,
  lintL11,
  lintL12,
  lintL13,
  lintL14,
  lintL15,
  lintL16,
  lintL17,
  lintL18,
  lintL19,
  lintL20,
  lintL23,
  lintL25,
  lintL26,
  lintL27,
  lintL28,
  lintPreloadedTestSupport,
  lintSketch,
  lintTrackedUids,
  parseBatchDriver,
  parseLayerOrder,
  parseLintArgs,
  parseTuning,
  preloadedTestSupportFiles,
  readBaselineAt,
  renamesSince,
  stronglyConnectedComponents,
} from "./sketch-lint.mjs";
import {
  SOURCES,
  lintFile,
  lintS8,
  lintS8Text,
  lintString,
  lintWords,
  parseBoundKeys,
  parseNames,
  readRows,
  readUi,
} from "./sketch-lint-words.mjs";

test("L7 flags a game file that loads from tools/, and passes src paths and comments", () => {
  assert.equal(
    lintL7(
      "a.gd",
      'const P := preload("res://tools/park_graph.gd")\nvar s = load("res://tools/x.gd")\n',
    ).length,
    2,
  );
  assert.deepEqual(
    lintL7(
      "a.gd",
      'const P := preload("res://src/world/park/park_placement.gd")\n# was res://tools/park_graph.gd\n',
    ),
    [],
  );
});

test("L7 allows only the guarded --self-play load in src/game.gd", () => {
  const line = 'const SELF_PLAY := "res://tools/self_play.gd"\n';
  const guard = "if not ResourceLoader.exists(script_path):\n";
  assert.deepEqual(lintL7("sketches/core-loop/src/game.gd", line + guard), []);
  assert.equal(lintL7("sketches/core-loop/src/game.gd", line).length, 1);
  assert.equal(lintL7("sketches/core-loop/src/other.gd", line + guard).length, 1);
  assert.equal(
    lintL7(
      "sketches/core-loop/src/game.gd",
      line + guard + 'var x = load("res://tools/bot_driver.gd")\n',
    ).length,
    1,
  );
  assert.equal(
    lintL7("sketches/core-loop/src/game.gd", 'const SELF_PLAY := "res://tools/other.gd"\n' + guard)
      .length,
    1,
  );
});

test("L8 flags a tick-rate ball read in drawing code and passes the drawn read, the sim and comments", () => {
  const bad = lintL8(
    "x/vfx.gd",
    "src/presentation/vfx.gd",
    "func _process(_d):\n\t_roll.global_position = player.ball_position()\n\tvar at = ctx.player.shown_position()\n",
    {},
  );
  assert.deepEqual(
    bad.map((item) => `${item.rule} ${item.line}`),
    ["L8 2"],
  );
  assert.equal(
    lintL8("x/hud.gd", "src/ui/hud.gd", "var d = game.player.ball_position().distance_to(at)\n", {})
      .length,
    1,
  );
  assert.deepEqual(
    lintL8(
      "x/vfx.gd",
      "src/presentation/vfx.gd",
      "var at = player.shown_position()\n# ball_position() is the tick's\n",
      {},
    ),
    [],
  );
  assert.deepEqual(
    lintL8("x/combat.gd", "src/combat/combat.gd", "var at = player.ball_position()\n", {}),
    [],
  );
});

test("L8 counts every mention as a read, however the call is spelled, and passes a has_method guard", () => {
  const spelled = [
    "var at = player.ball_position ()\n",
    "var at = player.ball_position( )\n",
    'var at = player.call("ball_position")\n',
    'var ask := Callable(player, "ball_position")\n',
    "var at = player.ball_position.call()\n",
    "var at = ball_position()\n",
    "var at = player \\\n\t.ball_position()\n",
  ];
  for (const text of spelled)
    assert.equal(lintL8("x/vfx.gd", "src/presentation/vfx.gd", text, {}).length, 1, text);
  const twice = lintL8(
    "x/vfx.gd",
    "src/presentation/vfx.gd",
    "var d = a.ball_position().distance_to(b.ball_position())\n",
    {},
  );
  assert.deepEqual(
    twice.map((item) => item.line),
    [1, 1],
  );
  assert.deepEqual(
    lintL8(
      "x/vfx.gd",
      "src/presentation/vfx.gd",
      'if target.has_method("ball_position"):\n\tpass\n',
      {},
    ),
    [],
  );
  for (const text of [
    "var at = ctx.player.body().global_position\n",
    "fx(game.player.active_body().global_position)\n",
    "var t = player.body().global_transform\n",
  ]) {
    assert.equal(lintL8("x/hud.gd", "src/ui/hud.gd", text, {}).length, 1, text);
  }
  assert.deepEqual(
    lintL8(
      "x/vfx.gd",
      "src/presentation/vfx.gd",
      "var v = ctx.player.body().linear_velocity\nvar at = enemy.global_position\n",
      {},
    ),
    [],
  );
});

test("L9 flags the player node's own place and passes the ball's, a guarded fallback and other nodes", () => {
  const asked = [
    "if player.global_position.distance_to(at) <= REACH:\n",
    "var feet := ctx.player.global_position\n",
    "var at = game.ctx.player.global_transform.origin\n",
    "var d = _player.position.distance_to(at)\n",
    "var at = game.player . global_position\n",
  ];
  for (const text of asked)
    assert.deepEqual(
      lintL9("x/cache.gd", text).map((item) => `${item.rule} ${item.line}`),
      ["L9 1"],
      text,
    );
  const passes = [
    "var at = player.ball_position()\n",
    "var at = ctx.player.shown_position()\n",
    'var ball: Vector3 = player.ball_position() if player.has_method("ball_position") else player.global_position\n',
    'return _player.shown_position() if _player.has_method("shown_position") else _player.global_position\n',
    "var at = ctx.player.body().global_position\n",
    "var at = enemy.global_position\n",
    "var at = multiplayer.global_position\n",
    "# player.global_position is the origin\n",
  ];
  for (const text of passes) assert.deepEqual(lintL9("x/cache.gd", text), [], text);
});

test("L10 flags a write to the ball's body, passes reads and other bodies, and holds the listed count", () => {
  const moved = [
    "ctx.player.body().global_position = at\n",
    "player.body().global_position.y = floor + 1.0\n",
    "game.player.active_body().global_transform.origin = at\n",
    "ctx.player.body() . position += push\n",
    "player.body().transform = Transform3D(Basis.IDENTITY, at)\n",
    "_rigid.global_position = spawn_point\n",
    "_rigid.position = spawn_point\n",
    "_ball_body().global_position = at\n",
    "ctx.player.body().set_global_position(at)\n",
    "player.body().global_translate(push)\n",
    "_rigid.translate(push)\n",
  ];
  for (const text of moved)
    assert.deepEqual(
      lintL10("x/flow.gd", "src/core/flow.gd", text, {}).map((item) => `${item.rule} ${item.line}`),
      ["L10 1"],
      text,
    );
  const passes = [
    "ctx.player.reset_to(at, velocity)\n",
    "var at = ctx.player.body().global_position\n",
    "if ctx.player.body().global_position == at:\n\tpass\n",
    "enemy.global_position = at\n",
    "return _rigid.global_position\n",
    "var at := _ball_body().global_position\n",
    "pin_body().global_position = at\n",
    "ctx.player.body().set_collision_layer_value(2, false)\n",
    "# ctx.player.body().global_position = at\n",
  ];
  for (const text of passes)
    assert.deepEqual(lintL10("x/flow.gd", "src/core/flow.gd", text, {}), [], text);
  const listed = { "src/combat/kit.gd": { sites: 1, why: "a flight leg" } };
  const one = "ctx.player.body().global_position = at\n";
  assert.deepEqual(lintL10("x/kit.gd", "src/combat/kit.gd", one, listed), []);
  assert.deepEqual(
    lintL10("x/kit.gd", "src/combat/kit.gd", one + one, listed).map((item) => item.line),
    [1, 2],
  );
  assert.match(
    lintL10("x/kit.gd", "src/combat/kit.gd", "var at = 1\n", listed)[0].message,
    /remove the entry/,
  );
});

test("L11 flags raw map/pilot ID comparisons outside owning tables and holds legacy counts", () => {
  const planted = [
    'if map_id == "park_dam":\n\tpass\n',
    'if "park_pit" != cur_map:\n\tpass\n',
    'if pilot == "tarn":\n\tpass\n',
    'if class_id in ["pylon_engineer", "tally"]:\n\tpass\n',
  ];
  for (const text of planted) {
    assert.deepEqual(
      lintL11("x/foo.gd", "src/combat/foo.gd", text, {}).map((item) => `${item.rule} ${item.line}`),
      ["L11 1"],
      text,
    );
  }
  const allowedPasses = [
    'if map_id == "park_dam":\n\tpass\n',
    'var row := {"map": "park_dam", "pilot": "tarn"}\n',
    '# if pilot == "tarn":\n',
  ];
  assert.deepEqual(lintL11("x/park_defs.gd", "src/core/park_defs.gd", allowedPasses[0], {}), []);
  assert.deepEqual(lintL11("x/dev_stage.gd", "src/dev/dev_stage.gd", allowedPasses[0], {}), []);
  assert.deepEqual(lintL11("x/foo.gd", "src/combat/foo.gd", allowedPasses[1], {}), []);
  assert.deepEqual(lintL11("x/foo.gd", "src/combat/foo.gd", allowedPasses[2], {}), []);

  const legacy = { "src/combat/foo.gd": { sites: 1, why: "legacy" } };
  const one = 'if pilot == "tarn":\n\tpass\n';
  assert.deepEqual(lintL11("x/foo.gd", "src/combat/foo.gd", one, legacy), []);
  assert.deepEqual(
    lintL11("x/foo.gd", "src/combat/foo.gd", one + one, legacy).map((item) => item.line),
    [1, 3],
  );
  assert.match(
    lintL11("x/foo.gd", "src/combat/foo.gd", "var ok := true\n", legacy)[0].message,
    /remove the entry/,
  );
});

test("L11 flags StringName compares, match arms and ID prefix tests, and leaves table rows alone", () => {
  const planted = [
    ['if pilot == &"tarn":\n\tpass\n', [1]],
    ['if map_id != &"park_dam":\n\tpass\n', [1]],
    ['if &"tally" == pilot:\n\tpass\n', [1]],
    ['if pilot == StringName("tarn"):\n\tpass\n', [1]],
    ['if pilot in [&"rivet", &"tarn"]:\n\tpass\n', [1]],
    ['if pilot == "tarn":\n\tpass\n', [1]],
    ['match pilot_id:\n\t"tarn":\n\t\treturn 1\n\t_:\n\t\treturn 0\n', [2]],
    ['match pilot_id:\n\t&"tarn":\n\t\treturn 1\n', [2]],
    ['match pilot_id:\n\t"rivet", "tarn":\n\t\treturn 1\n', [2]],
    ['match pilot_id:\n\t"tarn": return 1\n\t"tally": return 2\n', [2, 3]],
    [
      'func f():\n\tmatch map_id:\n\t\t"park_dam":\n\t\t\tmatch pilot:\n\t\t\t\t"tally":\n\t\t\t\t\tpass\n',
      [3, 5],
    ],
    ['if map_id.begins_with("park_"):\n\tpass\n', [1]],
    ['if pilot.begins_with(&"tarn"):\n\tpass\n', [1]],
  ];
  for (const [text, lines] of planted) {
    assert.deepEqual(
      lintL11("x/foo.gd", "src/combat/foo.gd", text, {}).map((item) => item.line),
      lines,
      text,
    );
  }
  const passes = [
    'const ROWS := {\n\t"tarn": {"hull": 3},\n\t"tally": 2,\n}\n',
    'match kind:\n\t"chaser":\n\t\tvar row := {\n\t\t\t"tarn": 1,\n\t\t}\n',
    'match kind:\n\t"chaser":\n\t\treturn "tarn"\n',
    'match kind:\n\t"chaser":\n\t\tpass\nvar rows := {\n\t"tarn": 1,\n}\n',
    'var pilot := &"tarn"\n',
    'if part.begins_with("part_"):\n\tpass\n',
    '# match pilot:\n#\t"tarn":\n',
  ];
  for (const text of passes) {
    assert.deepEqual(lintL11("x/foo.gd", "src/combat/foo.gd", text, {}), [], text);
  }
  const arm = 'match pilot_id:\n\t"tarn":\n\t\treturn 1\n';
  assert.deepEqual(lintL11("x/class_def.gd", "src/core/class_def.gd", arm, {}), []);
  const legacy = { "src/combat/foo.gd": { sites: 1, why: "legacy" } };
  assert.deepEqual(lintL11("x/foo.gd", "src/combat/foo.gd", arm, legacy), []);
  assert.deepEqual(
    lintL11("x/foo.gd", "src/combat/foo.gd", arm + 'var b := pilot == &"tarn"\n', legacy).map(
      (item) => item.line,
    ),
    [2, 4],
  );
});

test("L11's baseline table matches the game source, and a planted branch in a listed file fails", () => {
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  assert.ok(Object.keys(baseline.L11).length > 0);
  for (const [file, sites] of Object.entries(baseline.L11)) {
    const rel = file.replace(/^sketches\/core-loop\//, "");
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    const raw = lintL11(file, rel, text);
    assert.equal(raw.length, sites, file);
    assert.deepEqual(
      applyBaseline(raw, { L11: { [file]: sites } }, () => true),
      [],
      file,
    );
    for (const plant of [
      '\nfunc _planted(p):\n\tmatch p:\n\t\t"tarn":\n\t\t\tpass\n',
      '\nfunc _planted(p):\n\treturn p == &"tarn"\n',
      '\nfunc _planted(p):\n\treturn p == "tarn"\n',
    ]) {
      const regressed = lintL11(file, rel, text + plant);
      assert.equal(
        applyBaseline(regressed, { L11: { [file]: sites } }, () => true).length,
        sites + 1,
        `${rel} ${plant}`,
      );
    }
  }
});

test("L12 flags a write to a fault switch from game code, and passes reads, the declaration and the home's reset", () => {
  const switches = {
    lead_plant: { home: "src/combat/pack_pressure.gd", why: "a planted lead" },
    _test_pending: { home: "src/core/cosmetics.gd", why: "planted pending art" },
  };
  const fails = [
    'PackPressure.lead_plant = "full"\n',
    'lead_plant = "none"\n',
    'lead_plant += "x"\n',
    'PackPressure.set("lead_plant", "full")\n',
    "pressure.set_deferred(&'lead_plant', \"full\")\n",
    'Cosmetics._test_pending = ["outfit_rivet_hood"]\n',
    'Cosmetics._test_pending.append("outfit_rivet_hood")\n',
    "_test_pending . clear()\n",
    'Cosmetics._test_pending[0] = "outfit_rivet_hood"\n',
    "_test_pending [i] += 1\n",
    'Cosmetics._test_pending[ids[0]] = "x"\n',
    '_test_pending[0].push_back("outfit_rivet_hood")\n',
    'lead_plant["mode"] = "full"\n',
  ];
  for (const text of fails) {
    assert.deepEqual(
      lintL12("x/world.gd", "src/world/world.gd", `func _go():\n\t${text}`, switches).map(
        (item) => `${item.rule} ${item.line}`,
      ),
      ["L12 2"],
      text,
    );
  }
  const passes = [
    'if PackPressure.lead_plant == "full":\n',
    'if lead_plant != "none" and lead_plant <= "z":\n',
    "var held := Cosmetics._test_pending.has(id)\n",
    "for id in PENDING_ART + _test_pending:\n",
    'if Cosmetics._test_pending[0] == "outfit_rivet_hood":\n',
    "var first = _test_pending[0]\n",
    'if lead_plant["mode"] != "none" and _test_pending[i] <= "z":\n',
    'var row := {"lead_plant": "full"}\n',
    'var unlead_plant = "full"\n',
    '# PackPressure.lead_plant = "full"\n',
  ];
  for (const text of passes) {
    assert.deepEqual(
      lintL12("x/world.gd", "src/world/world.gd", `func _go():\n\t${text}`, switches),
      [],
      text,
    );
  }
  const home =
    'static var lead_plant := ""\n\n\nstatic func reset_for_tests() -> void:\n\tlead_plant = ""\n\n\nstatic func lead() -> String:\n\treturn lead_plant\n';
  assert.deepEqual(
    lintL12("x/pack_pressure.gd", "src/combat/pack_pressure.gd", home, switches),
    [],
  );
  const armed = `${home}\n\nstatic func arm() -> void:\n\tlead_plant = "full"\n`;
  assert.deepEqual(
    lintL12("x/pack_pressure.gd", "src/combat/pack_pressure.gd", armed, switches).map(
      (item) => item.line,
    ),
    [13],
  );
  const borrowed = 'func reset_for_tests() -> void:\n\tPackPressure.lead_plant = ""\n';
  assert.equal(lintL12("x/world.gd", "src/world/world.gd", borrowed, switches).length, 1);
  assert.match(
    lintL12("x/pack_pressure.gd", "src/combat/pack_pressure.gd", "var other := 1\n", switches)[0]
      .message,
    /no longer declares: remove the entry/,
  );
});

test("L12's switch table matches the game source, and a planted write from src/ fails", () => {
  const homes = new Set(Object.values(FAULT_SWITCHES).map((row) => row.home));
  for (const rel of homes) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    assert.deepEqual(lintL12(rel, rel, text), [], rel);
  }
  const other = "src/world/world.gd";
  const world = readFileSync(path.join(sketchDir, other), "utf8");
  assert.deepEqual(lintL12(other, other, world), []);
  for (const [name, row] of Object.entries(FAULT_SWITCHES)) {
    const home = readFileSync(path.join(sketchDir, row.home), "utf8");
    assert.match(home, new RegExp(`^(?:static\\s+)?var\\s+${name}\\b`, "m"), name);
    const plant = `\nfunc _planted(holder) -> void:\n\tholder.${name} = null\n`;
    assert.equal(lintL12(row.home, row.home, home + plant).length, 1, `${row.home} ${name}`);
    assert.equal(lintL12(other, other, world + plant).length, 1, `${other} ${name}`);
    assert.match(lintL12(other, other, world + plant)[0].message, new RegExp(name));
    for (const write of [
      `holder.${name}[0] = null`,
      `holder.${name}.append(null)`,
      `holder.${name}.push_back(null)`,
    ]) {
      const indexed = `\nfunc _planted(holder) -> void:\n\t${write}\n`;
      assert.equal(lintL12(other, other, world + indexed).length, 1, `${other} ${write}`);
    }
  }
});

test("L13 flags raw DisplayServer.get_name() in src/ outside app_shell.gd and names AppShell.headless()", () => {
  const pastMistake = [
    "static func _is_headless_audio() -> bool:",
    "\tvar disp := DisplayServer.get_name().to_lower()",
    '\treturn disp == "headless"',
  ].join("\n");
  const bad = lintL13(
    "sketches/core-loop/src/experimental/live_run_bridge.gd",
    "src/experimental/live_run_bridge.gd",
    pastMistake,
  );
  assert.equal(bad.length, 1);
  assert.equal(bad[0].rule, "L13");
  assert.equal(bad[0].line, 2);
  assert.match(bad[0].message, /AppShell\.headless\(\)/);
  assert.deepEqual(
    lintL13("sketches/core-loop/src/core/app_shell.gd", "src/core/app_shell.gd", pastMistake),
    [],
  );
  assert.deepEqual(
    lintL13(
      "sketches/core-loop/src/experimental/live_run_bridge.gd",
      "src/experimental/live_run_bridge.gd",
      "static func _is_headless_audio() -> bool:\n\treturn AppShell.headless()\n",
    ),
    [],
  );
});

test("L13 flags raw DisplayServer.get_name() in tools/ and tests/, honors L13_ALLOWED counts, and flags stale entries", () => {
  const raw = 'if DisplayServer.get_name() == "headless":\n\tquit(2)\n';
  for (const rel of ["tools/new_capture.gd", "tests/new_test.gd"]) {
    const bad = lintL13(`sketches/core-loop/${rel}`, rel, raw);
    assert.equal(bad.length, 1, rel);
    assert.equal(bad[0].rule, "L13");
    assert.equal(bad[0].line, 1);
    assert.match(bad[0].message, /AppShell\.headless\(\)/);
  }
  const allowed = { "tools/offscreen_window.gd": { sites: 1, why: "embedded check" } };
  assert.deepEqual(
    lintL13(
      "sketches/core-loop/tools/offscreen_window.gd",
      "tools/offscreen_window.gd",
      "var d := DisplayServer.get_name().to_lower()\n",
      allowed,
    ),
    [],
  );
  assert.equal(
    lintL13(
      "sketches/core-loop/tools/offscreen_window.gd",
      "tools/offscreen_window.gd",
      'var d := DisplayServer.get_name().to_lower()\nif DisplayServer.get_name() == "headless":\n\tpass\n',
      allowed,
    ).length,
    2,
  );
  assert.match(
    lintL13(
      "sketches/core-loop/tools/offscreen_window.gd",
      "tools/offscreen_window.gd",
      "var ok := true\n",
      allowed,
    )[0].message,
    /tighten or remove/,
  );
  for (const [rel, entry] of Object.entries(L13_ALLOWED)) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    assert.deepEqual(lintL13(rel, rel, text), [], rel);
    assert.equal(lintL13(rel, rel, text, {}).length, entry.sites, rel);
    assert.equal(lintL13(rel, rel, `${text}\n${raw}`).length, entry.sites + 1, rel);
  }
});

test("L8 passes a listed sim read, and flags a drifted count and a stale entry", () => {
  const allowed = { "src/presentation/hero_assets.gd": { sites: 1, why: "sight target" } };
  const lens = "var dir = target.ball_position() - origin\n";
  assert.deepEqual(
    lintL8("x/hero_assets.gd", "src/presentation/hero_assets.gd", lens, allowed),
    [],
  );
  const drift = lintL8(
    "x/hero_assets.gd",
    "src/presentation/hero_assets.gd",
    lens + "var at = player.ball_position()\n",
    allowed,
  );
  assert.deepEqual(
    drift.map((item) => item.line),
    [1, 2],
  );
  assert.equal(drift[0].message.includes("SIM_READS lists 1"), true);
  const stale = lintL8(
    "x/hero_assets.gd",
    "src/presentation/hero_assets.gd",
    "var at = player.shown_position()\n",
    allowed,
  );
  assert.deepEqual(
    stale.map((item) => `${item.rule} ${item.line}`),
    ["L8 1"],
  );
});

const tuningText = `
const ROWS := [
	{"key": "scrap_mode", "label": "Scrap"},
	{"key": "harpoon", "label": "Harpoon"},
]
const FLAGS := {
	"scrap": ["scrap_mode", "option", "start"],
	"harpoon-pull": ["harpoon_pull", "option", "launch"],
}
`;
const tuning = parseTuning(tuningText);

test("L1 flags a wall-clock read and passes a frame-stepped test", () => {
  const bad = lintL1(
    "t.gd",
    "func x():\n\tvar a := Time.get_ticks_msec()\n\tawait create_timer(1.0).timeout\n",
  );
  assert.deepEqual(
    bad.map((item) => item.line),
    [2, 3],
  );
  assert.equal(formatFinding(bad[0]).startsWith("L1 t.gd:2 "), true);
  assert.deepEqual(
    lintL1("t.gd", "func x():\n\tawait process_frame\n\t# Time.get_ticks_msec is banned\n"),
    [],
  );
});

test("L2 flags a raw write and passes a read", () => {
  assert.equal(
    lintL2("a.gd", 'var f := FileAccess.open(p, FileAccess.WRITE)\nf.store_string("x")\n').length,
    2,
  );
  assert.equal(
    lintL2("a.gd", "var f := FileAccess.open(p, FileAccess.READ)\nvar s := f.get_as_text()\n")
      .length,
    0,
  );
});

test("L3 flags a dangling flag and a dangling tuning key, and passes real ones", () => {
  const bad = lintL3(
    [{ path: "t.gd", text: 'args = ["--wrong=1"]\nt.set_option("nope", "x")\n' }],
    tuning,
  );
  assert.equal(bad.length, 2);
  const good = lintL3(
    [
      {
        path: "t.gd",
        text: 'args = ["--scrap=armor", "--harpoon-pull=on"]\nt.set_option("scrap_mode", "x")\n',
      },
    ],
    tuning,
  );
  assert.deepEqual(good, []);
});

test("L3 lets a flag some file parses stand, and skips comments", () => {
  const files = [
    { path: "run.gd", text: 'if arg.begins_with("--out="):\n\tpass\n' },
    { path: "t.gd", text: 'args = ["--out=x"]\n# --ghost=1\n' },
  ];
  assert.deepEqual(lintL3(files, tuning), []);
});

test("L3 lets a flag a Python tool parses for itself stand", () => {
  const files = [
    {
      path: "render.py",
      text: "tag = next(v for v in sys.argv if v.startswith('--render-tag='))\n",
    },
  ];
  assert.deepEqual(lintL3(files, tuning), []);
});

test("L3 fails loudly when tuning.gd parses to no flags or no keys", () => {
  assert.throws(() => parseTuning("const FLAGS := {\n}\n"), /cannot check flags/);
  assert.throws(() => parseTuning('{"key": "a"}\n'), /0 FLAGS names/);
  assert.deepEqual([...tuning.flags], ["scrap", "harpoon-pull"]);
  assert.deepEqual([...tuning.keys], ["scrap_mode", "harpoon"]);
});

test("L4 flags stray files under tests/ and a unit file that is not a case", () => {
  const bad = lintL4([
    { rel: "run.sh", dir: false },
    { rel: "mystery", dir: true },
    { rel: "workshop", dir: true },
    { rel: "unit/helper.gd", dir: false },
  ]);
  assert.equal(bad.length, 4);
  const good = lintL4([
    { rel: "a_test.gd", dir: false },
    { rel: "a_test.gd.uid", dir: false },
    { rel: "QUARANTINE.tsv", dir: false },
    { rel: "unit", dir: true },
    { rel: "unit/x_case.gd", dir: false },
    { rel: "unit/x_case.gd.uid", dir: false },
    { rel: "support/t.gd", dir: false },
  ]);
  assert.deepEqual(good, []);
});

const header = "test\towner\treason\tadded\tdeadline";
const row = (name) => `${name}\tO1\treason\t2026-10-01\twave 3`;

test("L5 passes a retired header-only file", () => {
  assert.deepEqual(lintL5(header + "\n", new Set(["a_test", "b_test"])), []);
});

test("L5 fails on any entry when retired (max 0), a missing test, a duplicate, a bad header and a short row", () => {
  const names = ["a", "b"].map((name) => `${name}_test`);
  const exists = new Set(names);
  assert.match(
    lintL5([header, row("a_test")].join("\n"), exists)[0].message,
    /1 entries; QUARANTINE\.tsv is retired \(max 0\), use KNOWN-FAILING\.tsv/,
  );
  const missing = lintL5([header, row("gone_test")].join("\n"), exists);
  assert.ok(missing.some((f) => /not an existing top-level test/.test(f.message)));
  const dup = lintL5([header, row("a_test"), row("a_test")].join("\n"), exists);
  assert.ok(dup.some((f) => /listed twice/.test(f.message)));
  assert.match(lintL5("test\towner\n", exists)[0].message, /header/);
  const shortRow = lintL5([header, "a_test\tO1"].join("\n"), exists);
  assert.ok(shortRow.some((f) => /needs test, owner/.test(f.message)));
});

test("the baseline silences listed offenders and shrinks only", () => {
  const findings = [
    { rule: "L1", path: "a.gd", line: 3, message: "m" },
    { rule: "L1", path: "new.gd", line: 1, message: "m" },
  ];
  const baseline = { L1: ["a.gd", "fixed.gd", "gone.gd"], L2: [], L3: [], L4: [] };
  const out = applyBaseline(findings, baseline, (file) => file !== "gone.gd");
  assert.deepEqual(
    out.map((item) => `${item.rule} ${item.path}`),
    ["L1 new.gd", "BASELINE fixed.gd", "BASELINE gone.gd"],
  );
  assert.match(out[1].message, /remove from baseline/);
  assert.match(out[2].message, /file is gone/);
  assert.deepEqual(
    applyBaseline([{ rule: "L5", path: "q", line: 1, message: "m" }], { L5: ["q"] }, () => true)
      .length,
    1,
  );
  assert.deepEqual(baselineFrom(findings), {
    L1: ["a.gd", "new.gd"],
    L2: [],
    L3: [],
    L4: [],
    L11: {},
    L14: [],
    L15: {},
    L16: [],
    W1: {},
    W2: {},
    W4: {},
    W6: {},
    W7: {},
    S8: {},
    L18: [],
    L19: [],
    L20: [],
    L21: [],
    L22: [],
    L23: [],
    L24: [],
    L26: [],
    L27: [],
  });
});

test("every list rule that builds its own entry key also says which files the key names, so a rename or split is read through it", () => {
  const keyed = Object.entries(BASELINE_RULES).filter(([, spec]) => spec.keyOf);
  assert.ok(
    keyed.length > 0,
    "BASELINE_RULES holds no rule with a keyOf, so this test checked nothing",
  );
  for (const [rule, spec] of keyed) {
    assert.equal(typeof spec.filesOf, "function", `${rule} has a keyOf and no filesOf`);
    assert.equal(spec.shape, "keys", `${rule} has a keyOf on a ${spec.shape} list`);
  }
});

test("unified baseline registry round-trips baselineFrom -> applyBaseline and catches stale entries for L11, L14, and L15", () => {
  assert.equal(BASELINE_RULES.L11.shape, "count");
  assert.equal(BASELINE_RULES.L14.shape, "keys");
  assert.equal(BASELINE_RULES.L15.shape, "count");

  const raw = [
    { rule: "L11", path: "sketches/core-loop/src/a.gd", line: 4, message: "id branch" },
    { rule: "L11", path: "sketches/core-loop/src/a.gd", line: 9, message: "id branch" },
    {
      rule: "L14",
      path: "sketches/core-loop/src/b.gd",
      line: 3,
      message: "static var _x",
      key: "sketches/core-loop/src/b.gd:_x",
    },
    { rule: "L15", path: "sketches/core-loop/tests/c_test.gd", line: 7, message: "60 hz" },
    { rule: "L15", path: "sketches/core-loop/tests/c_test.gd", line: 12, message: "60 hz" },
  ];

  const base = baselineFrom(raw);
  assert.deepEqual(base.L11, { "sketches/core-loop/src/a.gd": 2 });
  assert.deepEqual(base.L14, ["sketches/core-loop/src/b.gd:_x"]);
  assert.deepEqual(base.L15, { "sketches/core-loop/tests/c_test.gd": 2 });
  assert.deepEqual(
    applyBaseline(raw, base, () => true),
    [],
  );

  const reduced = [raw[0], raw[3]];
  const stale = applyBaseline(reduced, base, (file) => file !== "sketches/core-loop/src/b.gd");
  assert.deepEqual(stale.map((item) => `${item.rule} ${item.path}`).sort(), [
    "BASELINE sketches/core-loop/src/a.gd",
    "BASELINE sketches/core-loop/src/b.gd",
    "BASELINE sketches/core-loop/tests/c_test.gd",
  ]);
  assert.match(
    stale.find((item) => item.path === "sketches/core-loop/src/a.gd").message,
    /L11 fell to 1 from 2: lower the baseline to 1/,
  );
  assert.match(
    stale.find((item) => item.path === "sketches/core-loop/src/b.gd").message,
    /L14 \(sketches\/core-loop\/src\/b\.gd:_x\) no longer offends \(file is gone\): remove from baseline/,
  );
  assert.match(
    stale.find((item) => item.path === "sketches/core-loop/tests/c_test.gd").message,
    /L15 fell to 1 from 2: lower the baseline to 1/,
  );
});

const wardenDress = (light) => `func _dress_warden(warden) -> void:
\tvar base := _warden_scene(WARDEN_BASE)
\twarden.add_child(base)
${light ? "\tvar cool := OmniLight3D.new()\n\tbase.add_child(cool)\n" : "\t# OmniLight3D.new() would be freed with the Warden\n"}`;
const owners = {
  "src/presentation/hero_assets.gd": { sites: 1, owner: "MossBay barge, session-lived" },
};

test("L6 flags a Light3D created under a stage-freed node in an unlisted file", () => {
  const bad = lintL6(
    "sketches/s/src/combat/warden_dress.gd",
    "src/combat/warden_dress.gd",
    wardenDress(true),
    owners,
  );
  assert.deepEqual(
    bad.map((item) => `${item.rule} ${item.line}`),
    ["L6 4"],
  );
  assert.match(bad[0].message, /does not list/);
});

test("L6 flags a new light in a listed file whose site count drifts", () => {
  const text = "var lamp := OmniLight3D.new()\nbarge.add_child(lamp)\n" + wardenDress(true);
  const bad = lintL6("x/hero_assets.gd", "src/presentation/hero_assets.gd", text, owners);
  assert.equal(bad.length, 2);
  assert.match(bad[0].message, /2 runtime Light3D sites, LIGHT_OWNERS lists 1/);
});

test("L6 passes a listed owner, a lightless dress and a commented light", () => {
  const listed = lintL6(
    "x/hero_assets.gd",
    "src/presentation/hero_assets.gd",
    "var lamp := OmniLight3D.new()\nbarge.add_child(lamp)\n" + wardenDress(false),
    owners,
  );
  assert.deepEqual(listed, []);
  assert.deepEqual(lintL6("x/w.gd", "src/combat/warden_dress.gd", wardenDress(false), owners), []);
  assert.deepEqual(
    lintL6(
      "x/s.gd",
      "src/a.gd",
      "var s := DirectionalLight3D\nvar m := MeshInstance3D.new()\n",
      owners,
    ),
    [],
  );
});

test("L6 flags a stale owner entry", () => {
  assert.deepEqual(lintL6Owners(new Set(["src/presentation/hero_assets.gd"]), "s", owners), []);
  const stale = lintL6Owners(new Set(), "s", owners);
  assert.equal(stale.length, 1);
  assert.match(stale[0].message, /remove the entry/);
});

const sketchDir = path.join(
  path.dirname(fileURLToPath(import.meta.url)),
  "..",
  "sketches",
  "core-loop",
);
const realNames = readFileSync(path.join(sketchDir, "design-v3", "NAMES.md"), "utf8");
const wordCtx = {
  bans: parseNames(realNames),
  keys: parseBoundKeys(readFileSync(path.join(sketchDir, "src", "core", "bindings.gd"), "utf8")),
};
const codesOf = (value, voice = false) =>
  [...lintString("x.gd", 1, value, { ...wordCtx, voice }), ...lintS8Text("x.gd", 1, value)].map(
    (item) => item.rule,
  );

test("words: a planted bad string for every rule is reported with its code", () => {
  const planted = [
    ["W1", "An epic blast that hits hard"],
    ["W1", "Unleash the shot"],
    ["W2", "Get ready"],
    ["W2", "Are you sure?"],
    ["W2", "Scrap is up. Good luck out there, pilot."],
    ["W4", "Pick a class"],
    ["W4", "Hold E to mount the pylon"],
    ["W4", "F fires your active."],
    ["W4", "Radio: [.] next station"],
    ["W4", "U empties. Esc leaves."],
    ["W6", "Roll fast — hit hard"],
    ["W6", "Roll fast – hit hard"],
    ["W6", "Jam field · Locks picks 2 and 3."],
    ["W6", "Wait for it..."],
    ["W6", "Wait for it…"],
    ["W6", "Go now!"],
    ["W6", "Press “go”"],
    ["W6", "Cast time: a knock drops it"],
    ["W6", "KEPT IN YOUR TOTALS"],
    ["S8", "Esc to close"],
  ];
  for (const [code, value] of planted) {
    assert.ok(
      codesOf(value).includes(code),
      `${code} not reported for "${value}": ${codesOf(value).join(",")}`,
    );
  }
  const bans = wordCtx.bans.map((entry) => entry.ban);
  assert.ok(bans.length >= 15, `NAMES.md Lint column parsed to ${bans.length} bans`);
  for (const ban of bans)
    assert.ok(codesOf(`Now ${ban} works here`).includes("W7"), `W7 not reported for "${ban}"`);
  assert.ok(
    !bans.includes("detonation"),
    "detonation is Kest's ability name and is not a safe plain ban",
  );
});

test("words: S8 flags a Back button on another key or under another name, and passes Back on Esc", () => {
  const rules = (line) => lintS8("x.gd", line).map((item) => item.rule);
  assert.deepEqual(rules('\tback = ChoiceButton.new("back", "key_h", "Back")\n'), ["S8"]);
  assert.deepEqual(rules('\tclose = ChoiceButton.new("close", "key_esc", "Close build")\n'), [
    "S8",
  ]);
  assert.deepEqual(rules('\tvar b := ChoiceButton.new("back", "key_esc", "Return")\n'), ["S8"]);
  assert.deepEqual(rules('\tback = ChoiceButton.new("back", "key_esc", "Back")\n'), []);
  assert.deepEqual(
    rules('\t_buttons.add_child(ChoiceButton.new("launch", "key_space", "Launch"))\n'),
    [],
  );
});

test("words: the held-out clean set of accepted lines draws no finding", () => {
  const plain = [
    "Gates offer better parts",
    "Hull not returned.",
    "New run",
    "Back",
    "Settings",
    "Continue",
    "Choose pilot",
    "Replay stage %d",
    "Loose cannons, all of them. Pick one.",
    "No SPIL-9 pieces yet. They turn up in runs.",
    "The saved run would not load. %s",
    "Scrap per machine",
    "Clocked out",
    "Find the Warden",
    "Keep playing.",
    "MOSS'S JUKEBOX",
    "Third bounce in 4s strikes double",
    "Every 8s, next hit +60%",
    "Kills in cloak extend it 0.4s",
    "%d:%02d",
    "3:42",
    "Ultimate becomes Ball Lightning.",
    "ULTIMATE",
    "Detonation line recharges 25% faster",
    "Reactor Warden pulse",
    "A small efficiency fee. You're welcome.",
    "Rare pressing. Found in a cartridge slot.",
    "Recorded at full speed. No refunds.",
    "Moss's copy. The label is a ration sticker.",
    "Esc",
    "P / Esc",
  ];
  const voice = [
    "Tragic, right?",
    "This is the sad part.",
    "%s hull. Moss packed a spare.",
    "Meanwhile, at %s.",
    "SHIFT COMPLETE",
    "THE WAKING STILLED",
    "ADMIRAL BRINDLE",
    "06:00",
    "Eyesight",
    "theoretical",
    "Shift log, after hours: found the pump crew's break room behind the bench wash. Kettle still warm.",
    "Mind: Welcome home, Kest. I kept your sky. Commit to staying.",
    "Toe apron stencil: STAND CLEAR OF THE FACE.",
  ];
  assert.ok(plain.length + voice.length >= 25);
  for (const value of plain) assert.deepEqual(codesOf(value), [], `flagged accepted "${value}"`);
  for (const value of voice)
    assert.deepEqual(codesOf(value, true), [], `flagged accepted voice "${value}"`);
});

test("words: extraction reads player text and skips keys, node paths, signals, ids and debug prints", () => {
  const fixture = [
    'const Palette := preload("res://src/core/palette.gd")',
    'const TIPS := {"grip_tip": "Fast balls cling to walls."}',
    'signal opened("page_opened")',
    "func _ready() -> void:",
    '\tvar node := get_node("Panel/VBox/Title")',
    '\t%Title.text = "Roll up scrap"',
    '\tprint("debug: Title text set")',
    '\temit_signal("page_opened")',
    '\tvar row: Dictionary = ROWS.get("find_warden", {})',
    '\tlabel.text = String(row.get("words", ""))',
    '\t# label.text = "A commented line"',
    '\tbutton = ChoiceButton.new("back", "key_esc", "Back")',
    '\tgame.hud.toast("Gate open")',
    'const NOTE_KEY := "hud:note"',
    'const NOTE_WORDS := "Note: read it"',
  ].join("\n");
  assert.deepEqual(
    readUi(fixture).map((item) => item.value),
    ["Fast balls cling to walls.", "Roll up scrap", "Back", "Gate open", "Note: read it"],
  );
  const rows =
    '{"id": "s_bulwark", "name": "Bulwark", "effect": "Mounted, crowd control slides off you", "key": "movement",\n\t"icon": "ab_sable_mount"}';
  assert.deepEqual(readRows(rows, { fields: ["name", "effect"] }), [
    { line: 1, value: "Bulwark" },
    { line: 1, value: "Mounted, crowd control slides off you" },
  ]);
});

test("words: the coverage floor fails an empty source list and a source that matches no file", () => {
  const empty = lintWords({
    sketchDir,
    prefix: "sketches/core-loop",
    names: realNames,
    bindings: readFileSync(path.join(sketchDir, "src", "core", "bindings.gd"), "utf8"),
    sources: [],
  });
  assert.equal(empty.total, 0);
  assert.deepEqual(
    empty.findings.map((item) => item.rule),
    ["COVERAGE"],
  );
  assert.match(empty.findings[0].message, /under the floor of 2650/);
  const missing = lintWords({
    sketchDir,
    prefix: "p",
    names: realNames,
    bindings: readFileSync(path.join(sketchDir, "src", "core", "bindings.gd"), "utf8"),
    sources: [{ path: "src/ui/no_such_page.gd", read: "ui" }],
    floor: 0,
  });
  assert.deepEqual(
    missing.findings.map((item) => `${item.rule} ${item.path}`),
    ["COVERAGE p/src/ui/no_such_page.gd"],
  );
});

test("words: a bad line planted in a real UI file is found by the same reader and rules", () => {
  const rel = "src/ui/camp_menu.gd";
  const text = readFileSync(path.join(sketchDir, rel), "utf8");
  const source = SOURCES.find((entry) => entry.read === "ui");
  const before = lintFile(rel, text, source, wordCtx);
  const lines = text.split("\n");
  const at = lines.findIndex((line) => line.startsWith("func "));
  lines.splice(at + 1, 0, '\tgame.hud.toast("Get ready — epic loot!")');
  const after = lintFile(rel, lines.join("\n"), source, wordCtx);
  const added = after.findings
    .filter((item) => item.line === at + 2)
    .map((item) => item.rule)
    .sort();
  assert.deepEqual(added, ["W1", "W2", "W6", "W6"]);
  assert.equal(after.read, before.read + 1);
});

test("words: the count baseline holds a file at its count, fails it above, and asks to lower or drop it below", () => {
  const hit = (path) => ({ rule: "W6", path, line: 1, message: "m" });
  const baseline = { W6: { "a.gd": 2, "b.gd": 2, "c.gd": 1 } };
  const out = applyBaseline(
    [hit("a.gd"), hit("a.gd"), hit("b.gd"), hit("b.gd"), hit("b.gd"), hit("d.gd")],
    baseline,
    () => true,
  );
  assert.deepEqual(out.map((item) => `${item.rule} ${item.path}`).sort(), [
    "BASELINE c.gd",
    "W6 b.gd",
    "W6 b.gd",
    "W6 b.gd",
    "W6 d.gd",
  ]);
  assert.match(out.find((item) => item.path === "b.gd").message, /3 in this file, baseline 2/);
  const lower = applyBaseline([hit("a.gd")], { W6: { "a.gd": 2 } }, () => true);
  assert.match(lower[0].message, /W6 fell to 1 from 2: lower the baseline to 1/);
  assert.deepEqual(baselineFrom([hit("a.gd"), hit("a.gd")]).W6, { "a.gd": 2 });
});

test("L14 passes the checked-out core-loop src tree against baseline and parses test_batch_driver refs", () => {
  const driverText = readFileSync(path.join(sketchDir, "tools", "test_batch_driver.gd"), "utf8");
  const { refs, resets } = parseBatchDriver(driverText);
  assert.ok(refs.size >= 80, `expected >= 80 driver refs, got ${refs.size}`);
  assert.ok(refs.has("src/build/parts.gd"));
  assert.ok(refs.has("src/core/challenge_dials.gd"));
  assert.ok(resets.size >= 80, `expected >= 80 scripts reset in _reset(), got ${resets.size}`);
  assert.ok(resets.get("src/build/parts.gd").calls.has("reset_for_tests"));
  assert.ok(resets.get("src/core/sim_clock.gd").calls.has("reset_for_tests"));
  assert.equal(resets.get("src/core/sim_clock.gd").values.size, 0);
  assert.ok(resets.get("src/presentation/w50_asset_hooks.gd").calls.has("reset_for_tests"));
  assert.ok(resets.get("src/world/rescue_site.gd").calls.has("reset_for_tests"));
  assert.equal(resets.get("src/world/rescue_site.gd").values.size, 0);
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  assert.ok(baseline.L14.length > 0);
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L14" || item.rule === "L21");
  assert.deepEqual(
    applyBaseline(raw, { L14: baseline.L14, L21: baseline.L21 }, () => true),
    [],
  );
});

test("L21 fails a static var that only looks reset, for each of the five forms L14 let pass", () => {
  const file = "sketches/core-loop/src/core/planted.gd";
  const rel = "src/core/planted.gd";
  const preload = 'const Planted := preload("res://src/core/planted.gd")\n';
  const driverOf = (body) => parseBatchDriver(`${preload}\nfunc _reset() -> void:\n${body}\n`);
  const calls = driverOf("\tPlanted.reset_for_tests()");
  const found = (text, driver = calls) =>
    lintL14(file, rel, text, driver).map((item) => `${item.rule} ${item.key} ${item.line}`);
  const key = (name) => `${file}:${name}`;

  const annotated =
    '@warning_ignore("unused") static var _hidden := {}\nstatic func reset_for_tests() -> void:\n\tpass\n';
  assert.deepEqual(found(annotated), [`L21 ${key("_hidden")} 1`]);
  assert.deepEqual(found(annotated.replace("\tpass", "\t_hidden = {}")), []);

  const unCalled =
    "static var _cache := {}\nstatic func reset_for_tests() -> void:\n\tpass\nstatic func reset_cache() -> void:\n\t_cache = {}\n";
  assert.deepEqual(found(unCalled), [`L21 ${key("_cache")} 1`]);
  assert.deepEqual(found(unCalled, driverOf("\tPlanted.reset_cache()")), []);
  const throughHelper =
    "static var _cache := {}\nstatic func reset_for_tests() -> void:\n\t_drop()\nstatic func _drop() -> void:\n\t_cache = {}\n";
  assert.deepEqual(found(throughHelper), []);

  const compared =
    "static var _mode := 0\nstatic func reset_for_tests() -> void:\n\tif _mode == 2:\n\t\tprint(_mode)\n";
  assert.deepEqual(found(compared), [`L21 ${key("_mode")} 1`]);

  const wrongValue =
    "static var on := true\nstatic func reset_for_tests() -> void:\n\ton = false\n";
  const wrong = lintL14(file, rel, wrongValue, calls);
  assert.deepEqual(
    wrong.map((item) => `${item.rule} ${item.key}`),
    [`L21 ${key("on")}`],
  );
  assert.match(wrong[0].message, /on is reset to false, not to its declared true/);
  assert.deepEqual(found(wrongValue.replace("on = false", "on = true")), []);
  const typed =
    "static var _rows: Dictionary[String, int] = {}\nstatic var _node: Node3D\nstatic var _list := [\n\t1,\n\t2,\n]\nstatic func reset_for_tests() -> void:\n\t_rows.clear()\n\t_node = null\n\t_list = [1, 2]\n";
  assert.deepEqual(found(typed), []);
  assert.deepEqual(found(typed.replace("_list = [1, 2]", "_list = []")), [`L21 ${key("_list")} 3`]);

  const strayMention = parseBatchDriver(
    `# res://src/core/planted.gd is reset elsewhere\nconst NOTE := "res://src/core/planted.gd"\nfunc _reset() -> void:\n\tpass\n`,
  );
  const resetNamed =
    "static var _cache := {}\nstatic func reset_for_tests() -> void:\n\t_cache.clear()\n";
  assert.deepEqual(found(resetNamed, strayMention), [`L21 ${key("_cache")} 1`]);
  assert.deepEqual(found(resetNamed), []);
  const preloadedOnly = parseBatchDriver(`${preload}func _reset() -> void:\n\tpass\n`);
  assert.deepEqual(found(resetNamed, preloadedOnly), [`L21 ${key("_cache")} 1`]);

  const direct = parseBatchDriver(
    `${preload}const OTHER_PATH := "res://src/core/other.gd"\nfunc _reset() -> void:\n\tPlanted.flag = Planted.DEFAULT\n\tvar hooks := load(OTHER_PATH)\n\thooks.reset_for_tests()\n`,
  );
  assert.deepEqual(direct.resets.get(rel).values.get("flag"), ["DEFAULT"]);
  assert.ok(direct.resets.get("src/core/other.gd").calls.has("reset_for_tests"));
  assert.deepEqual(found("static var flag := DEFAULT\n", direct), []);
  assert.deepEqual(found("static var flag := 3\n", direct), [`L21 ${key("flag")} 1`]);
});

test("L14 credits a reset made through a same-file call with a fixed argument", () => {
  const file = "sketches/core-loop/src/core/planted.gd";
  const rel = "src/core/planted.gd";
  const preload = 'const Planted := preload("res://src/core/planted.gd")\n';
  const driverOf = (body) => parseBatchDriver(`${preload}\nfunc _reset() -> void:\n${body}\n`);
  const calls = driverOf("\tPlanted.reset_for_tests()");
  const found = (text, driver = calls) =>
    lintL14(file, rel, text, driver).map((item) => `${item.rule} ${item.key} ${item.line}`);
  const key = (name) => `${file}:${name}`;

  const setter =
    "static var flow := 1.0\nstatic func reset_for_tests() -> void:\n\tset_calm(false)\nstatic func set_calm(on: bool) -> void:\n\tflow = 0.35 if on else 1.0\n";
  assert.deepEqual(found(setter), []);
  assert.deepEqual(found(setter.replace("set_calm(false)", "set_calm(true)")), [
    `L14 ${key("flow")} 1`,
  ]);
  assert.deepEqual(
    found(setter.replace("0.35 if on else 1.0", "2.0 if on else 1.0 if true else 0.5")),
    [],
  );
  assert.deepEqual(
    found(setter.replace("0.35 if on else 1.0", "2.0 if on else 0.5 if true else 1.0")),
    [`L14 ${key("flow")} 1`],
  );

  const passThrough =
    "static var last := 1.0\nstatic func reset_for_tests() -> void:\n\tpublish(1.0)\nstatic func publish(value: float) -> void:\n\tlast = value\n";
  assert.deepEqual(found(passThrough), []);
  assert.deepEqual(found(passThrough.replace("publish(1.0)", "publish(0.5)")), [
    `L14 ${key("last")} 1`,
  ]);
  assert.deepEqual(found(passThrough.replace("publish(1.0)", "publish(absf(1.0))")), [
    `L14 ${key("last")} 1`,
  ]);
  assert.deepEqual(found(passThrough.replace("publish(value: float)", "publish(other: float)")), [
    `L14 ${key("last")} 1`,
  ]);
  assert.deepEqual(
    found(passThrough.replace("\tpublish(1.0)", "\tpass"), driverOf("\tPlanted.publish(1.0)")),
    [`L14 ${key("last")} 1`],
  );
  const chained =
    "static var last := 1.0\nstatic func reset_for_tests() -> void:\n\tpair(b, 1.0)\nstatic func pair(a: float, b: float) -> void:\n\tlast = a\n";
  assert.deepEqual(found(chained), [`L14 ${key("last")} 1`]);
  const twoLevels = passThrough.replace(
    "\tpublish(1.0)\n",
    "\t_relay(1.0)\nstatic func _relay(v: float) -> void:\n\tpublish(v)\n",
  );
  assert.deepEqual(found(twoLevels), [`L14 ${key("last")} 1`]);

  const paramReassign =
    "static var _count := 0\nstatic func reset_for_tests() -> void:\n\t_zero(_count)\nstatic func _zero(n: int) -> void:\n\tn = 0\n";
  assert.deepEqual(found(paramReassign), [`L14 ${key("_count")} 1`]);
  const paramClear =
    "static var _cache := {}\nstatic func reset_for_tests() -> void:\n\t_wipe(_cache)\nstatic func _wipe(d: Dictionary) -> void:\n\td.clear()\n";
  assert.deepEqual(found(paramClear), []);
  assert.deepEqual(found(paramClear.replace("_wipe(_cache)", "_wipe(self._cache)")), []);
  const sameName = paramClear
    .replace("_wipe(d:", "_wipe(_cache:")
    .replace("\td.clear()", "\t_cache.clear()");
  assert.deepEqual(found(sameName), []);
  assert.deepEqual(found(sameName.replace("_wipe(_cache)\n", "_wipe(absf(1.0))\n")), [
    `L14 ${key("_cache")} 1`,
  ]);
  const shadowed =
    "static var _cache := {}\nstatic var _rows := {}\nstatic func reset_for_tests() -> void:\n\t_wipe(_rows)\nstatic func _wipe(_cache: Dictionary) -> void:\n\t_cache.clear()\n";
  assert.deepEqual(found(shadowed), [`L14 ${key("_cache")} 1`]);
  assert.deepEqual(
    found(shadowed.replace("_wipe(_cache:", "_wipe(d:").replace("\t_cache.clear()", "\td.clear()")),
    [`L14 ${key("_cache")} 1`],
  );
  assert.deepEqual(
    found(
      shadowed
        .replace("_wipe(_cache: Dictionary)", "_wipe(d: Dictionary, _cache := {})")
        .replace("\t_cache.clear()", "\td.clear()\n\t_cache.clear()"),
    ),
    [`L14 ${key("_cache")} 1`],
  );

  const innerClass =
    "static var last := 1.0\nclass Row:\n\tfunc publish(value: float, scale: float) -> void:\n\t\tpass\nstatic func reset_for_tests() -> void:\n\tpublish(1.0, 0.5)\nstatic func publish(scale: float, value: float) -> void:\n\tlast = value\n";
  assert.deepEqual(found(innerClass), [`L14 ${key("last")} 1`]);
  assert.deepEqual(found(innerClass.replace("publish(1.0, 0.5)", "publish(0.5, 1.0)")), []);

  const nested =
    "static var _paused := false\nstatic var flow := 1.0\nstatic func reset_for_tests() -> void:\n\t_paused = false\n\tset_calm(false)\nstatic func set_calm(on: bool) -> void:\n\tflow = 0.35 if _paused else 2.0 if on else 1.0\n";
  assert.deepEqual(found(nested), [`L14 ${key("flow")} 2`]);
});

test("L14 and L21 list no static lock beside a listed dictionary, and report a reset that replaces the lock", () => {
  const file = "sketches/core-loop/src/core/planted.gd";
  const rel = "src/core/planted.gd";
  const preload = 'const Planted := preload("res://src/core/planted.gd")\n';
  const registered = parseBatchDriver(
    `${preload}func _reset() -> void:\n\tPlanted.reset_for_tests()\n`,
  );
  const unregistered = parseBatchDriver("extends RefCounted\n");
  const found = (text, driver) =>
    lintL14(file, rel, text, driver).map((item) => `${item.rule} ${item.key} ${item.line}`);
  const key = (name) => `${file}:${name}`;
  const locks = [
    "static var _cache := {}",
    "static var _lock := Mutex.new()",
    "static var _gate: Semaphore = Semaphore.new()",
    '@warning_ignore("unused") static var _rw := RWLock.new()',
  ].join("\n");

  assert.deepEqual(found(`${locks}\n`, unregistered), [`L14 ${key("_cache")} 1`]);
  const resetOutside = `${locks}\nstatic func reset_for_tests() -> void:\n\tpass\n`;
  assert.deepEqual(found(resetOutside, registered), [`L14 ${key("_cache")} 1`]);
  const resetNamed = resetOutside.replace("\tpass", "\tif _cache:\n\t\t_cache.erase(1)");
  assert.deepEqual(found(resetNamed, registered), [`L21 ${key("_cache")} 1`]);
  const underLock = `${locks}\nstatic func reset_for_tests() -> void:\n\t_lock.lock()\n\t_cache.clear()\n\t_lock.unlock()\n`;
  assert.deepEqual(found(underLock, registered), []);
  assert.deepEqual(found(underLock, unregistered), [`L14 ${key("_cache")} 1`]);

  const replaced = underLock.replace(
    "\t_lock.unlock()\n",
    "\t_lock.unlock()\n\t_lock = Mutex.new()\n",
  );
  const out = lintL14(file, rel, replaced, registered);
  assert.deepEqual(
    out.map((item) => `${item.rule} ${item.key} ${item.line}`),
    [`L14 ${key("_lock")} 2`],
  );
  assert.match(
    out[0].message,
    /static lock _lock is replaced in a reset: keep the one lock, and in the reset take it, clear what it guards and release it/,
  );
  assert.deepEqual(found(replaced, unregistered), [
    `L14 ${key("_cache")} 1`,
    `L14 ${key("_lock")} 2`,
  ]);
  const byDriver = parseBatchDriver(
    `${preload}func _reset() -> void:\n\tPlanted.reset_for_tests()\n\tPlanted._gate = Semaphore.new()\n`,
  );
  assert.deepEqual(found(underLock, byDriver), [`L14 ${key("_gate")} 3`]);
  const throughHelper = underLock.replace(
    "\t_lock.unlock()\n",
    "\t_lock.unlock()\n\t_fresh()\nstatic func _fresh() -> void:\n\t_rw = RWLock.new()\n",
  );
  assert.deepEqual(found(throughHelper, registered), [`L14 ${key("_rw")} 4`]);
  assert.deepEqual(
    found(
      underLock.replace("\t_cache.clear()", "\tif _lock == null:\n\t\tpass\n\t_cache.clear()"),
      registered,
    ),
    [],
  );

  const untyped = "static var _lock: Mutex\nstatic func reset_for_tests() -> void:\n\tpass\n";
  assert.deepEqual(found(untyped, registered), [`L14 ${key("_lock")} 1`]);
  assert.deepEqual(found(untyped.replace("\tpass", "\t_lock = null"), registered), []);
  assert.deepEqual(found("static var _lock := make_lock()\n", unregistered), [
    `L14 ${key("_lock")} 1`,
  ]);
});

test("L21 fails when the batch driver holds no _reset() it can read", () => {
  const support = [
    {
      path: "sketches/core-loop/tests/a_test.gd",
      text: 'const H := preload("res://tests/support/h.gd")\nconst T := preload("res://tools/t.gd")\n',
    },
    { path: "sketches/core-loop/tests/support/h.gd", text: "extends RefCounted\n" },
  ];
  const tools = [{ path: "sketches/core-loop/tools/t.gd", text: "extends RefCounted\n" }];
  for (const text of [
    "",
    'const A := preload("res://src/core/a.gd")\n',
    "func _reset() -> void:\n\tpass\n",
  ]) {
    const out = lintPreloadedTestSupport(
      support,
      tools,
      "sketches/core-loop",
      parseBatchDriver(text),
    );
    assert.deepEqual(
      out.map((item) => `${item.rule} ${item.path}`),
      ["L21 sketches/core-loop/tools/test_batch_driver.gd"],
    );
    assert.match(out[0].message, /read no script reset in the batch driver's _reset\(\)/);
  }
  const live = parseBatchDriver(
    'const A := preload("res://src/core/a.gd")\nfunc _reset() -> void:\n\tA.reset_for_tests()\n',
  );
  assert.deepEqual(lintPreloadedTestSupport(support, tools, "sketches/core-loop", live), []);
});

test("L14 blocks a new unwired static var and fails when a registered file adds a second unreset static var", () => {
  const file = "sketches/core-loop/src/presentation/planted_craft_cache.gd";
  const rel = "src/presentation/planted_craft_cache.gd";
  const srcWithReset = [
    "extends RefCounted",
    "",
    "static var _leaked_cache := {}",
    "const SAFE := 1",
    "var inst := 0",
    "static func reset_for_tests() -> void:",
    "\t_leaked_cache.clear()",
    "",
  ].join("\n");
  const empty = parseBatchDriver("extends RefCounted\n");
  const bad = lintL14(file, rel, srcWithReset, empty, new Set());
  assert.equal(bad.length, 1);
  assert.equal(bad[0].rule, "L14");
  assert.equal(bad[0].line, 3);
  assert.match(bad[0].message, /_leaked_cache/);
  assert.match(bad[0].message, /sketches\/core-loop\/tools\/test_batch_driver\.gd _reset\(\)/);
  assert.match(bad[0].message, /clear _leaked_cache in the script's reset method/);

  const driverWithPath =
    'const Planted := preload("res://src/presentation/planted_craft_cache.gd")\nfunc _reset() -> void:\n\tPlanted.reset_for_tests()\n';
  const wired = parseBatchDriver(driverWithPath);
  assert.deepEqual(lintL14(file, rel, srcWithReset, wired, new Set()), []);

  const srcSecondLeak = [
    "extends RefCounted",
    "",
    "static var _leaked_cache := {}",
    "static var _second_leak := {}",
    "static func reset_for_tests() -> void:",
    "\t_leaked_cache.clear()",
    "",
  ].join("\n");
  const secondBad = lintL14(file, rel, srcSecondLeak, wired, new Set());
  assert.equal(secondBad.length, 1);
  assert.equal(secondBad[0].rule, "L14");
  assert.equal(secondBad[0].line, 4);
  assert.match(secondBad[0].message, /_second_leak/);
  assert.match(
    secondBad[0].message,
    /sketches\/core-loop\/tools\/test_batch_driver\.gd _reset\(\)/,
  );
  assert.match(secondBad[0].message, /clear _second_leak in the script's reset method/);

  const driverDirect = `${driverWithPath}\tPlanted._second_leak = {}\n`;
  assert.deepEqual(
    lintL14(file, rel, srcSecondLeak, parseBatchDriver(driverDirect), new Set()),
    [],
  );

  const baselined = new Set([`${rel}:_leaked_cache`]);
  assert.deepEqual(lintL14(file, rel, srcWithReset, empty, baselined), []);
  assert.deepEqual(
    lintL14(file, rel, "# static var _commented := {}\nvar ok := 1\n", empty, new Set()),
    [],
  );
});

test("L14 covers tools/ and tests/support/ libraries preloaded by tests (clean, failing, and live tree)", () => {
  const testFiles = [
    {
      path: "sketches/core-loop/tests/sample_test.gd",
      text: [
        'extends "res://tools/runner.gd"',
        'const Helper := preload("res://tests/support/helper.gd")',
        '# const Ignored := preload("res://tools/commented.gd")',
        "",
      ].join("\n"),
    },
    {
      path: "sketches/core-loop/tests/support/helper.gd",
      text: [
        "extends RefCounted",
        "static var _cached := {}",
        "static func reset_for_tests() -> void:",
        "\t_cached.clear()",
        "",
      ].join("\n"),
    },
  ];
  const toolFiles = [
    {
      path: "sketches/core-loop/tools/runner.gd",
      text: 'const Shared := preload("res://tools/shared_state.gd")\n',
    },
    {
      path: "sketches/core-loop/tools/shared_state.gd",
      text: [
        "extends RefCounted",
        "static var flag := false",
        "static func reset_for_tests() -> void:",
        "\tflag = false",
        "",
      ].join("\n"),
    },
    {
      path: "sketches/core-loop/tools/unused_tool.gd",
      text: "extends RefCounted\nstatic var unreached := 0\n",
    },
    {
      path: "sketches/core-loop/tools/commented.gd",
      text: "extends RefCounted\nstatic var commented_only := 0\n",
    },
  ];
  const reached = preloadedTestSupportFiles(testFiles, toolFiles, "sketches/core-loop");
  assert.deepEqual(
    reached.map((file) => file.rel),
    ["tests/support/helper.gd", "tools/runner.gd", "tools/shared_state.gd"],
  );

  const unwired = parseBatchDriver(
    'const Other := preload("res://src/core/other.gd")\nfunc _reset() -> void:\n\tOther.reset_for_tests()\n',
  );
  const failing = lintPreloadedTestSupport(testFiles, toolFiles, "sketches/core-loop", unwired);
  assert.deepEqual(
    failing.map((item) => item.key),
    [
      "sketches/core-loop/tests/support/helper.gd:_cached",
      "sketches/core-loop/tools/shared_state.gd:flag",
    ],
  );

  const wired = parseBatchDriver(
    [
      'const Helper := preload("res://tests/support/helper.gd")',
      'const Shared := preload("res://tools/shared_state.gd")',
      "func _reset() -> void:",
      "\tHelper.reset_for_tests()",
      "\tShared.reset_for_tests()",
      "",
    ].join("\n"),
  );
  assert.deepEqual(lintPreloadedTestSupport(testFiles, toolFiles, "sketches/core-loop", wired), []);

  const noTools = lintPreloadedTestSupport(testFiles, [], "sketches/core-loop", wired);
  assert.deepEqual(
    noTools.map((item) => `${item.rule} ${item.path}`),
    ["L14 sketches/core-loop/tools"],
  );
  assert.match(noTools[0].message, /sketches\/core-loop\/tools/);

  const noSupport = lintPreloadedTestSupport(
    [testFiles[0]],
    toolFiles,
    "sketches/core-loop",
    wired,
  );
  assert.deepEqual(
    noSupport.map((item) => `${item.rule} ${item.path}`),
    ["L14 sketches/core-loop/tests/support"],
  );
  assert.match(noSupport[0].message, /sketches\/core-loop\/tests\/support/);

  const neither = lintPreloadedTestSupport(
    [{ path: "sketches/core-loop/tests/plain_test.gd", text: "extends SceneTree\n" }],
    toolFiles,
    "sketches/core-loop",
    wired,
  );
  assert.deepEqual(
    neither.map((item) => `${item.rule} ${item.path}`),
    ["L14 sketches/core-loop/tools", "L14 sketches/core-loop/tests/support"],
  );

  const liveDriver = readFileSync(path.join(sketchDir, "tools", "test_batch_driver.gd"), "utf8");
  const live = parseBatchDriver(liveDriver);
  for (const rel of [
    "tools/bot_profile.gd",
    "tools/skill_band.gd",
    "tools/traversal_line.gd",
    "tools/bot_fairness.gd",
    "tests/support/content_registry.gd",
    "tests/support/cosmetic_art.gd",
    "tests/support/teardown_noise.gd",
  ]) {
    assert.ok(live.refs.has(rel), `expected ${rel} in driver refs`);
    assert.ok(
      live.resets.get(rel).calls.has("reset_for_tests"),
      `expected _reset() to reset ${rel}`,
    );
  }
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L14");
  const toolOrSupport = raw
    .map((item) => item.key)
    .filter(
      (key) =>
        key.startsWith("sketches/core-loop/tools/") ||
        key.startsWith("sketches/core-loop/tests/support/"),
    )
    .sort();
  assert.deepEqual(toolOrSupport, []);
});

test("L15 passes the checked-out core-loop tests tree against baseline and blocks a second 60 Hz literal in find_in_fight_test.gd", () => {
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  assert.ok(Object.keys(baseline.L15).length > 0);
  assert.equal(baseline.L15["sketches/core-loop/tests/find_in_fight_test.gd"], 1);
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L15");
  assert.deepEqual(
    applyBaseline(raw, { L15: baseline.L15 }, () => true),
    [],
  );
  const findRel = "tests/find_in_fight_test.gd";
  const findPath = `sketches/core-loop/${findRel}`;
  const findText = readFileSync(path.join(sketchDir, findRel), "utf8");
  const regressed = `${findText}\nconst REGRESSED_FRAMES := int(ScreenBusy.FIND_HOLD * 60.0)\n`;
  const bad = applyBaseline(
    lintL15(findPath, findRel, regressed),
    { L15: { [findPath]: 1 } },
    () => true,
  );
  assert.equal(bad.length, 2);
  assert.match(bad[0].message, /Engine\.physics_ticks_per_second/);
  assert.match(bad[0].message, /2 in this file, baseline 1/);
});

test("L15 blocks hardcoded 60 Hz physics frame math and passes Engine.physics_ticks_per_second", () => {
  const file = "sketches/core-loop/tests/planted_find_in_fight_test.gd";
  const rel = "tests/planted_find_in_fight_test.gd";
  const badSrc = [
    "extends SceneTree",
    "const FIND_FRAMES := int(ScreenBusy.FIND_HOLD * 60.0)",
    "const DT := 1.0 / 60.0",
    "const STEP := 1.0 / 60",
    "func _wait() -> void:",
    "\tawait physics_frame",
    "",
  ].join("\n");
  const bad = lintL15(file, rel, badSrc, {});
  assert.deepEqual(
    bad.map((item) => `${item.rule} ${item.line}`),
    ["L15 2", "L15 3", "L15 4"],
  );
  assert.match(bad[0].message, /Engine\.physics_ticks_per_second/);

  const goodSrc = [
    "extends SceneTree",
    "func _frames_for(seconds: float) -> int:",
    "\treturn int(ceil(seconds * Engine.physics_ticks_per_second))",
    "func _wait() -> void:",
    "\tvar dt := 1.0 / float(Engine.physics_ticks_per_second)",
    "\tawait physics_frame",
    "",
  ].join("\n");
  assert.deepEqual(lintL15(file, rel, goodSrc, {}), []);

  const nonPhysics = "extends SceneTree\nconst DT := 1.0 / 60.0\nfunc _run():\n\tpass\n";
  assert.deepEqual(lintL15(file, rel, nonPhysics, {}), []);

  assert.deepEqual(lintL15(file, rel, badSrc, { [rel]: 3 }), []);
  assert.deepEqual(lintL15(file, rel, badSrc, { [rel]: 4 }), []);
  const ratcheted = lintL15(file, rel, badSrc, { [rel]: 2 });
  assert.equal(ratcheted.length, 3);
  assert.match(ratcheted[0].message, /Engine\.physics_ticks_per_second/);
  assert.match(ratcheted[0].message, /L15 baseline allows 2/);
});

test("L16 extracts edges from preload, load, extends, path constants, data rows and class_name, and skips self, prefixes, strings and comments", () => {
  const files = [
    {
      path: "sketches/core-loop/src/a/entry.gd",
      text: [
        'extends "res://src/a/base.gd"',
        'const PRE := preload("res://src/a/preloaded.gd")',
        'const PATH := "res://src/a/const_ref.gd"',
        'const ROWS := [{"script": "res://src/a/row_ref.gd"}]',
        'const SELF := "res://src/a/entry.gd"',
        'const UID := "res://src/a/b.gd.uid"',
        'const OTHER := "res://src/a/bb.gd"',
        'const LABEL := "NamedClass inside string"',
        'const DOC := """',
        "NamedClass inside triple-quoted string",
        '"""',
        "# NamedClass in full comment",
        "func _run() -> void:",
        '\tvar dyn = load("res://src/a/loaded.gd")',
        "\tvar ok := NamedClass.make() # OtherClass in inline comment",
        "\tvar near := NamedClassExtra.make()",
        "",
      ].join("\n"),
    },
    { path: "sketches/core-loop/src/a/base.gd", text: "extends RefCounted\n" },
    { path: "sketches/core-loop/src/a/preloaded.gd", text: "extends RefCounted\n" },
    { path: "sketches/core-loop/src/a/loaded.gd", text: "extends RefCounted\n" },
    { path: "sketches/core-loop/src/a/const_ref.gd", text: "extends RefCounted\n" },
    { path: "sketches/core-loop/src/a/row_ref.gd", text: "extends RefCounted\n" },
    { path: "sketches/core-loop/src/a/b.gd", text: "extends RefCounted\n" },
    { path: "sketches/core-loop/src/a/bb.gd", text: "extends RefCounted\n" },
    {
      path: "sketches/core-loop/src/a/named.gd",
      text: "class_name NamedClass\nextends RefCounted\nstatic func make():\n\treturn NamedClass.new()\n",
    },
    {
      path: "sketches/core-loop/src/a/other.gd",
      text: "class_name OtherClass\nextends RefCounted\n",
    },
    {
      path: "sketches/core-loop/src/a/only_string.gd",
      text: "const TEXT := \"NamedClass\"\nconst SINGLE := 'NamedClass'\n",
    },
  ];
  const graph = buildScriptGraph(files);
  assert.deepEqual(graph.get("sketches/core-loop/src/a/entry.gd"), [
    "sketches/core-loop/src/a/base.gd",
    "sketches/core-loop/src/a/bb.gd",
    "sketches/core-loop/src/a/const_ref.gd",
    "sketches/core-loop/src/a/loaded.gd",
    "sketches/core-loop/src/a/named.gd",
    "sketches/core-loop/src/a/preloaded.gd",
    "sketches/core-loop/src/a/row_ref.gd",
  ]);
  assert.deepEqual(graph.get("sketches/core-loop/src/a/named.gd"), []);
  assert.deepEqual(graph.get("sketches/core-loop/src/a/only_string.gd"), []);
});

test("L16 stronglyConnectedComponents finds 2-loop, 3-loop, acyclic tree, two separate loops and deep chains iteratively", () => {
  const cyclesOf = (graph) =>
    stronglyConnectedComponents(graph).filter((component) => component.length >= 2);

  const twoLoop = new Map([
    ["a", ["b"]],
    ["b", ["a"]],
  ]);
  assert.deepEqual(cyclesOf(twoLoop), [["a", "b"]]);

  const threeLoop = new Map([
    ["a", ["b"]],
    ["b", ["c"]],
    ["c", ["a"]],
  ]);
  assert.deepEqual(cyclesOf(threeLoop), [["a", "b", "c"]]);

  const tree = new Map([
    ["root", ["left", "right"]],
    ["left", ["leaf1", "leaf2"]],
    ["right", ["leaf3"]],
    ["leaf1", []],
    ["leaf2", []],
    ["leaf3", []],
  ]);
  assert.deepEqual(cyclesOf(tree), []);
  assert.equal(stronglyConnectedComponents(tree).length, 6);

  const twoLoops = new Map([
    ["a", ["b"]],
    ["b", ["a", "c"]],
    ["c", ["d"]],
    ["d", ["e"]],
    ["e", ["c"]],
  ]);
  assert.deepEqual(cyclesOf(twoLoops), [
    ["c", "d", "e"],
    ["a", "b"],
  ]);

  const deepChain = new Map();
  for (let i = 0; i < 4000; i++) {
    deepChain.set(`n${i}`, i + 1 < 4000 ? [`n${i + 1}`] : []);
  }
  assert.deepEqual(cyclesOf(deepChain), []);
  assert.equal(stronglyConnectedComponents(deepChain).length, 4000);
});

test("L16 reports one finding per file in a cycle with size and in-loop neighbours, and ratchets through the baseline", () => {
  const files = [
    {
      path: "sketches/core-loop/src/a.gd",
      text: 'const B := preload("res://src/b.gd")\nconst C := preload("res://src/c.gd")\nconst D := preload("res://src/d.gd")\nconst E := preload("res://src/e.gd")\nconst LEAF := preload("res://src/leaf.gd")\n',
    },
    { path: "sketches/core-loop/src/b.gd", text: 'const A := preload("res://src/a.gd")\n' },
    { path: "sketches/core-loop/src/c.gd", text: 'const A := preload("res://src/a.gd")\n' },
    { path: "sketches/core-loop/src/d.gd", text: 'const A := preload("res://src/a.gd")\n' },
    { path: "sketches/core-loop/src/e.gd", text: 'const A := preload("res://src/a.gd")\n' },
    { path: "sketches/core-loop/src/leaf.gd", text: "extends RefCounted\n" },
  ];
  const findings = lintL16(files);
  assert.deepEqual(
    findings.map((item) => item.path),
    [
      "sketches/core-loop/src/a.gd",
      "sketches/core-loop/src/b.gd",
      "sketches/core-loop/src/c.gd",
      "sketches/core-loop/src/d.gd",
      "sketches/core-loop/src/e.gd",
    ],
  );
  assert.match(
    findings[0].message,
    /5-file script dependency cycle \(depends on src\/b\.gd, src\/c\.gd, src\/d\.gd \(\+1 more\)\)/,
  );
  assert.ok(!findings[0].message.includes("src/leaf.gd"));

  const baseline = {
    L16: [
      "sketches/core-loop/src/a.gd",
      "sketches/core-loop/src/b.gd",
      "sketches/core-loop/src/c.gd",
      "sketches/core-loop/src/d.gd",
      "sketches/core-loop/src/leaf.gd",
    ],
  };
  const after = applyBaseline(findings, baseline, () => true);
  assert.deepEqual(
    after.map((item) => `${item.rule} ${item.path}`),
    ["L16 sketches/core-loop/src/e.gd", "BASELINE sketches/core-loop/src/leaf.gd"],
  );
  assert.match(after[1].message, /L16 no longer offends: remove from baseline/);
});

const layerTree = (texts) =>
  Object.entries(texts).map(([rel, text]) => ({ path: `sketches/core-loop/src/${rel}`, text }));

test("the layer report counts pairs between directories, the upward pairs of an order, the files that carry them and the fewest over every order", () => {
  const files = layerTree({
    "low/a.gd":
      'const T := preload("res://src/top/t.gd")\nconst U := preload("res://src/top/u.gd")\n',
    "low/b.gd":
      'const T := preload("res://src/top/t.gd")\nconst A := preload("res://src/low/a.gd")\n',
    "top/t.gd": "class_name TopThing\nextends RefCounted\n",
    "top/u.gd": 'const B := preload("res://src/low/b.gd")\n',
    "game.gd": "var t := TopThing.new()\n",
  });
  const report = layerReport(files, parseLayerOrder("low,top,game.gd"));
  assert.equal(report.ok, true);
  assert.deepEqual(report.lines, [
    "layer order, bottom first: low < top < game.gd",
    "5 scripts, 6 dependencies; each cell counts the pairs of files where a file in the row's directory depends on a file in the column's",
    "from \\ to low       top       game.gd",
    "low                 3",
    "top       1",
    "game.gd             1",
    "upward pairs: 3 in 2 files; the files with the most:",
    "    2 src/low/a.gd",
    "    1 src/low/b.gd",
    "fewest upward pairs over every order of these 3 layers: 1, top < low < game.gd",
  ]);
  assert.match(
    layerReport(files, parseLayerOrder("low+top,game.gd")).lines.at(-2),
    /^upward pairs: 0 in 0 files/,
  );
  const ten = Array.from({ length: 10 }, (_, index) => `d${index}`);
  assert.equal(
    layerReport(
      layerTree(Object.fromEntries(ten.map((dir) => [`${dir}/x.gd`, "extends RefCounted\n"]))),
      ten.map((dir) => [dir]),
    ).lines.at(-1),
    "10 layers are too many to try every order; name 9 or fewer",
  );
});

test("the layer report fails on an empty read, a directory the order leaves out and a name the tree lacks, and refuses a malformed order", () => {
  assert.deepEqual(layerReport([], [["core"]]), {
    ok: false,
    lines: [
      "read no scripts under src/, so there is nothing to measure",
      "the order names core, which holds no script",
    ],
  });
  const files = layerTree({
    "low/a.gd": "extends RefCounted\n",
    "top/t.gd": "extends RefCounted\n",
  });
  assert.deepEqual(layerReport(files, [["low"], ["gone"]]), {
    ok: false,
    lines: ["src/top is in no layer of the order", "the order names gone, which holds no script"],
  });
  assert.throws(() => parseLayerOrder("low,,top"), /name each layer's directories/);
  assert.throws(() => parseLayerOrder("low,top+"), /name each layer's directories/);
  assert.throws(() => parseLayerOrder("low,top,low"), /low is named twice/);
  assert.equal(parseLintArgs(["--layers"]).layers, LAYERS);
  assert.deepEqual(parseLintArgs(["--layers", "--sketch", "core-loop"]), {
    sketch: "core-loop",
    writeBaseline: false,
    base: null,
    layers: LAYERS,
  });
  assert.deepEqual(parseLintArgs(["--layers", "a,b+c"]).layers, [["a"], ["b", "c"]]);
});

const l20Src = "sketches/core-loop/src";
const l20Up = `${l20Src}/core/low.gd -> ${l20Src}/ui/high.gd`;
const l20Tree = (texts) =>
  layerTree({
    ...Object.fromEntries(
      LAYERS.flat().map((dir) => [
        dir.endsWith(".gd") ? dir : `${dir}/stub.gd`,
        "extends RefCounted\n",
      ]),
    ),
    ...texts,
  });

test("L20 fails an upward load that is not listed, naming both files, both layers, the record and the ways out", () => {
  const files = l20Tree({
    "core/low.gd": 'extends RefCounted\n\nconst HIGH := preload("res://src/ui/high.gd")\n',
    "ui/high.gd": "extends RefCounted\n",
  });
  const findings = lintL20(files);
  assert.deepEqual(
    findings.map((item) => `${item.rule} ${item.path} ${item.key}`),
    [`L20 ${l20Src}/core/low.gd ${l20Up}`],
  );
  assert.equal(
    formatFinding(applyBaseline(findings, { L20: [] }, () => true)[0]),
    `L20 ${l20Src}/core/low.gd:3 loads src/ui/high.gd, a script in a higher layer: core is layer 1 and ui is layer 8 (adr/TADR-014-source-layer-order.md).\n    Hand the value or a callable in from the script above, move a pure data file down to core, or move the fact to its owner in core; never list the pair`,
  );
  assert.deepEqual(
    applyBaseline(findings, { L20: [l20Up] }, () => true),
    [],
  );
  assert.deepEqual(baselineFrom(findings).L20, [l20Up]);
  assert.throws(
    () => lintL20(files, new Map(buildScriptGraph(files))),
    /L20 has no line for the load/,
  );
});

test("L20 fails a listed pair that no longer points up and asks for its entry to be removed", () => {
  const files = l20Tree({
    "core/low.gd": "extends RefCounted\n",
    "ui/high.gd": 'const LOW := preload("res://src/core/low.gd")\n',
  });
  assert.deepEqual(lintL20(files), []);
  assert.deepEqual(
    applyBaseline(lintL20(files), { L20: [l20Up] }, () => true).map((item) => formatFinding(item)),
    [`BASELINE ${l20Src}/core/low.gd:1 L20 (${l20Up}) no longer offends: remove from baseline`],
  );
});

test("L20 fails a script in a directory with no layer, and the list cannot excuse it", () => {
  const files = l20Tree({
    "camp/hub.gd": 'const LOW := preload("res://src/core/low.gd")\n',
    "core/low.gd": "extends RefCounted\n",
  });
  const findings = lintL20(files);
  assert.deepEqual(
    findings.map((item) => formatFinding(item)),
    [
      `L20 ${l20Src}/camp/hub.gd:1 src/camp is in no layer; place it in LAYERS in scripts/sketch-lint.mjs and in adr/TADR-014-source-layer-order.md before it can land`,
    ],
  );
  assert.deepEqual(baselineFrom(findings).L20, []);
  assert.equal(
    applyBaseline(findings, { L20: [`${l20Src}/camp/hub.gd`] }, () => true).filter(
      (item) => item.rule === "L20",
    ).length,
    1,
  );
  assert.equal(
    lintL20(l20Tree({ "loose.gd": "extends Node\n" }))[0].message.split(";")[0],
    "src/loose.gd is in no layer",
  );
});

test("L20 passes loads inside one layer, between the peers of a shared layer, and downward", () => {
  const files = l20Tree({
    "combat/a.gd":
      'const B := preload("res://src/combat/b.gd")\nconst LOW := preload("res://src/core/low.gd")\n',
    "combat/b.gd": 'const A := preload("res://src/combat/a.gd")\n',
    "core/low.gd": "class_name LowThing\nextends RefCounted\n",
    "ui/high.gd": "var low := LowThing.new()\n",
    "game.gd": 'const DEV := preload("res://src/dev/console.gd")\n',
    "dev/console.gd":
      'const GAME := preload("res://src/game.gd")\nconst UI := preload("res://src/ui/high.gd")\n',
    "boot/boot.gd": 'const DEV := preload("res://src/dev/console.gd")\n',
  });
  assert.equal(buildScriptGraph(files).get(`${l20Src}/dev/console.gd`).length, 2);
  assert.deepEqual(lintL20(files), []);
});

test("L20 fails a layer name that holds no script, and the list cannot excuse it", () => {
  const files = layerTree({
    "core/low.gd": "extends RefCounted\n",
    "ui/high.gd": "extends Node\n",
  });
  const findings = lintL20(files, buildScriptGraph(files), [["core"], ["gone"], ["ui"]]);
  assert.deepEqual(
    findings.map((item) => formatFinding(item)),
    [
      `L20 ${l20Src}/gone:1 LAYERS names gone, which holds no script; take it out of LAYERS in scripts/sketch-lint.mjs and adr/TADR-014-source-layer-order.md, or restore its scripts`,
    ],
  );
  assert.deepEqual(baselineFrom(findings).L20, []);
  assert.equal(applyBaseline(findings, { L20: [] }, () => true).length, 1);
  assert.deepEqual(
    lintL20(files)
      .map((item) => item.path)
      .sort(),
    LAYERS.flat()
      .filter((dir) => dir !== "core" && dir !== "ui")
      .map((dir) => `${l20Src}/${dir}`)
      .sort(),
  );
});

const recordLayers = (text) => {
  const section = text.split("\n## The order\n")[1]?.split("\n## ")[0] ?? "";
  return section
    .split("\n")
    .filter((line) => /^\| \d+ \|/.test(line))
    .map((line) => [...line.split("|")[2].matchAll(/`([^`]+)`/g)].map((match) => match[1]).sort());
};

test("the layer order written in TADR-014 is the order L20 holds in LAYERS", () => {
  const record = readFileSync(
    new URL("../adr/TADR-014-source-layer-order.md", import.meta.url),
    "utf8",
  );
  const written = recordLayers(record);
  assert.ok(
    written.length > 0,
    "read no rows of the order table in adr/TADR-014-source-layer-order.md",
  );
  assert.deepEqual(
    written,
    LAYERS.map((layer) => [...layer].sort()),
    "the order table in adr/TADR-014-source-layer-order.md and LAYERS in scripts/sketch-lint.mjs disagree",
  );
  const swapped = record
    .replace("| 4 | `combat` |", "| 4 | `boss` |")
    .replace("| 5 | `boss` |", "| 5 | `combat` |");
  assert.notEqual(swapped, record);
  assert.notDeepEqual(recordLayers(swapped), written);
  assert.deepEqual(recordLayers(record.replace("\n## The order\n", "\n## Order\n")), []);
});

test("L20 fails when it reads no scripts", () => {
  assert.deepEqual(
    lintL20([]).map((item) => formatFinding(item)),
    [
      "L20 sketches/core-loop/src:1 read no scripts under src/, so L20 checked nothing; run the lint from a full checkout",
    ],
  );
});

test("L20 passes the checked-out tree against its list, which the write command writes in a stable order, and fails when one entry is removed", () => {
  const baselineFile = new URL("./sketch-lint.baseline.json", import.meta.url);
  const committed = readFileSync(baselineFile, "utf8");
  const baseline = JSON.parse(committed);
  assert.equal(baselineText(baseline), committed);
  assert.deepEqual(LAYERS.flat().sort(), [
    "boot",
    "boss",
    "build",
    "combat",
    "core",
    "dev",
    "experimental",
    "game.gd",
    "movement",
    "presentation",
    "ui",
    "world",
  ]);
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L20");
  assert.ok(raw.length > 0);
  assert.deepEqual(baselineFrom(raw).L20, baseline.L20);
  assert.deepEqual(
    applyBaseline(raw, { L20: baseline.L20 }, () => true),
    [],
  );
  const dropped = baseline.L20.find((key) => key.startsWith(`${l20Src}/core/run_state.gd -> `));
  assert.ok(dropped);
  assert.deepEqual(
    applyBaseline(raw, { L20: baseline.L20.filter((key) => key !== dropped) }, () => true).map(
      (item) => `${item.rule} ${item.key}`,
    ),
    [`L20 ${dropped}`],
  );
});

const l23Core = "sketches/core-loop/src/core";

test("L23 fails a script under src/core that names a screen or drawing class as a type, a constructor, a base class, a static call or a type test", () => {
  const forms = {
    "constructor.gd": "var theme := Theme.new()",
    "type.gd": "var box: StyleBoxFlat",
    "base.gd": "extends Control",
    "static.gd": "var tex := ImageTexture.create_from_image(img)",
    "test.gd": "func pick(node: Node) -> bool:\n\treturn node is Label",
    "returns.gd": "static func ring() -> TorusMesh:\n\treturn null",
    "typed_array.gd": "var rows: Array[VBoxContainer] = []",
    "cast.gd": "var layer = node as CanvasLayer",
    "builder.gd": "var tool := SurfaceTool.new()",
  };
  const files = Object.entries(forms).map(([name, text]) => ({
    path: `${l23Core}/${name}`,
    text: `extends RefCounted\n${text}\n`,
  }));
  files[2].text = `${forms["base.gd"]}\n`;
  assert.deepEqual(
    lintL23(files).map((item) => `${item.path.slice(l23Core.length + 1)}:${item.line}`),
    [
      "constructor.gd:2",
      "type.gd:2",
      "base.gd:1",
      "static.gd:2",
      "test.gd:3",
      "returns.gd:2",
      "typed_array.gd:2",
      "cast.gd:2",
      "builder.gd:2",
    ],
  );
  const [first] = lintL23(files);
  assert.equal(first.rule, "L23");
  assert.equal(
    first.message,
    "names Theme, which only screen or drawing code needs; src/core holds the facts and the state every part of the game shares (adr/TADR-014-source-layer-order.md).\n    Move the script up to presentation or ui, or build the thing there and hand in what it needs; never list the file",
  );
});

test("L23 fails a script under src/core that builds a MeshInstance3D or a material, and passes the same classes named only as a type or a type test", () => {
  const built = [
    "var node := MeshInstance3D.new()",
    "var mat := StandardMaterial3D .new()",
    "var mat := ORMMaterial3D.new()",
    "var mat := ShaderMaterial.new()",
    "var mat := CanvasItemMaterial.new()",
    "var mat := ParticleProcessMaterial.new()",
    "var mat := FogMaterial.new()",
    "var sky := ProceduralSkyMaterial.new()",
  ];
  const files = built.map((text, at) => ({
    path: `${l23Core}/built_${at}.gd`,
    text: `extends RefCounted\n${text}\n`,
  }));
  assert.deepEqual(
    lintL23(files).map((item) => item.message.split(", which")[0]),
    [
      "names MeshInstance3D.new()",
      "names StandardMaterial3D.new()",
      "names ORMMaterial3D.new()",
      "names ShaderMaterial.new()",
      "names CanvasItemMaterial.new()",
      "names ParticleProcessMaterial.new()",
      "names FogMaterial.new()",
      "names ProceduralSkyMaterial.new()",
    ],
  );
  assert.deepEqual(
    lintL23([
      {
        path: `${l23Core}/kinds.gd`,
        text: 'extends RefCounted\nvar node: MeshInstance3D\nvar mat: StandardMaterial3D = null\nvar phys := PhysicsMaterial.new()\nconst NOTE := "MeshInstance3D.new()"\n# ShaderMaterial.new()\nfunc ok(r) -> bool:\n\treturn r is MeshInstance3D or r is ShaderMaterial\n',
      },
    ]),
    [],
  );
});

test("L23 passes a colour constant, a plain data table, class names in strings and comments, the classes it leaves out, and scripts outside src/core", () => {
  const files = [
    {
      path: `${l23Core}/palette.gd`,
      text: 'extends RefCounted\nconst AMBER := Color(1.0, 0.72, 0.2)\nconst TINTS := {"panel": Color.WHITE}\n',
    },
    {
      path: `${l23Core}/table.gd`,
      text: 'extends RefCounted\nconst ROWS := [{"id": "label", "name": "Label", "size": Vector2(4, 2)}]\nvar _label := ""\nvar _panel_count := 0\n',
    },
    {
      path: `${l23Core}/quoted.gd`,
      text: 'extends RefCounted\n# builds a Theme and a Label\nconst NOTE := """\nA Control and a Panel\n"""\nvar kind := "CanvasLayer"\nfunc f(n: Node) -> Array:\n\treturn n.find_children("*", "Label")\n',
    },
    {
      path: `${l23Core}/facts.gd`,
      text: "extends RefCounted\nvar pad: InputEventJoypadButton\nvar mouse: InputEventMouseButton\nfunc ok(r) -> bool:\n\treturn r is MeshInstance3D or r is StandardMaterial3D or r is Texture2D or r is Image\n",
    },
    {
      path: "sketches/core-loop/src/ui/hud.gd",
      text: "extends Control\nvar label := Label.new()\n",
    },
  ];
  assert.deepEqual(lintL23(files), []);
});

test("L23 fails when it reads no script under src/core", () => {
  for (const files of [
    [],
    [{ path: "sketches/core-loop/src/ui/hud.gd", text: "extends Control\n" }],
  ])
    assert.deepEqual(
      lintL23(files).map((item) => formatFinding(item)),
      [
        "L23 sketches/core-loop/src/core:1 read no scripts under src/core, so L23 checked nothing; run the lint from a full checkout",
      ],
    );
});

test("L23 passes the checked-out tree against its list, which holds the one core script that builds or reads screen and drawing objects", () => {
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L23");
  assert.deepEqual(baselineFrom(raw).L23, [`${l23Core}/word_budget.gd`]);
  assert.deepEqual(baseline.L23, baselineFrom(raw).L23);
  assert.deepEqual(
    applyBaseline(raw, { L23: baseline.L23 }, () => true),
    [],
  );
  assert.deepEqual(
    applyBaseline(
      [...raw, { ...raw[0], path: `${l23Core}/palette.gd` }],
      { L23: baseline.L23 },
      () => true,
    ).map((item) => `${item.rule} ${item.path}`),
    [`L23 ${l23Core}/palette.gd`],
  );
});

const l26Src = "sketches/core-loop/src";
const l26Tool = { path: "sketches/core-loop/tools/probe.gd", text: "extends SceneTree\n" };
const l26Shared = {
  path: `${l26Src}/core/shared.gd`,
  text: "class_name Shared\nextends RefCounted\n",
};
const l26Copy = (name, owner) =>
  `${name}() only hands its arguments to ${owner}; call that from the callers and delete this copy`;

test("L26 flags a static or private function whose one call hands its arguments to the same name on another script, and passes bound, reordered, renamed, string-bound, public-instance, super, dictionary, member, engine-callback and inner-class calls", () => {
  const planted = {
    path: `${l26Src}/ui/planted.gd`,
    text: [
      "extends Control",
      'const Owner := preload("res://src/core/owner.gd")',
      'const Scene := preload("res://src/ui/planted.tscn")',
      'const ROWS := {"a": 1}',
      "var helper = null",
      "",
      "static func of(id: String) -> Dictionary:",
      "\treturn Owner.of(id)",
      "",
      "static func paint(",
      "\tnode: Node,",
      "\tcolour: Color = Color(1, 1, 1)",
      ") -> void:",
      "\tOwner.paint(node, colour)",
      "",
      "static func size_of(a): return Owner.size_of(a)",
      "",
      "func _row(id: String) -> Dictionary:",
      "\t# the row",
      "\treturn Owner.row(id)",
      "",
      "static func shared(a, b): return Shared.shared(a, b)",
      "",
      '@warning_ignore("unused_parameter") static func noted(a): return Owner.noted(a)',
      "",
      "static func bound(stage): return Owner.bound(ROWS, stage)",
      "static func swapped(a, b): return Owner.swapped(b, a)",
      "static func renamed(a): return Owner.other(a)",
      "func contract(a): return Owner.contract(a)",
      "static func has(id): return ROWS.has(id)",
      "func _held(a): return helper.held(a)",
      "func _set_tint(c): super._set_tint(c)",
      "static func twice(a):",
      "\tOwner.twice(a)",
      "\treturn a",
      "static func more(a): return Owner.more(a) + 1",
      "static func instantiate(): return Scene.instantiate()",
      'static func parts() -> Array: return Owner.parts("x")',
      'static func bound_text(a): return Owner.bound_text(a, "x")',
      'const Keys := preload("res://src/core/keys.gd")',
      "func _input(event): Keys.input(event)",
      'static func joined(a, sep := ", "): return Owner.joined(a, sep)',
      "class Stand:",
      "\tstatic func stood(id): return Owner.stood(id)",
      "",
    ].join("\n"),
  };
  const found = lintL26([l26Shared, planted], [l26Tool]);
  assert.deepEqual(
    found.map((item) => formatFinding(item)),
    [
      [7, "of", "Owner.of()"],
      [10, "paint", "Owner.paint()"],
      [16, "size_of", "Owner.size_of()"],
      [18, "_row", "Owner.row()"],
      [22, "shared", "Shared.shared()"],
      [24, "noted", "Owner.noted()"],
      [42, "joined", "Owner.joined()"],
    ].map(([line, name, owner]) => `L26 ${planted.path}:${line} ${l26Copy(name, owner)}`),
  );
  assert.deepEqual(baselineFrom(found).L26, [
    `${planted.path}:_row`,
    `${planted.path}:joined`,
    `${planted.path}:noted`,
    `${planted.path}:of`,
    `${planted.path}:paint`,
    `${planted.path}:shared`,
    `${planted.path}:size_of`,
  ]);
  assert.deepEqual(
    lintL26([planted], [l26Tool]).map((item) => item.key.split(":").at(-1)),
    ["of", "paint", "size_of", "_row", "noted", "joined"],
  );
});

test("L26 fails when it reads no script under src or no script under tools, each on its own", () => {
  const none = (dir) =>
    `L26 ${l26Src.replace("/src", `/${dir}`)}:1 read no scripts under ${dir}/, so L26 checked nothing; run the lint from a full checkout`;
  assert.deepEqual(
    lintL26([], []).map((item) => formatFinding(item)),
    [none("src"), none("tools")],
  );
  assert.deepEqual(
    lintL26([], [l26Tool]).map((item) => formatFinding(item)),
    [none("src")],
  );
  assert.deepEqual(
    lintL26([l26Shared], []).map((item) => formatFinding(item)),
    [none("tools")],
  );
  assert.deepEqual(baselineFrom(lintL26([], [])).L26, []);
  assert.equal(applyBaseline(lintL26([], []), { L26: [] }, () => true).length, 2);
});

test("L26 passes the checked-out tree against its list of today's forwarding copies, fails a new one, and its list may not grow", () => {
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L26");
  assert.ok(raw.length > 0, "lintSketch reported no L26 finding, so this test checked nothing");
  assert.deepEqual(baselineFrom(raw).L26, baseline.L26);
  assert.deepEqual(
    applyBaseline(raw, { L26: baseline.L26 }, () => true),
    [],
  );
  const planted = { ...raw[0], key: `${raw[0].path}:planted_copy` };
  assert.deepEqual(
    applyBaseline([...raw, planted], { L26: baseline.L26 }, () => true),
    [planted],
  );
  const [fixed] = baseline.L26;
  assert.deepEqual(
    applyBaseline(
      raw.filter((item) => item.key !== fixed),
      { L26: baseline.L26 },
      () => true,
    ).map((item) => formatFinding(item)),
    [`BASELINE ${fixed.split(":")[0]}:1 L26 (${fixed}) no longer offends: remove from baseline`],
  );
  const grown = baselineGrowth(
    { L26: baseline.L26 },
    { L26: [...baseline.L26, `${l26Src}/x.gd:y`] },
  );
  assert.deepEqual(
    grown.map((item) => item.rule),
    ["BASELINE"],
  );
  assert.match(
    grown[0].message,
    new RegExp(
      `^L26 list grew from ${baseline.L26.length} to ${baseline.L26.length + 1} entries \\(new: ${l26Src}/x\\.gd:y\\)`,
    ),
  );
});

const l27Src = "sketches/core-loop/src";

test("L27 fails a script under src/movement, build, combat, boss or world that names a screen widget as a constructor, a base class, a type, a typed array or a cast", () => {
  const forms = {
    "movement/constructor.gd": "extends RefCounted\nvar l := Label.new()\n",
    "build/base.gd": "extends Control\n",
    "combat/type.gd": "extends RefCounted\nvar layer: CanvasLayer\n",
    "boss/typed_array.gd": "extends RefCounted\nvar rows: Array[VBoxContainer] = []\n",
    "world/cast.gd": "extends RefCounted\nvar box = style as StyleBoxFlat\n",
  };
  const files = Object.entries(forms).map(([name, text]) => ({
    path: `${l27Src}/${name}`,
    text,
  }));
  assert.deepEqual(
    lintL27(files).map((item) => `${item.rule} ${item.path.slice(l27Src.length + 1)}:${item.line}`),
    [
      "L27 movement/constructor.gd:2",
      "L27 build/base.gd:1",
      "L27 combat/type.gd:2",
      "L27 boss/typed_array.gd:2",
      "L27 world/cast.gd:2",
    ],
  );
  assert.equal(
    lintL27(files)[0].message,
    "names Label, which only screen code needs; src/movement sits below presentation and ui (adr/TADR-014-source-layer-order.md).\n    Build the widget in presentation or ui and hand in what it needs, or move the script up; never list the file",
  );
  const every = [
    "Theme",
    "StyleBoxFlat",
    "Font",
    "FontFile",
    "FontVariation",
    "SystemFont",
    "Control",
    "HBoxContainer",
    "Button",
    "CheckButton",
    "CheckBox",
    "Label",
    "RichTextLabel",
    "Panel",
    "ColorRect",
    "LineEdit",
    "TextEdit",
    "TextureProgressBar",
    "HSlider",
    "VSeparator",
    "SpinBox",
    "CanvasLayer",
  ];
  assert.deepEqual(
    lintL27([
      {
        path: `${l27Src}/world/every.gd`,
        text: `extends RefCounted\n${every.map((name, at) => `var w${at}: ${name}`).join("\n")}\n`,
      },
    ]).map((item) => item.message.split(", which")[0].slice("names ".length)),
    every,
  );
});

test("L27 passes meshes, materials and drawing classes in those layers, widget names in strings and comments, and widgets built under src/core, presentation, ui and the top layer", () => {
  const files = [
    {
      path: `${l27Src}/world/meshes.gd`,
      text: "extends Node3D\nvar node := MeshInstance3D.new()\nvar mat := StandardMaterial3D.new()\nvar box := BoxMesh.new()\nvar tool := SurfaceTool.new()\nvar tag := Label3D.new()\nvar tex := ImageTexture.create_from_image(img)\nvar dot: Node2D\nfunc seen(n: Node) -> bool:\n\treturn n is CanvasItem\n",
    },
    {
      path: `${l27Src}/boss/quoted.gd`,
      text: 'extends RefCounted\n# builds a Label and a Control\nconst NOTE := """\nA Panel and a Theme\n"""\nconst KIND := "Label.new()"\nvar _label := ""\nvar _panel_count := 0\nfunc f(n: Node) -> Array:\n\treturn n.find_children("*", "Label")\n',
    },
    ...["core", "presentation", "ui", "boot", "dev", "experimental"].map((dir) => ({
      path: `${l27Src}/${dir}/widget.gd`,
      text: "extends Control\nvar l := Label.new()\n",
    })),
    { path: `${l27Src}/game.gd`, text: "extends Node\nvar l := Label.new()\n" },
  ];
  assert.deepEqual(lintL27(files), []);
});

test("L27 fails when it reads no script under src/movement, build, combat, boss or world", () => {
  for (const files of [
    [],
    [
      { path: `${l27Src}/core/run.gd`, text: "extends RefCounted\n" },
      { path: `${l27Src}/ui/hud.gd`, text: "extends Control\n" },
      { path: "sketches/core-loop/tests/world/camp_test.gd", text: "extends Control\n" },
    ],
  ])
    assert.deepEqual(
      lintL27(files).map((item) => formatFinding(item)),
      [
        "L27 sketches/core-loop/src:1 read no scripts under src/movement, src/build, src/combat, src/boss, src/world, so L27 checked nothing; run the lint from a full checkout",
      ],
    );
});

test("L27 passes the checked-out tree against its list, which holds the nine scripts between core and presentation that build or name screen widgets, and fails a tenth", () => {
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L27");
  assert.deepEqual(
    baselineFrom(raw).L27,
    [
      "boss/boss_card.gd",
      "boss/mind_dress.gd",
      "boss/waking_dress.gd",
      "build/fabricators.gd",
      "build/reward_gates.gd",
      "world/camp_hub.gd",
      "world/camp_sandbox.gd",
      "world/device.gd",
      "world/victory_lap.gd",
    ].map((rel) => `${l27Src}/${rel}`),
  );
  assert.deepEqual(baseline.L27, baselineFrom(raw).L27);
  assert.deepEqual(
    applyBaseline(raw, { L27: baseline.L27 }, () => true),
    [],
  );
  assert.deepEqual(
    applyBaseline(
      [...raw, { ...raw[0], path: `${l27Src}/world/bay.gd` }],
      { L27: baseline.L27 },
      () => true,
    ).map((item) => `${item.rule} ${item.path}`),
    [`L27 ${l27Src}/world/bay.gd`],
  );
});

test("L17 flags hardcoded /home/andrew paths in scripts and passes HOME-based paths", () => {
  const clean = [
    "from pathlib import Path",
    'P = Path.home() / "scratch/w18"',
    'GODOT="${GODOT:-$HOME/.local/share/godot/godot}"',
    "# $HOME/scratch/log",
  ].join("\n");
  assert.deepEqual(lintL17("sketches/core-loop/tools/ok.py", clean), []);

  const bad = [
    'P = "/home/andrew/scratch/w18"',
    "G=/home/andrew/.local/share/godot/godot",
    "# /home/andrew/scratch/log",
  ].join("\n");
  const hits = lintL17("sketches/core-loop/tools/bad.py", bad);
  assert.deepEqual(
    hits.map((item) => `${item.rule} ${item.path}:${item.line}`),
    [
      "L17 sketches/core-loop/tools/bad.py:1",
      "L17 sketches/core-loop/tools/bad.py:2",
      "L17 sketches/core-loop/tools/bad.py:3",
    ],
  );
  assert.match(hits[0].message, /hardcoded \/home\/andrew path/);

  const realL17 = lintSketch("core-loop").filter((item) => item.rule === "L17");
  assert.deepEqual(realL17, []);
});

test("L25 flags a .md line pointer in code, data and comments and passes a section name", () => {
  assert.deepEqual(lintL25("sketches/core-loop/src/empty.gd", ""), []);

  const clean = [
    'const REASON := "(BIBLE.md, A committed attack means what it shows: an achievable response)"',
    '"source": "design-v3/pilots/kest.md section 5 (\\"Heft accretion, Kest\'s part\\")",',
    '"contract": "design-v3/PILOT-CLIPS.md sections 1.1 and 1.3"',
    "# see src/combat/counter.gd:12 and PARK.md section 13, item 3",
  ].join("\n");
  assert.deepEqual(lintL25("sketches/core-loop/src/ok.gd", clean), []);

  const bad = [
    "standing as a wall (PARK.md:73).",
    "# design-v3/TRAVERSAL.md#L14",
    '      "source": "design-v3/pilots/kest.md:339",',
    '"contract": "design-v3/PILOT-CLIPS.md:1.1,1.3" and LEGIBILITY.md:24,263',
  ].join("\n");
  const hits = lintL25("sketches/core-loop/src/bad.json", bad);
  assert.deepEqual(
    hits.map(
      (item) =>
        `${item.rule} ${item.path}:${item.line} ${item.message.replace(/: a \.md line pointer.*$/, "")}`,
    ),
    [
      "L25 sketches/core-loop/src/bad.json:1 PARK.md:73",
      "L25 sketches/core-loop/src/bad.json:2 design-v3/TRAVERSAL.md#L14",
      "L25 sketches/core-loop/src/bad.json:3 design-v3/pilots/kest.md:339",
      "L25 sketches/core-loop/src/bad.json:4 design-v3/PILOT-CLIPS.md:1",
      "L25 sketches/core-loop/src/bad.json:4 LEGIBILITY.md:24",
    ],
  );
  assert.equal(
    hits[0].message,
    "PARK.md:73: a .md line pointer goes stale when the page moves; name the section",
  );
});

test("L28 flags every comment the judge would delete, passes quirk notes and machine-read headers, and fails a file it cannot read", () => {
  const stray = "sketches/core-loop/src/stray.gd";
  const hits = lintL28(stray, "extends Node\n# a stray note\nvar a := 1 # trailing\n");
  assert.deepEqual(
    hits.map((item) => `${item.rule} ${item.path}:${item.line}`),
    [`L28 ${stray}:2`, `L28 ${stray}:3`],
  );
  assert.equal(
    hits[0].message,
    `a comment that is neither a # quirk: note nor a header a tool reads; node scripts/strip-comments.mjs ${stray} deletes it`,
  );

  const kept = [
    "# smoke: solo",
    "extends SceneTree",
    "# quirk: Godot 4.7 drops the first frame",
    "func _init() -> void:",
    "\tquit(0)",
    "",
  ].join("\n");
  assert.deepEqual(lintL28("sketches/core-loop/tests/kept_test.gd", kept), []);

  assert.deepEqual(lintL28("sketches/core-loop/tools/empty.gd", ""), []);
  assert.deepEqual(
    lintL28("sketches/core-loop/tools/addons/kit/plugin.gd", "# a vendored note\n"),
    [],
  );

  const refused = lintL28("sketches/core-loop/src/open.gd", 'var a := "open\n');
  assert.deepEqual(
    refused.map((item) => `${item.rule} ${item.path}:${item.line}`),
    ["L28 sketches/core-loop/src/open.gd:1"],
  );
  assert.match(refused[0].message, /an unclosed string from line 1/);
});

test("lintSketch reads every file kind its rules scan: L25 in src and tools, L17 in tests and tools scripts, L3 in tests, tools and scripts/, L18 in the repository it is given, L28 in src, tests and tools", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-fixture-"));
  try {
    const put = (rel, text) => {
      const file = path.join(tmp, "sketches", "fixture", rel);
      mkdirSync(path.dirname(file), { recursive: true });
      writeFileSync(file, text);
    };
    put(
      "src/movement/tuning.gd",
      'const FLAGS := {\n\t"seed": 0,\n}\nconst ROWS := [{"key": "speed"}]\n',
    );
    put("src/pointer.gd", "# PARK.md:73\n");
    put("src/pointer.json", '{"source": "PARK.md:73"}\n');
    put("src/pointer.tscn", "; PARK.md:73\n");
    put("src/pointer.tres", "[resource]\n; PARK.md:73\n");
    put("src/pointer.gdshader", "// PARK.md:73\n");
    put("src/pointer.gdshaderinc", "// PARK.md:73\n");
    put("tests/home_test.gd", 'const HOME := "/home/andrew/x --bogus=1"\n');
    put("tests/note_test.gd", "# a note\n");
    put("tests/home.py", 'HOME = "/home/andrew/x"\n');
    put("tests/home.sh", "HOME=/home/andrew/x\n");
    put("tools/home.py", 'HOME = "/home/andrew/x"  # PARK.md:73\n');
    put("tools/home.sh", "HOME=/home/andrew/x --bogus=1  # PARK.md:73\n");
    put("tools/home.gd", 'const HOME := "/home/andrew/x"  # PARK.md:73\n');
    put("tools/pointer.mjs", "// PARK.md:73\n");
    put("tools/pointer.js", "// PARK.md:73\n");
    put("tools/pointer.gdshaderinc", "// PARK.md:73\n");
    put("tools/pointer.json", '{"source": "PARK.md:73"}\n');
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    for (const [name, text] of [
      ["launch.mjs", 'const args = ["--flags", "--bogus=1"];\n'],
      ["sketch-lint.mjs", 'const args = ["--flags", "--bogus=1"];\n'],
      ["sketch-lint.test.mjs", 'const args = ["--flags", "--bogus=1"];\n'],
      ["other.mjs", 'const args = ["--bogus=1"];\n'],
    ]) {
      writeFileSync(path.join(tmp, "scripts", name), text);
    }
    git(["init", "-q"], { cwd: tmp });
    git(["add", "sketches/fixture/src/pointer.gd"], { cwd: tmp });
    const rules = new Set(["L3", "L17", "L18", "L25", "L28"]);
    const rows = lintSketch("fixture", tmp)
      .filter((item) => rules.has(item.rule))
      .map((item) => `${item.rule} ${item.path}:${item.line}`)
      .sort();
    assert.deepEqual(rows, [
      "L17 sketches/fixture/tests/home.py:1",
      "L17 sketches/fixture/tests/home.sh:1",
      "L17 sketches/fixture/tests/home_test.gd:1",
      "L17 sketches/fixture/tools/home.gd:1",
      "L17 sketches/fixture/tools/home.py:1",
      "L17 sketches/fixture/tools/home.sh:1",
      "L18 sketches/fixture/src/pointer.gd:1",
      "L25 sketches/fixture/src/pointer.gd:1",
      "L25 sketches/fixture/src/pointer.gdshader:1",
      "L25 sketches/fixture/src/pointer.gdshaderinc:1",
      "L25 sketches/fixture/src/pointer.json:1",
      "L25 sketches/fixture/src/pointer.tres:2",
      "L25 sketches/fixture/src/pointer.tscn:1",
      "L25 sketches/fixture/tools/home.gd:1",
      "L25 sketches/fixture/tools/home.py:1",
      "L25 sketches/fixture/tools/home.sh:1",
      "L25 sketches/fixture/tools/pointer.gdshaderinc:1",
      "L25 sketches/fixture/tools/pointer.js:1",
      "L25 sketches/fixture/tools/pointer.json:1",
      "L25 sketches/fixture/tools/pointer.mjs:1",
      "L28 sketches/fixture/src/pointer.gd:1",
      "L28 sketches/fixture/tests/note_test.gd:1",
      "L28 sketches/fixture/tools/home.gd:1",
      "L3 scripts/launch.mjs:1",
      "L3 sketches/fixture/tests/home_test.gd:1",
      "L3 sketches/fixture/tools/home.sh:1",
    ]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("lintSketch fails when tests or tools is missing instead of checking nothing", () => {
  for (const [missing, present, pattern, empty] of [
    ["tests", "tools/ok.gd", /fixture[\\/]tests is missing/],
    ["tools", "tests/ok_test.gd", /fixture[\\/]tools is missing/],
    ["tests", "tools/ok.gd", /fixture[\\/]tests is missing or holds no file/, true],
    ["tools", "tests/ok_test.gd", /fixture[\\/]tools is missing or holds no file/, true],
  ]) {
    const tmp = mkdtempSync(path.join(os.tmpdir(), `sketch-lint-missing-${missing}-`));
    try {
      const put = (rel, text) => {
        const file = path.join(tmp, "sketches", "fixture", rel);
        mkdirSync(path.dirname(file), { recursive: true });
        writeFileSync(file, text);
      };
      put(
        "src/movement/tuning.gd",
        'const FLAGS := {\n\t"seed": 0,\n}\nconst ROWS := [{"key": "speed"}]\n',
      );
      put(present, "extends Node\n");
      if (empty) mkdirSync(path.join(tmp, "sketches", "fixture", missing));
      assert.throws(() => lintSketch("fixture", tmp), pattern);
    } finally {
      rmSync(tmp, { recursive: true, force: true });
    }
  }
});

const splitLine =
  "\n    An offence that moved with a split file passes only when it stays inside one directory, or goes where git renamed its file";

test("baselineGrowth fails a rule whose list gained an entry and names the rule, both counts, the new entry and the fix", () => {
  const base = { L1: ["a.gd", "b.gd"], L14: ["s.gd:_x"], L15: { "c.gd": 2 } };
  const [grew, ...rest] = baselineGrowth(base, { ...base, L1: ["a.gd", "b.gd", "d.gd"] });
  assert.deepEqual(rest, []);
  assert.equal(grew.rule, "BASELINE");
  assert.equal(grew.path, "scripts/sketch-lint.baseline.json");
  assert.equal(
    grew.message,
    `L1 list grew from 2 to 3 entries (new: d.gd): fix the offence instead of listing it${splitLine}`,
  );
  assert.match(
    formatFinding(baselineGrowth(base, { ...base, L14: ["s.gd:_x", "t.gd:_y"] })[0]),
    /L14 list grew from 1 to 2 entries \(new: t\.gd:_y\): register a reset in sketches\/core-loop\/tools\/test_batch_driver\.gd/,
  );
  assert.deepEqual(
    baselineGrowth(base, { ...base, L1: ["a.gd", "b.gd", "b.gd"] }).map((item) => item.message),
    [
      "L1 list holds b.gd more than once: write the lists again with node scripts/sketch-lint.mjs --sketch core-loop --write-baseline",
      `L1 list grew from 2 to 3 entries (new: b.gd): fix the offence instead of listing it${splitLine}`,
    ],
  );
  assert.equal(
    baselineGrowth(base, { ...base, L15: { "c.gd": 3 } })[0].message,
    "L15 list grew from 2 to 3 entries (new: c.gd (2 to 3)): fix the offence instead of listing it",
  );
});

test("baselineGrowth passes a moved or removed entry, fails a rule with an empty list that gains one, and allows a new rule's first list", () => {
  const base = { L1: ["a.gd", "b.gd"], L2: [], L15: { "c.gd": 2 }, W1: {} };
  assert.deepEqual(
    baselineGrowth(
      base,
      { ...base, L1: ["a.gd", "moved/b.gd"] },
      new Map([["moved/b.gd", "b.gd"]]),
    ),
    [],
  );
  assert.equal(
    baselineGrowth(base, { ...base, L1: ["a.gd", "moved/b.gd"] })[0].message,
    `L1 list has 1 entry the base list lacks, and no file it names was renamed (new: moved/b.gd): fix the offence instead of listing it${splitLine}`,
  );
  assert.deepEqual(
    baselineGrowth(base, { ...base, L15: { "moved/c.gd": 2 } }, new Map([["moved/c.gd", "c.gd"]])),
    [],
  );
  for (const rule of ["L11", "L15", "W6"]) {
    const counted = { [rule]: { "c.gd": 2 } };
    assert.deepEqual(
      baselineGrowth(counted, { [rule]: { "moved/c.gd": 2 } }, new Map([["moved/c.gd", "c.gd"]])),
      [],
      `${rule} with a rename`,
    );
    assert.deepEqual(
      baselineGrowth(counted, { [rule]: { "moved/c.gd": 2 } }),
      [],
      `${rule} without a rename`,
    );
  }
  assert.deepEqual(baselineGrowth(base, { ...base, L1: ["a.gd"], L15: {} }), []);
  assert.deepEqual(baselineGrowth(base, { ...base, L99: ["new.gd"] }), []);
  assert.deepEqual(
    baselineGrowth(base, { ...base, L2: ["x.gd"], W1: { "y.gd": 1 } }).map((item) => item.message),
    [
      `L2 list grew from 0 to 1 entries (new: x.gd): fix the offence instead of listing it${splitLine}`,
      "W1 list grew from 0 to 1 entries (new: y.gd (0 to 1)): fix the offence instead of listing it",
    ],
  );
});

test("baselineGrowth fails a keyed list that swaps one entry for another, and passes the swap when git renamed a file the entry names", () => {
  const up = (from, to) => `src/${from}.gd -> src/${to}.gd`;
  const base = {
    L16: ["src/a.gd", "src/b.gd"],
    L19: ["tests/a_test.gd"],
    L20: [up("core/a", "ui/x"), up("core/b", "ui/y")],
    L14: ["src/s.gd:_x"],
  };
  const swapped = {
    L16: ["src/a.gd", "src/other/c.gd"],
    L19: ["tests/unit/b_case.gd"],
    L20: [up("core/a", "ui/x"), up("world/c", "ui/y")],
    L14: ["src/other/s.gd:_x"],
  };
  assert.deepEqual(
    baselineGrowth(base, swapped).map((item) => item.message),
    [
      `L16 list has 1 entry the base list lacks, and no file it names was renamed (new: src/other/c.gd): fix the offence instead of listing it${splitLine}`,
      `L19 list has 1 entry the base list lacks, and no file it names was renamed (new: tests/unit/b_case.gd): fix the offence instead of listing it${splitLine}`,
      `L20 list has 1 entry the base list lacks, and no file it names was renamed (new: ${up("world/c", "ui/y")}): fix the offence instead of listing it${splitLine}`,
      `L14 list has 1 entry the base list lacks, and no file it names was renamed (new: src/other/s.gd:_x): register a reset in sketches/core-loop/tools/test_batch_driver.gd instead of listing it${splitLine}`,
    ],
  );
  const renamed = new Map([
    ["src/other/c.gd", "src/b.gd"],
    ["tests/unit/b_case.gd", "tests/a_test.gd"],
    ["src/world/c.gd", "src/core/b.gd"],
    ["src/other/s.gd", "src/s.gd"],
  ]);
  assert.deepEqual(baselineGrowth(base, swapped, renamed), []);
  const highMoved = { ...base, L20: [up("core/a", "ui/x"), up("core/b", "presentation/z")] };
  assert.equal(baselineGrowth(base, highMoved).length, 1);
  assert.deepEqual(
    baselineGrowth(base, highMoved, new Map([["src/presentation/z.gd", "src/ui/y.gd"]])),
    [],
  );
  assert.equal(
    baselineGrowth(base, { ...base, L20: [...base.L20, up("core/c", "ui/y")] }, renamed).length,
    1,
  );
  assert.deepEqual(baselineGrowth(base, { ...base, L20: [up("core/a", "ui/x")] }), []);
});

test("baselineGrowth lets an offence move with a file split inside one directory, one for one, and fails every other new entry", () => {
  const up = (from, to) => `src/${from}.gd -> src/${to}.gd`;
  const base = { L20: [up("combat/combat", "presentation/x"), up("core/a", "ui/y")] };
  const grow = (L20, renamed) =>
    baselineGrowth(base, { L20 }, renamed).map((item) => item.message.split(" (new: ")[1]);
  assert.deepEqual(grow([up("combat/grapple", "presentation/x"), up("core/a", "ui/y")]), []);
  assert.deepEqual(grow([up("combat/combat", "presentation/x"), up("core/a", "ui/y_part")]), []);
  assert.deepEqual(grow([up("combat/grapple", "presentation/x_part"), up("core/a", "ui/y")]), [
    `${up("combat/grapple", "presentation/x_part")}): fix the offence instead of listing it${splitLine}`,
  ]);
  assert.deepEqual(grow([up("world/grapple", "presentation/x"), up("core/a", "ui/y")]), [
    `${up("world/grapple", "presentation/x")}): fix the offence instead of listing it${splitLine}`,
  ]);
  assert.deepEqual(
    grow(
      [up("world/grapple", "presentation/x"), up("core/a", "ui/y")],
      new Map([["src/world/grapple.gd", "src/combat/combat.gd"]]),
    ),
    [],
  );
  assert.deepEqual(
    grow([
      up("combat/grapple", "presentation/x"),
      up("combat/hooks", "presentation/x"),
      up("core/a", "ui/y"),
    ]),
    [`${up("combat/hooks", "presentation/x")}): fix the offence instead of listing it${splitLine}`],
  );

  const paths = { L19: ["tests/a_test.gd", "tests/b_test.gd"] };
  assert.deepEqual(baselineGrowth(paths, { L19: ["tests/a_test.gd", "tests/b_part_test.gd"] }), []);
  assert.equal(
    baselineGrowth(paths, { L19: ["tests/a_test.gd", "tests/unit/b_case.gd"] }).length,
    1,
  );
  assert.deepEqual(baselineGrowth({ L16: ["src/a.gd"] }, { L16: ["src/b.gd"] }), []);
  assert.equal(baselineGrowth({ L16: ["src/a.gd"] }, { L16: ["src/b.gd", "src/c.gd"] }).length, 1);
  assert.equal(baselineGrowth({ L1: ["moved/b.gd"] }, { L1: ["b.gd"] }).length, 1);
  assert.deepEqual(
    baselineGrowth({ L1: ["moved/b.gd"] }, { L1: ["b.gd"] }, new Map([["b.gd", "moved/b.gd"]])),
    [],
  );
});

test("baselineGrowth fails a list that holds one entry twice, even when a split excuses it, and a new rule's list too", () => {
  const base = { L20: ["src/c/a.gd -> src/p/x.gd"], L1: ["a.gd"] };
  const split = "src/c/b.gd -> src/p/x.gd";
  assert.deepEqual(baselineGrowth(base, { L20: [split] }), []);
  const twice = (rule, key) =>
    `${rule} list holds ${key} more than once: write the lists again with node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`;
  assert.deepEqual(
    baselineGrowth(base, { L20: [split, split] }).map((item) => item.message),
    [twice("L20", split)],
  );
  assert.deepEqual(
    baselineGrowth(base, { L1: ["a.gd", "a.gd"], L22: ["t.gd", "t.gd"], L11: { "x.gd": 2 } }).map(
      (item) => item.message,
    ),
    [
      twice("L1", "a.gd"),
      `L1 list grew from 1 to 2 entries (new: a.gd): fix the offence instead of listing it${splitLine}`,
      twice("L22", "t.gd"),
    ],
  );
});

test("baselineGrowth says a renamed file did not excuse an entry when it names one", () => {
  const base = { L19: ["tests/unit/a_case.gd"] };
  const renamed = new Map([["tests/b_test.gd", "tests/old_test.gd"]]);
  assert.deepEqual(
    baselineGrowth(base, { L19: ["tests/b_test.gd"] }, renamed).map(
      (item) => item.message.split(" (new: ")[0],
    ),
    [
      "L19 list has 1 entry the base list lacks; 1 of them names a renamed file, and the base list lacks it under the old name too",
    ],
  );
  assert.deepEqual(
    baselineGrowth(base, { L19: ["tests/b_test.gd", "tests/c_test.gd"] }, renamed).map(
      (item) => item.message.split(" (new: ")[0],
    ),
    ["L19 list grew from 1 to 2 entries"],
  );
  assert.deepEqual(
    baselineGrowth(
      { L19: ["tests/unit/a_case.gd", "tests/unit/z_case.gd"] },
      { L19: ["tests/b_test.gd", "tests/c_test.gd"] },
      renamed,
    ).map((item) => item.message.split(" (new: ")[0]),
    [
      "L19 list has 2 entries the base list lacks; 1 of them names a renamed file, and the base list lacks it under the old name too",
    ],
  );
});

test("baselineGrowth matches split entries one for one in an order that does not change the answer", () => {
  const either = "src/c/a.gd -> src/p/z.gd";
  const only = "src/c/b.gd -> src/p/x.gd";
  const base = { L20: ["src/c/a.gd -> src/p/x.gd", "src/c/a.gd -> src/p/y.gd"] };
  assert.deepEqual(baselineGrowth(base, { L20: [either, only] }), []);
  assert.deepEqual(baselineGrowth(base, { L20: [only, either] }), []);
  assert.deepEqual(baselineGrowth({ L20: [...base.L20].reverse() }, { L20: [only, either] }), []);
});

test("baselineGrowth follows a file moved to another directory under every entry form, and says so when the move does not excuse an entry", () => {
  const forms = {
    L14: (file) => `${file}:_cache`,
    L19: (file) => file,
    L20: (file) => `${file} -> src/ui/top.gd`,
    L21: (file) => `${file}:_line`,
  };
  for (const [rule, entry] of Object.entries(forms)) {
    const base = { [rule]: [entry("src/core/old.gd")] };
    const moved = { [rule]: [entry("src/world/new.gd")] };
    const renamed = new Map([["src/world/new.gd", "src/core/old.gd"]]);
    assert.deepEqual(baselineGrowth(base, moved, renamed), [], rule);
    assert.match(
      baselineGrowth(base, moved)[0]?.message ?? "",
      new RegExp(`^${rule} list has 1 entry the base list lacks, and no file it names was renamed`),
      rule,
    );
    const other = { [rule]: [entry("src/world/new.gd"), entry("src/world/more.gd")] };
    assert.deepEqual(
      baselineGrowth(base, { [rule]: [entry("src/boss/more.gd")] }, renamed).map(
        (item) => item.message.split(" (new: ")[0],
      ),
      [`${rule} list has 1 entry the base list lacks, and no file it names was renamed`],
      rule,
    );
    assert.equal(baselineGrowth(base, other, renamed).length, 1, rule);
    const renamedButNew = { [rule]: [entry("src/world/new.gd")] };
    assert.deepEqual(
      baselineGrowth({ [rule]: [entry("src/boss/else.gd")] }, renamedButNew, renamed).map(
        (item) => item.message.split(" (new: ")[0],
      ),
      [
        `${rule} list has 1 entry the base list lacks; 1 of them names a renamed file, and the base list lacks it under the old name too`,
      ],
      rule,
    );
  }
  const target = { L20: ["src/core/a.gd -> src/ui/old.gd"] };
  assert.deepEqual(
    baselineGrowth(
      target,
      { L20: ["src/core/a.gd -> src/presentation/new.gd"] },
      new Map([["src/presentation/new.gd", "src/ui/old.gd"]]),
    ),
    [],
  );
});

test("baselineGrowth holds L14 and L21 entries exact: a split inside one directory keeps the variable's name, and a renamed variable or a swapped offence fails", () => {
  for (const rule of ["L14", "L21"]) {
    const base = { [rule]: ["src/core/a.gd:_x", "src/core/b.gd:_y"] };
    const grow = (list, renamed) =>
      baselineGrowth(base, { [rule]: list }, renamed).map(
        (item) => item.message.split(" (new: ")[1]?.split("): ")[0],
      );
    assert.deepEqual(grow(["src/core/a_part.gd:_x", "src/core/b.gd:_y"]), [], rule);
    assert.deepEqual(grow(["src/core/a.gd:_z", "src/core/b.gd:_y"]), ["src/core/a.gd:_z"], rule);
    assert.deepEqual(grow(["src/world/a.gd:_x", "src/core/b.gd:_y"]), ["src/world/a.gd:_x"], rule);
    assert.deepEqual(grow(["src/core/a.gd:_x", "src/core/c.gd:_q"]), ["src/core/c.gd:_q"], rule);
    assert.deepEqual(grow(["src/core/b.gd:_x", "src/core/b.gd:_y"]), [], rule);
  }
});

test("baselineGrowth holds a count list by the rule's total: a rise in one file covered by a fall anywhere passes, and a rise of the total names each file that rose", () => {
  for (const rule of ["L11", "L15", "W6"]) {
    const base = { [rule]: { "src/core/a.gd": 2, "src/world/b.gd": 1 } };
    const grow = (now, renamed) =>
      baselineGrowth(base, { [rule]: now }, renamed).map((item) => item.message);
    assert.deepEqual(grow({ "src/core/a.gd": 2, "src/world/b.gd": 1 }), [], rule);
    assert.deepEqual(grow({ "src/core/a.gd": 1, "src/world/b.gd": 1 }), [], rule);
    assert.deepEqual(grow({ "src/core/a.gd": 1, "src/world/b.gd": 2 }), [], rule);
    assert.deepEqual(
      grow({ "src/core/a.gd": 1, "src/boss/c.gd": 1, "src/world/b.gd": 1 }),
      [],
      rule,
    );
    assert.deepEqual(grow({ "src/boss/c.gd": 3 }), [], rule);
    assert.deepEqual(
      grow({ "src/core/a.gd": 2, "src/world/b.gd": 1, "src/boss/c.gd": 1 }),
      [
        `${rule} list grew from 3 to 4 entries (new: src/boss/c.gd (0 to 1)): fix the offence instead of listing it`,
      ],
      rule,
    );
    assert.deepEqual(
      grow({ "src/core/a.gd": 1, "src/ui/b.gd": 3 }, new Map([["src/ui/b.gd", "src/world/b.gd"]])),
      [
        `${rule} list grew from 3 to 4 entries (new: src/ui/b.gd (1 to 3)): fix the offence instead of listing it`,
      ],
      rule,
    );
  }
});

test("baselineGrowth lets an exact entry split off a file that git renamed into another directory, and fails a split into an unrelated third directory", () => {
  for (const rule of ["L14", "L19", "L21"]) {
    const entry = rule === "L19" ? (file) => file : (file) => `${file}:_x`;
    const base = { [rule]: [entry("src/core/old.gd")] };
    const renamed = new Map([["src/world/new.gd", "src/core/old.gd"]]);
    assert.deepEqual(
      baselineGrowth(base, { [rule]: [entry("src/world/new_part.gd")] }, renamed),
      [],
      rule,
    );
    assert.deepEqual(
      baselineGrowth(base, { [rule]: [entry("src/boss/new_part.gd")] }, renamed).map(
        (item) => item.message.split(" (new: ")[1]?.split("): ")[0],
      ),
      [entry("src/boss/new_part.gd")],
      rule,
    );
  }
});

test("renamesSince maps each renamed file to its old name between two commits and in the working tree, and fails on a ref git cannot read", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-renames-"));
  try {
    const run = (...args) => git(args, { cwd: tmp });
    const commit = (message) => {
      run("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message);
      return run("rev-parse", "HEAD");
    };
    run("init", "-q");
    mkdirSync(path.join(tmp, "src"));
    const body = Array.from({ length: 20 }, (_, index) => `var line_${index} := ${index}`).join(
      "\n",
    );
    writeFileSync(path.join(tmp, "src", "old.gd"), `${body}\n`);
    writeFileSync(path.join(tmp, "src", "kept.gd"), `${body}\nvar kept := true\n`);
    run("add", "src");
    const base = commit("base");
    run("mv", "src/old.gd", "src/new.gd");
    const head = commit("rename");
    assert.deepEqual(
      renamesSince(base, head, { cwd: tmp }),
      new Map([["src/new.gd", "src/old.gd"]]),
    );
    assert.deepEqual(renamesSince(head, head, { cwd: tmp }), new Map());
    run("mv", "src/kept.gd", "src/moved.gd");
    assert.deepEqual(
      renamesSince(base, null, { cwd: tmp }),
      new Map([
        ["src/moved.gd", "src/kept.gd"],
        ["src/new.gd", "src/old.gd"],
      ]),
    );
    assert.throws(() => renamesSince("no-such-ref-q2", null, { cwd: tmp }), /git diff .* failed/);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("a counted file put back on disk at the path git calls renamed does not hide the copy's count", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-put-back-"));
  try {
    const run = (...args) => git(args, { cwd: tmp });
    run("init", "-q");
    mkdirSync(path.join(tmp, "src", "moved"), { recursive: true });
    const body = Array.from({ length: 20 }, (_, index) => `var line_${index} := ${index}`).join(
      "\n",
    );
    writeFileSync(path.join(tmp, "src", "c.gd"), `${body}\n`);
    run("add", "src");
    run("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base");
    const base = run("rev-parse", "HEAD");
    run("mv", "src/c.gd", "src/moved/c.gd");
    writeFileSync(path.join(tmp, "src", "c.gd"), `${body}\n`);
    const renamed = renamesSince(base, null, { cwd: tmp });
    assert.deepEqual(renamed, new Map([["src/moved/c.gd", "src/c.gd"]]));
    const was = { L15: { "src/c.gd": 2 } };
    assert.deepEqual(
      baselineGrowth(was, { L15: { "src/c.gd": 2, "src/moved/c.gd": 2 } }, renamed).map(
        (item) => item.message,
      ),
      [
        "L15 list grew from 2 to 4 entries (new: src/moved/c.gd (0 to 2)): fix the offence instead of listing it",
      ],
    );
    assert.deepEqual(baselineGrowth(was, { L15: { "src/moved/c.gd": 2 } }, renamed), []);
    assert.deepEqual(
      baselineGrowth(was, { L15: { "src/moved/c.gd": 3 } }, renamed).map((item) => item.message),
      [
        "L15 list grew from 2 to 3 entries (new: src/moved/c.gd (2 to 3)): fix the offence instead of listing it",
      ],
      "a count list reports a rise as growth and never names a rename",
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("readBaselineAt reads the committed baseline at a commit and refuses a ref that is not one", () => {
  assert.ok(Array.isArray(readBaselineAt("HEAD").L1));
  assert.throws(() => readBaselineAt("no-such-ref-g1"), /rev-parse/);
});

test("L18 flags a script with no uid file and a uid file with no script, naming the file and the fix", () => {
  const out = lintL18([
    "sketches/core-loop/src/a.gd",
    "sketches/core-loop/src/a.gd.uid",
    "sketches/core-loop/src/b.gd",
    "sketches/core-loop/tests/gone_test.gd.uid",
    "sketches/core-loop/src/notes.md",
  ]);
  assert.deepEqual(
    out.map((item) => formatFinding(item)),
    [
      "L18 sketches/core-loop/src/b.gd:1 script has no tracked NAME.gd.uid beside it; run a Godot import and commit the .uid file",
      "L18 sketches/core-loop/tests/gone_test.gd.uid:1 uid file has no NAME.gd beside it; delete the orphan",
    ],
  );
  assert.equal(BASELINE_RULES.L18.shape, "keys");

  const emptyFolders = [
    "sketches/core-loop/addons",
    "sketches/core-loop/src",
    "sketches/core-loop/tests",
    "sketches/core-loop/tools",
  ];
  for (const input of [[], ["sketches/core-loop/src/notes.md"]]) {
    const emptyFindings = lintL18(input, emptyFolders);
    assert.equal(emptyFindings.length, 1);
    assert.equal(emptyFindings[0].rule, "L18");
    for (const folder of emptyFolders) {
      assert.ok(emptyFindings[0].message.includes(folder), folder);
    }
  }

  const repoRoot = path.resolve(sketchDir, "..", "..");
  const gitDir = git(["rev-parse", "--git-dir"], { cwd: repoRoot });
  assert.ok(gitDir.length > 0);

  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-l18-"));
  const prevGitDir = process.env.GIT_DIR;
  try {
    const run = (cwd, ...args) => git(args, { cwd });
    const scratchSrc = path.join(tmp, "sketches", "core-loop", "src");
    mkdirSync(scratchSrc, { recursive: true });
    writeFileSync(path.join(scratchSrc, "missing_uid.gd"), "extends RefCounted\n");
    run(tmp, "init", "-q");
    run(tmp, "add", "sketches/core-loop/src/missing_uid.gd");
    run(tmp, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "missing uid");

    process.env.GIT_DIR = path.resolve(repoRoot, gitDir);
    const hooked = lintTrackedUids("sketches/core-loop", tmp);
    assert.deepEqual(
      hooked.map((item) => `${item.rule} ${item.path}`),
      ["L18 sketches/core-loop/src/missing_uid.gd"],
    );
  } finally {
    if (prevGitDir === undefined) delete process.env.GIT_DIR;
    else process.env.GIT_DIR = prevGitDir;
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("readBaselineAt throws when a blob-less clone cannot fetch the base copy, and returns {} when the commit has no baseline file", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-partial-"));
  try {
    const run = (cwd, ...args) => git(args, { cwd });
    const source = path.join(tmp, "source");
    mkdirSync(path.join(source, "scripts"), { recursive: true });
    run(source, "init", "-q");
    run(source, "config", "uploadpack.allowFilter", "true");
    const commit = (message) => {
      run(source, "add", "-A");
      run(source, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message);
      return run(source, "rev-parse", "HEAD");
    };
    writeFileSync(path.join(source, "README"), "x\n");
    const bare = commit("no baseline");
    const file = path.join(source, "scripts", "sketch-lint.baseline.json");
    writeFileSync(file, JSON.stringify({ L1: ["a.gd"] }));
    const base = commit("one entry");
    writeFileSync(file, JSON.stringify({ L1: ["a.gd", "b.gd"] }));
    const head = commit("two entries");
    const clone = path.join(tmp, "clone");
    run(tmp, "clone", "-q", "--filter=blob:none", "--no-checkout", `file://${source}`, clone);
    run(clone, "checkout", "-q", head);
    renameSync(source, path.join(tmp, "gone"));
    assert.deepEqual(readBaselineAt(head, { cwd: clone }), { L1: ["a.gd", "b.gd"] });
    assert.deepEqual(readBaselineAt(bare, { cwd: clone }), {});
    assert.throws(
      () => readBaselineAt(base, { cwd: clone }),
      new RegExp(`base copy of scripts/sketch-lint\\.baseline\\.json at ${base} could not be read`),
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("parseLintArgs refuses a --base with no ref and a flag it does not know", () => {
  assert.deepEqual(parseLintArgs(["--sketch", "core-loop", "--base", "origin/main"]), {
    sketch: "core-loop",
    writeBaseline: false,
    base: "origin/main",
    layers: null,
  });
  assert.throws(() => parseLintArgs(["--sketch", "core-loop", "--base"]), /--base requires a ref/);
  assert.throws(() => parseLintArgs(["--base", ""]), /--base requires a ref/);
  assert.throws(() => parseLintArgs(["--base", "--sketch", "core-loop"]), /--base requires a ref/);
  assert.throws(
    () => parseLintArgs(["--base=origin/main"]),
    /unknown argument --base=origin\/main/,
  );
});

test("parseLintArgs refuses a bare argument and a --sketch with no name, and the command exits 2 on each", () => {
  assert.throws(
    () => parseLintArgs(["core-loop"]),
    /^Error: unknown argument core-loop; use --sketch NAME/,
  );
  assert.throws(() => parseLintArgs(["--sketch", "core-loop", "extra"]), /unknown argument extra/);
  assert.throws(() => parseLintArgs(["--sketch"]), /^Error: --sketch requires a name/);
  assert.throws(
    () => parseLintArgs(["--sketch", "--write-baseline"]),
    /--sketch requires a name, as in --sketch core-loop/,
  );
  const lint = fileURLToPath(new URL("./sketch-lint.mjs", import.meta.url));
  for (const [args, said] of [
    [["core-loop"], "sketch-lint: unknown argument core-loop;"],
    [["--sketch"], "sketch-lint: --sketch requires a name, as in --sketch core-loop"],
    [["--sketch", "--base", "HEAD"], "sketch-lint: --sketch requires a name"],
    [["--sketch", "core-loop", "--base"], "sketch-lint: --base requires a ref"],
  ]) {
    const ran = spawnSync(process.execPath, [lint, ...args], { encoding: "utf8" });
    assert.equal(ran.status, 2, `${args.join(" ")}: ${ran.stderr}`);
    assert.ok(ran.stderr.startsWith(said), `${args.join(" ")}: ${ran.stderr}`);
    assert.equal(ran.stdout, "");
  }
});

const l19Root = "sketches/core-loop";
const l19Reader = {
  path: `${l19Root}/tests/support/source_scan.gd`,
  text: "static func text(t, path) -> String:\n\treturn FileAccess.get_file_as_string(path)\n",
};
const l19 = (rel, text) =>
  lintL19([l19Reader, { path: `${l19Root}/${rel}`, text }], l19Root).map((item) =>
    formatFinding(item),
  );
const l19Message =
  "reads script source by hand; read script source through tests/support/source_scan.gd";

test("L19 flags a test that reads a script by hand and names the shared reader as the fix", () => {
  assert.deepEqual(
    l19(
      "tests/unit/a_case.gd",
      'func run(t) -> void:\n\tvar text := FileAccess.get_file_as_string("res://src/core/flow.gd")\n',
    ),
    [`L19 ${l19Root}/tests/unit/a_case.gd:2 ${l19Message}`],
  );
  assert.equal(
    l19(
      "tests/b_test.gd",
      'func _initialize() -> void:\n\tvar f := FileAccess.open("res://tools/bot_run.gd", FileAccess.READ)\n',
    ).length,
    1,
  );
  assert.equal(
    l19(
      "tests/c_test.gd",
      'const OWNER := "res://tests/support/t.gd"\n\nfunc _initialize() -> void:\n\tvar text := FileAccess.get_file_as_string(OWNER)\n',
    ).length,
    1,
  );
  assert.equal(
    l19(
      "tests/d_test.gd",
      'const SOURCES := [\n\t"res://src/ui/a.gd",\n\t"res://src/ui/b.gd",\n]\n\nfunc _initialize() -> void:\n\tfor path in SOURCES:\n\t\tvar text := FileAccess.get_file_as_string(path)\n',
    ).length,
    1,
  );
  assert.equal(
    l19(
      "tests/e_test.gd",
      'func _initialize() -> void:\n\tfor path in ["res://src/ui/a.gd", "res://src/ui/b.gd"]:\n\t\tvar src := FileAccess.get_file_as_string(path)\n',
    ).length,
    1,
  );
  assert.equal(
    l19(
      "tests/f_test.gd",
      'func _initialize() -> void:\n\tvar path := "res://src/presentation/%s.gd" % node\n\tvar src := FileAccess.get_file_as_string(path)\n',
    ).length,
    1,
  );
  assert.deepEqual(
    l19(
      "tests/unit/g_case.gd",
      'const UI_DIR := "res://src/ui/"\n\nfunc run(t) -> void:\n\tfor file in DirAccess.get_files_at(UI_DIR):\n\t\tif file.ends_with(".gd"):\n\t\t\tvar text := FileAccess.get_file_as_string(UI_DIR + file)\n',
    ).map((line) => line.split(" ")[1]),
    [`${l19Root}/tests/unit/g_case.gd:4`, `${l19Root}/tests/unit/g_case.gd:6`],
  );
  assert.deepEqual(
    l19(
      "tests/h_test.gd",
      'func _initialize() -> void:\n\t_purity("res://src/core/cosmetics.gd")\n\n\nfunc _purity(path: String) -> void:\n\tvar source := FileAccess.get_file_as_string(path)\n',
    ).map((line) => line.split(" ")[1]),
    [`${l19Root}/tests/h_test.gd:6`],
  );
});

test("L19 flags a loop over an inline list of constants", () => {
  const consts =
    'const MODULE := "res://src/combat/combat.gd"\nconst BOLTS := "res://src/build/bolts.gd"\n\nfunc _initialize() -> void:\n';
  assert.deepEqual(
    l19(
      "tests/i_test.gd",
      consts +
        "\tfor path in [MODULE, BOLTS]:\n\t\tvar text := FileAccess.get_file_as_string(path)\n",
    ),
    [`L19 ${l19Root}/tests/i_test.gd:6 ${l19Message}`],
  );
  assert.deepEqual(
    l19(
      "tests/j_test.gd",
      consts +
        "\tfor path in [\n\t\tMODULE,\n\t\tBOLTS,\n\t]:\n\t\tvar text := FileAccess.get_file_as_string(path)\n",
    ),
    [`L19 ${l19Root}/tests/j_test.gd:9 ${l19Message}`],
  );
});

test("L19 flags a helper that opens its parameter for reading", () => {
  assert.deepEqual(
    l19(
      "tests/k_test.gd",
      'func _initialize() -> void:\n\t_read("res://src/core/flow.gd")\n\n\nfunc _read(path: String) -> String:\n\tvar file := FileAccess.open(path, FileAccess.READ)\n\treturn file.get_as_text()\n',
    ),
    [`L19 ${l19Root}/tests/k_test.gd:6 ${l19Message}`],
  );
});

test("L22 flags each by-hand read L19 cannot see, and a file L19 flags stays under L19", () => {
  const consts = 'const A := "res://src/a.gd"\nconst B := "res://src/b.gd"\n';
  const read = "FileAccess.get_file_as_string";
  for (const [form, text, line] of [
    [
      "a constant list of constants",
      `${consts}const SOURCES := [A, B]\n\nfunc _initialize() -> void:\n\tfor path in SOURCES:\n\t\tvar text := ${read}(path)\n`,
      7,
    ],
    [
      "a dictionary constant",
      `const SOURCES := {\n\t"res://src/a.gd": ["_x"],\n}\n\nfunc _initialize() -> void:\n\tfor path in SOURCES:\n\t\tvar text := ${read}(path)\n`,
      7,
    ],
    [
      "a typed loop over a wrapped list",
      `const SOURCES := PackedStringArray(["res://src/a.gd"])\n\nfunc _initialize() -> void:\n\tfor path: String in SOURCES:\n\t\tvar text := ${read}(path)\n`,
      5,
    ],
    [
      "a lambda bound to a variable",
      `func _initialize() -> void:\n\tvar take := func(p: String) -> String: return ${read}(p)\n\ttake.call("res://src/a.gd")\n`,
      2,
    ],
    [
      "a lambda over a list",
      `const SOURCES := ["res://src/a.gd"]\n\nfunc _initialize() -> void:\n\tvar texts = SOURCES.map(func(p):\n\t\treturn ${read}(p))\n`,
      5,
    ],
    [
      "a helper called through self",
      `func _initialize() -> void:\n\tself._take("res://src/a.gd")\n\n\nfunc _take(path: String) -> String:\n\treturn ${read}(path)\n`,
      6,
    ],
    [
      "a converted parameter",
      `func _initialize() -> void:\n\t_take("res://src/a.gd")\n\n\nfunc _take(path) -> String:\n\treturn ${read}(ProjectSettings.globalize_path(str(path)))\n`,
      6,
    ],
    [
      "a parameter copied to a local",
      `func _initialize() -> void:\n\t_take("res://src/a.gd")\n\n\nfunc _take(path: String) -> String:\n\tvar p := path\n\treturn ${read}(p)\n`,
      7,
    ],
  ])
    assert.deepEqual(
      l19("tests/x_test.gd", text),
      [`L22 ${l19Root}/tests/x_test.gd:${line} ${l19Message}`],
      form,
    );

  const both = `const SOURCES := {"res://src/a.gd": 1}\n\nfunc _initialize() -> void:\n\tvar t := ${read}("res://src/b.gd")\n\tfor path in SOURCES:\n\t\tvar u := ${read}(path)\n`;
  assert.deepEqual(l19("tests/y_test.gd", both), [
    `L19 ${l19Root}/tests/y_test.gd:4 ${l19Message}`,
  ]);
});

test("L22 flags a helper in another test file that reads what its caller passes, through a preload or extends", () => {
  const helper = {
    path: `${l19Root}/tests/support/take.gd`,
    text: "extends RefCounted\n\nstatic func take(path: String) -> String:\n\treturn FileAccess.get_file_as_string(path)\n",
  };
  const run = (text) =>
    lintL19([l19Reader, helper, { path: `${l19Root}/tests/z_test.gd`, text }], l19Root).map(
      (item) => formatFinding(item),
    );
  const flagged = [`L22 ${l19Root}/tests/support/take.gd:4 ${l19Message}`];
  assert.deepEqual(
    run(
      'const Take := preload("res://tests/support/take.gd")\n\nfunc _initialize() -> void:\n\tTake.take("res://src/core/flow.gd")\n',
    ),
    flagged,
  );
  assert.deepEqual(
    run(
      'extends "res://tests/support/take.gd"\n\nfunc _initialize() -> void:\n\ttake("res://src/core/flow.gd")\n',
    ),
    flagged,
  );
  assert.deepEqual(
    run(
      'const Take := preload("res://tests/support/take.gd")\n\nfunc _initialize() -> void:\n\tTake.take("res://tests/fixtures/rows.json")\n',
    ),
    [],
  );
  assert.deepEqual(
    run(
      'const Other := preload("res://tests/support/other.gd")\n\nfunc _initialize() -> void:\n\tOther.take("res://src/core/flow.gd")\n',
    ),
    [],
  );
});

test("L24 flags a script's text read through source_code and a script read as bytes, which L19 and L22 cannot see", () => {
  for (const [form, text, line] of [
    [
      "a loaded script cast to GDScript",
      'func _initialize() -> void:\n\tvar text := (load("res://src/a.gd") as GDScript).source_code\n',
      2,
    ],
    [
      "a path from a loop",
      'func _initialize() -> void:\n\tfor path in ["res://src/a.gd"]:\n\t\tvar text := (load(path) as GDScript).source_code\n',
      3,
    ],
    [
      "a preloaded script in a list",
      'func _initialize() -> void:\n\tvar A := preload("res://src/a.gd")\n\tfor script in [A]:\n\t\tprint(script.source_code.contains("x"))\n',
      4,
    ],
    [
      "a class cast to GDScript",
      'func _initialize() -> void:\n\tvar has := (ParkRecipes as GDScript).source_code.contains("func ")\n',
      2,
    ],
    [
      "a node's script",
      'func _paths(node: Node) -> void:\n\tvar script := node.get_script() as Script\n\tfor line in script.source_code.split("\\n"):\n\t\tprint(line)\n',
      3,
    ],
    [
      "a compare",
      'func _initialize() -> void:\n\tprint(load("res://src/a.gd").source_code == "")\n',
      2,
    ],
    [
      "a script read as bytes",
      'func _initialize() -> void:\n\tvar bytes := FileAccess.get_file_as_bytes("res://src/a.gd")\n',
      2,
    ],
    [
      "a helper that reads its parameter as bytes",
      'func _initialize() -> void:\n\t_take("res://src/a.gd")\n\n\nfunc _take(path: String) -> PackedByteArray:\n\treturn FileAccess.get_file_as_bytes(path)\n',
      6,
    ],
  ])
    assert.deepEqual(
      l19("tests/x_test.gd", text),
      [`L24 ${l19Root}/tests/x_test.gd:${line} ${l19Message}`],
      form,
    );
  for (const [form, text] of [
    [
      "a stub given its source",
      'func _initialize() -> void:\n\tvar script := GDScript.new()\n\tscript.source_code = "extends Node\\n"\n\tscript.reload()\n',
    ],
    [
      "a stub given its source on several lines",
      'func _initialize() -> void:\n\tvar script := GDScript.new()\n\tscript.source_code = """extends Node\nvar x := 1\n"""\n',
    ],
    [
      "a mention in a comment or a string",
      'func _initialize() -> void:\n\t# script.source_code holds the text\n\tprint("script.source_code")\n',
    ],
    [
      "data read as bytes",
      'func _initialize() -> void:\n\tvar bytes := FileAccess.get_file_as_bytes("res://assets/park/holes.bin")\n',
    ],
  ])
    assert.deepEqual(l19("tests/x_test.gd", text), [], form);
  const strict = `const SOURCES := {"res://src/a.gd": 1}\n\nfunc _initialize() -> void:\n\tvar t := (load("res://src/b.gd") as GDScript).source_code\n\tfor path in SOURCES:\n\t\tvar u := FileAccess.get_file_as_string(path)\n`;
  assert.deepEqual(l19("tests/y_test.gd", strict), [
    `L22 ${l19Root}/tests/y_test.gd:6 ${l19Message}`,
  ]);
});

test("L19 passes data reads, writes, other roots, comments, the reader itself and files outside tests/", () => {
  for (const text of [
    'const README := "res://README.md"\nconst NOTES := "res://DESIGN-NOTES.md"\n\nfunc _initialize() -> void:\n\tfor path in [README, NOTES]:\n\t\tvar text := FileAccess.get_file_as_string(path)\n',
    'func _initialize() -> void:\n\t_write("res://src/core/flow.gd")\n\n\nfunc _write(path: String) -> void:\n\tvar file := FileAccess.open(path, FileAccess.WRITE)\n',
    'func _initialize() -> void:\n\tvar park = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))\n',
    'func _initialize() -> void:\n\tvar f := FileAccess.open("res://tests/fixtures/x.gd", FileAccess.WRITE)\n',
    'func _initialize() -> void:\n\tvar text := FileAccess.get_file_as_string("res://assets/x.gd")\n',
    'func _initialize() -> void:\n\t# var text := FileAccess.get_file_as_string("res://src/core/flow.gd")\n\tpass\n',
    'const PARK_DIR := "res://src/world/park"\n\nfunc _initialize() -> void:\n\tfor name in DirAccess.get_files_at(PARK_DIR):\n\t\tif name.ends_with(".json"):\n\t\t\tvar text := FileAccess.get_file_as_string(PARK_DIR.path_join(name))\n',
    'const CASE_DIR := "res://tests/unit/"\n\nfunc _initialize() -> void:\n\tfor file in DirAccess.get_files_at(CASE_DIR):\n\t\tvar script = load(CASE_DIR + file)\n',
    'func _initialize() -> void:\n\tfor file in DirAccess.get_files_at("res://src/combat"):\n\t\tif file.ends_with(".gd"):\n\t\t\tvar table = load("res://src/combat/" + file)\n',
    'const DOCS := ["res://README.md"]\n\nfunc _initialize() -> void:\n\tfor path in DOCS:\n\t\tvar text := FileAccess.get_file_as_string(path)\n',
    'const ROWS := {"res://tests/fixtures/a.json": 1}\n\nfunc _initialize() -> void:\n\tfor path: String in ROWS:\n\t\tvar text := FileAccess.get_file_as_string(path)\n',
    'func _initialize() -> void:\n\tvar take := func(p): return FileAccess.get_file_as_string(p)\n\ttake.call("res://tests/fixtures/a.json")\n',
    'func _initialize() -> void:\n\tself._take("res://README.md")\n\n\nfunc _take(path) -> String:\n\treturn FileAccess.get_file_as_string(str(path))\n',
    'const ROWS := ["res://tests/fixtures/a.json"]\n\nfunc _initialize() -> void:\n\tvar texts = ROWS.map(func(p): return FileAccess.get_file_as_string(p))\n',
  ])
    assert.deepEqual(l19("tests/ok_test.gd", text), [], text);
  const direct =
    'func _x() -> void:\n\tvar text := FileAccess.get_file_as_string("res://src/core/flow.gd")\n';
  assert.deepEqual(lintL19([{ ...l19Reader, text: l19Reader.text + direct }], l19Root), []);
  assert.deepEqual(
    lintL19([l19Reader, { path: `${l19Root}/src/core/x.gd`, text: direct }], l19Root),
    [],
  );
});

test("L19 fails when the test scripts it reads do not include the shared reader", () => {
  for (const files of [[], [{ path: `${l19Root}/tests/a_test.gd`, text: "extends SceneTree\n" }]])
    assert.deepEqual(
      lintL19(files, l19Root).map((item) => formatFinding(item)),
      [
        `L19 ${l19Root}/tests/support/source_scan.gd:1 the shared source reader is not among the test scripts read, so L19 checked nothing; restore tests/support/source_scan.gd`,
      ],
    );
});

test("L19 passes the checked-out core-loop tests against its list, and its list only shrinks", () => {
  assert.equal(BASELINE_RULES.L19.shape, "keys");
  const baseline = JSON.parse(
    readFileSync(new URL("./sketch-lint.baseline.json", import.meta.url), "utf8"),
  );
  const raw = lintSketch("core-loop").filter((item) => item.rule === "L19");
  assert.ok(raw.length > 0);
  const strict = lintSketch("core-loop").filter((item) => item.rule === "L22");
  assert.deepEqual(
    applyBaseline([...raw, ...strict], { L19: baseline.L19, L22: baseline.L22 }, () => true),
    [],
  );
  const planted = {
    rule: "L19",
    path: `${l19Root}/tests/planted_test.gd`,
    line: 3,
    message: l19Message,
  };
  assert.deepEqual(
    applyBaseline([...raw, planted], { L19: baseline.L19 }, () => true).map((item) =>
      formatFinding(item),
    ),
    [`L19 ${l19Root}/tests/planted_test.gd:3 ${l19Message}`],
  );
  assert.deepEqual(
    baselineGrowth({ L19: baseline.L19 }, { L19: [...baseline.L19, planted.path] }).map(
      (item) => item.message,
    ),
    [
      `L19 list grew from ${baseline.L19.length} to ${baseline.L19.length + 1} entries (new: ${planted.path}): fix the offence instead of listing it${splitLine}`,
    ],
  );
  const [fixed, ...kept] = baseline.L19;
  assert.deepEqual(baselineGrowth({ L19: baseline.L19 }, { L19: kept }), []);
  assert.match(
    formatFinding(
      applyBaseline(
        raw.filter((item) => item.path !== fixed),
        { L19: baseline.L19 },
        () => true,
      )[0],
    ),
    /L19 no longer offends: remove from baseline/,
  );
});
