import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { deserialize, serialize } from "node:v8";
import { fileURLToPath } from "node:url";
import {
  CANONICAL_IDS,
  CONTACT_OWNERS,
  FAULT_SWITCHES,
  ID_COMPARE_LEGACY,
  L14_STATIC_VAR_BASELINE,
  L15_HZ_BASELINE,
  L28_SHOWN_POS_MOCK_BASELINE,
  applyBaseline,
  baselineFrom,
  formatFinding,
  lintExportOnly,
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
  parseLintArgs,
  lintL11,
  lintL12f,
  lintL13,
  lintL14,
  lintL14Baseline,
  lintL15,
  lintL15Baseline,
  lintL15Src,
  lintL15SrcBaseline,
  lintL16,
  lintL17,
  lintL18,
  lintL19,
  lintL20,
  lintL21,
  lintL22,
  lintL23,
  lintL24,
  lintL26,
  lintL40,
  lintL27,
  lintL27Owners,
  lintL28,
  lintL28Baseline,
  lintL29,
  lintL30,
  lintL31,
  lintL38,
  lintL39,
  lintL50,
  lintL52,
  lintL53,
  lintL55,
  lintL82,
  lintOrphanUids,
  lintSketch,
  lintPrint,
  lintSketchInParallel,
  lintWithFirstHalf,
  writeFirstHalf,
  loadCanonicalIds,
  parseBatchDriverRefs,
  parseBatchDriverVars,
  parseCanonicalIds,
  parseTuning,
  stripGdLineComment,
  syncBaseline,
} from "./sketch-lint.mjs";
import { lintNames } from "./source-names.mjs";
import { OLD_MAP_RULE } from "./old-maps.mjs";
import {
  extractGdEdges,
  isAllowedLayerEdge,
  lintArch,
  lintL11a,
  lintL11b,
  lintL12File,
  lintL25File,
} from "./sketch-lint-arch.mjs";
import {
  SOURCES,
  checkW9,
  lintFile,
  lintS8,
  lintS8Text,
  lintString,
  lintW8,
  lintWords,
  parseBoundKeys,
  parseNames,
  readRows,
  readUi,
} from "./sketch-lint-words.mjs";
import { contextNames } from "./sketch-lint-context.mjs";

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

test("code that an exported game skips or reads otherwise is told", () => {
  const ask = (text, rel = "src/world/a.gd") =>
    lintExportOnly("x/a.gd", rel, text).map(({ line }) => line);
  assert.deepEqual(ask("func f():\n\tassert(done.connect(_end) == OK)\n"), [2]);
  assert.deepEqual(ask("\tassert(rows.erase(id), 'gone')\n"), [1]);
  assert.deepEqual(
    ask("\tif OS.is_debug_build():\n\t\tEngineDebugger.send_message(a, b)\n"),
    [1, 2],
  );
  assert.deepEqual(ask('\tfor file in DirAccess.get_files_at("res://src/world"):\n'), [1]);
  assert.deepEqual(ask('\tassert(rows.has(id), "call .erase() first")\n'), []);
  assert.deepEqual(ask("\tassert(\n\t\tdone.connect(_end) == OK)\n"), [1]);
  assert.deepEqual(ask("\tassert(_load_all())\n"), [1]);
  assert.deepEqual(ask('\tif OS.has_feature("debug"):\n'), [1]);
  assert.deepEqual(ask('\tif OS.has_feature("editor"):\n'), []);
  assert.deepEqual(ask("\tassert(a > 0); rows.erase(id)\n"), []);
  assert.deepEqual(ask("\t# OS.is_debug_build()\n"), []);
  assert.deepEqual(ask('\tvar dir := DirAccess.open("res://src/ui")\n', "src/dev/a.gd"), []);
});

test("L9 sees a helper that reads the place of a parameter that is itself called position", () => {
  const text = "func f(position):\n\tfoo(x.\n\tposition.position)\n\nfunc g():\n\tf(player)\n";
  assert.deepEqual(
    lintL9("x/ui/a.gd", text, "src/ui/a.gd").map(({ line }) => line),
    [6],
  );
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

test("L11's frozen allow table matches the game source, and a planted branch in a listed file fails", () => {
  for (const [rel, row] of Object.entries(ID_COMPARE_LEGACY)) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    assert.deepEqual(lintL11(rel, rel, text), [], rel);
    assert.equal(lintL11(rel, rel, text, {}).length, row.sites, rel);
    for (const plant of [
      '\nfunc _planted(p):\n\tmatch p:\n\t\t"tarn":\n\t\t\tpass\n',
      '\nfunc _planted(p):\n\treturn p == &"tarn"\n',
      '\nfunc _planted(p):\n\treturn p == "tarn"\n',
    ]) {
      assert.equal(lintL11(rel, rel, text + plant).length, row.sites + 1, `${rel} ${plant}`);
    }
  }
});

test("L12f flags a write to a fault switch from game code, and passes reads, the declaration and the home's reset", () => {
  const switches = {
    lead_plant: { home: "src/combat/pack_pressure.gd", why: "a planted lead" },
    _test_pending: {
      home: "src/core/cosmetics.gd",
      why: "planted pending art",
    },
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
      lintL12f("x/world.gd", "src/world/world.gd", `func _go():\n\t${text}`, switches).map(
        (item) => `${item.rule} ${item.line}`,
      ),
      ["L12f 2"],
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
      lintL12f("x/world.gd", "src/world/world.gd", `func _go():\n\t${text}`, switches),
      [],
      text,
    );
  }
  const home =
    'static var lead_plant := ""\n\n\nstatic func reset_for_tests() -> void:\n\tlead_plant = ""\n\n\nstatic func lead() -> String:\n\treturn lead_plant\n';
  assert.deepEqual(
    lintL12f("x/pack_pressure.gd", "src/combat/pack_pressure.gd", home, switches),
    [],
  );
  const armed = `${home}\n\nstatic func arm() -> void:\n\tlead_plant = "full"\n`;
  assert.deepEqual(
    lintL12f("x/pack_pressure.gd", "src/combat/pack_pressure.gd", armed, switches).map(
      (item) => item.line,
    ),
    [13],
  );
  const borrowed = 'func reset_for_tests() -> void:\n\tPackPressure.lead_plant = ""\n';
  assert.equal(lintL12f("x/world.gd", "src/world/world.gd", borrowed, switches).length, 1);
  assert.match(
    lintL12f("x/pack_pressure.gd", "src/combat/pack_pressure.gd", "var other := 1\n", switches)[0]
      .message,
    /no longer declares: remove the entry/,
  );
  const faultHit = lintL12f(
    "x/world.gd",
    "src/world/world.gd",
    'func _go():\n\tlead_plant = "x"\n',
    switches,
  );
  const reachHit = lintL12File("x/world.gd", "func _go(other):\n\tother._secret = 1\n");
  assert.equal(faultHit[0].rule, "L12f");
  assert.equal(reachHit[0].rule, "L12");
  const afterBase = applyBaseline(
    [...faultHit, ...reachHit],
    { L12: { "x/world.gd": 1 } },
    () => true,
  );
  assert.deepEqual(
    afterBase.map((item) => `${item.rule} ${item.path}`),
    ["L12f x/world.gd"],
  );
});

test("L12f's switch table matches the game source, and a planted write from src/ fails", () => {
  const homes = new Set(Object.values(FAULT_SWITCHES).map((row) => row.home));
  for (const rel of homes) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    assert.deepEqual(lintL12f(rel, rel, text), [], rel);
  }
  const other = "src/world/world.gd";
  const world = readFileSync(path.join(sketchDir, other), "utf8");
  assert.deepEqual(lintL12f(other, other, world), []);
  for (const [name, row] of Object.entries(FAULT_SWITCHES)) {
    const home = readFileSync(path.join(sketchDir, row.home), "utf8");
    assert.match(home, new RegExp(`^(?:static\\s+)?var\\s+${name}\\b`, "m"), name);
    const plant = `\nfunc _planted(holder) -> void:\n\tholder.${name} = null\n`;
    assert.equal(lintL12f(row.home, row.home, home + plant).length, 1, `${row.home} ${name}`);
    assert.equal(lintL12f(other, other, world + plant).length, 1, `${other} ${name}`);
    assert.match(lintL12f(other, other, world + plant)[0].message, new RegExp(name));
    for (const write of [
      `holder.${name}[0] = null`,
      `holder.${name}.append(null)`,
      `holder.${name}.push_back(null)`,
    ]) {
      const indexed = `\nfunc _planted(holder) -> void:\n\t${write}\n`;
      assert.equal(lintL12f(other, other, world + indexed).length, 1, `${other} ${write}`);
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
    "sketches/core-loop/src/build/field_rig.gd",
    "src/build/field_rig.gd",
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
      "sketches/core-loop/src/build/field_rig.gd",
      "src/build/field_rig.gd",
      "static func _is_headless_audio() -> bool:\n\treturn AppShell.headless()\n",
    ),
    [],
  );
});

test("L8 passes a listed sim read, and flags a drifted count and a stale entry", () => {
  const allowed = {
    "src/presentation/hero_assets.gd": { sites: 1, why: "sight target" },
  };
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
    [
      {
        path: "t.gd",
        text: 'args = ["--wrong=1"]\nt.set_option("nope", "x")\n',
      },
    ],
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
    { rel: "unit/helper.gd", dir: false },
  ]);
  assert.equal(bad.length, 3);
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
  const baseline = {
    L1: ["a.gd", "fixed.gd", "gone.gd"],
    L2: [],
    L3: [],
    L4: [],
  };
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
    L11a: [],
    W1: {},
    W2: {},
    W4: {},
    W6: {},
    W7: {},
    W8: {},
    W9: {},
    S8: {},
    L11b: {},
    L12: {},
    L25: {},
    L18: {},
    L19: {},
    L20: {},
    L26: {},
    L41: {},
    L42: {},
    L43: {},
    L44: {},
    L45: {},
    L46: {},
    L47: {},
    L49: {},
    L53: {},
    L54: {},
    L61: {},
    L64s: {},
    L65b: {},
    L65w: {},
    L66: {},
    L67: {},
    L69: {},
    L71: {},
    L72: {},
    L73: {},
    L83: {},
    L78r: {},
    L78a: {},
  });
});

const wardenDress = (light) => `func _dress_warden(warden) -> void:
\tvar base := _warden_scene(WARDEN_BASE)
\twarden.add_child(base)
${light ? "\tvar cool := OmniLight3D.new()\n\tbase.add_child(cool)\n" : "\t# OmniLight3D.new() would be freed with the Warden\n"}`;
const owners = {
  "src/presentation/hero_assets.gd": {
    sites: 1,
    owner: "MossBay barge, session-lived",
  },
};

test("L55 flags a resource file that names a file which is gone", () => {
  const text = `[gd_resource type="Resource" format=3]

[ext_resource type="Shader" path="res://assets/materials/here.gdshader" id="1"]
[ext_resource type="Shader" uid="uid://x" path="res://assets/materials/gone.gdshader" id="2"]
`;
  const bad = lintL55("s/list.tres", text, (rel) => rel === "assets/materials/here.gdshader");
  assert.deepEqual(
    bad.map((item) => `${item.rule} ${item.line} ${item.unconditional}`),
    ["L55 4 true"],
  );
  assert.match(bad[0].message, /gone\.gdshader/);
});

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
let cachedCoreLoopFindings = null;
function coreLoopFindings() {
  if (!cachedCoreLoopFindings) cachedCoreLoopFindings = lintSketch("core-loop");
  return cachedCoreLoopFindings;
}
test("the lint on several threads finds what it finds on one", async () => {
  const alone = coreLoopFindings();
  assert.ok(new Set(alone.map((item) => item.rule)).size > 5);
  assert.deepEqual(await lintSketchInParallel("core-loop"), alone);
});
test("the lint in two halves finds what it finds in one, and takes no half of another run", async () => {
  const folder = mkdtempSync(path.join(os.tmpdir(), "lint-half-"));
  try {
    const file = path.join(folder, "half");
    await writeFirstHalf("core-loop", {}, file);
    assert.deepEqual(await lintWithFirstHalf("core-loop", {}, file), coreLoopFindings());
    await assert.rejects(
      lintWithFirstHalf("core-loop", { skipUnused: true }, file),
      /first half of another run/,
    );
    await assert.rejects(lintWithFirstHalf("core-loop", {}, `${file}-gone`), /ENOENT/);
    const { stamp, half } = deserialize(readFileSync(file));
    assert.equal(stamp, lintPrint("core-loop"), "a changed file gives another print");
    writeFileSync(file, serialize({ stamp: `${stamp}x`, half }));
    await assert.rejects(lintWithFirstHalf("core-loop", {}, file), /a file has changed since/);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});
const realNames = readFileSync(
  path.join(path.dirname(fileURLToPath(import.meta.url)), "sketch-lint-names.json"),
  "utf8",
);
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
    ["W9", "Run --heat=on for this shift"],
    ["W9", "Check boss.gd for details"],
    ["W9", "Glows in Palette.HAZARD"],
    ["W9", "Read WorldLook.ROWS next"],
    ["W9", "Enter park_dam now"],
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
  assert.match(empty.findings[0].message, /under the floor of 5800/);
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
  assert.deepEqual(
    lintString("src/core/line_rows.gd", 1, "Ask D. Ask that dog about my peg.", {
      ...wordCtx,
      voice: true,
    }),
    [],
  );
  assert.ok(
    lintString("src/core/line_rows.gd", 1, "Ask D. Press Z to winch.", {
      ...wordCtx,
      voice: true,
    }).some((item) => item.rule === "W4"),
  );
  assert.ok(
    lintString("src/core/line_rows.gd", 1, "You should Press E.", {
      ...wordCtx,
      voice: true,
    }).some((item) => item.rule === "W4"),
  );
  const badAug = lintString(
    "src/movement/augments.gd",
    21,
    "RMB fires and holds the line · release lets go · Z winches",
    wordCtx,
  );
  assert.deepEqual(badAug.map((item) => item.rule).sort(), ["W4", "W4", "W6"]);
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
  const hit = (filePath) => ({
    rule: "W6",
    path: filePath,
    line: 1,
    message: "m",
  });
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

test("L11 edge extractor captures preload, extends, class_name, load, and tscn while skipping assets and resource_path checks", () => {
  const files = [
    {
      rel: "src/core/dials.gd",
      text: "class_name ChallengeDials\nextends RefCounted\n",
    },
    {
      rel: "src/combat/pack.gd",
      text: [
        'const Base := preload("res://src/core/base.gd")',
        'extends "res://src/combat/actor.gd"',
        'var x = load("res://src/ui/popup.gd")',
        "var y := ChallengeDials.scale()",
        'var msg := "ChallengeDials in string"',
        'if obj.resource_path == "res://src/ui/ignored.gd":',
        "\tpass",
      ].join("\n"),
    },
    {
      rel: "src/combat/shadowed.gd",
      text: "const ChallengeDials := 1\nvar v := ChallengeDials\n",
    },
    {
      rel: "tools/support/ace_stub.gd",
      text: 'const TONE := preload("res://tests/fixtures/ace_stub/tone.ogg")\n',
    },
    {
      rel: "main.tscn",
      text: '[ext_resource type="Script" path="res://src/game.gd" id="1"]\n',
    },
  ];
  const edges = extractGdEdges(files);
  assert.deepEqual(
    edges.map((e) => [e.from, e.to, e.kind, e.compileTime]),
    [
      ["src/combat/pack.gd", "src/core/base.gd", "preload", true],
      ["src/combat/pack.gd", "src/combat/actor.gd", "extends", true],
      ["src/combat/pack.gd", "src/ui/popup.gd", "load", false],
      ["src/combat/pack.gd", "src/core/dials.gd", "class_name", true],
      ["main.tscn", "src/game.gd", "tscn", true],
    ],
  );
});

test("L11a detects compile-time SCCs and ignores runtime-only load cycles", () => {
  const edges = [
    {
      from: "src/a/one.gd",
      to: "src/b/two.gd",
      line: 1,
      kind: "preload",
      compileTime: true,
    },
    {
      from: "src/b/two.gd",
      to: "src/a/one.gd",
      line: 2,
      kind: "class_name",
      compileTime: true,
    },
    {
      from: "src/c/x.gd",
      to: "src/c/y.gd",
      line: 1,
      kind: "preload",
      compileTime: true,
    },
    {
      from: "src/c/y.gd",
      to: "src/c/x.gd",
      line: 3,
      kind: "load",
      compileTime: false,
    },
  ];
  const sccs = lintL11a(edges, "p");
  assert.deepEqual(
    sccs.map((f) => [f.rule, f.path]),
    [["L11a", "p/src/a/one.gd <-> p/src/b/two.gd"]],
  );
});

test("L11b enforces 7-tier DAG, strict boot allowlist, and unconditional test-import ban", () => {
  assert.equal(isAllowedLayerEdge("src/core/a.gd", "src/core/b.gd"), true);
  assert.equal(isAllowedLayerEdge("src/core/a.gd", "src/combat/b.gd"), false);
  assert.equal(isAllowedLayerEdge("src/build/a.gd", "src/movement/b.gd"), true);
  assert.equal(isAllowedLayerEdge("src/boss/a.gd", "src/world/b.gd"), false);
  assert.equal(isAllowedLayerEdge("src/boot/boot.gd", "src/core/app_shell.gd"), true);
  assert.equal(isAllowedLayerEdge("src/boot/boot.gd", "src/combat/combat.gd"), false);
  assert.equal(isAllowedLayerEdge("tools/harness.gd", "tests/helper.gd"), false);
  assert.equal(isAllowedLayerEdge("src/game.gd", "src/dev/dev_console.gd", false), true);
  assert.equal(isAllowedLayerEdge("src/game.gd", "src/dev/dev_console.gd", true), false);
  assert.equal(isAllowedLayerEdge("src/ui/hud.gd", "src/dev/dev_console.gd", false), false);
  assert.equal(isAllowedLayerEdge("src/dev/dev_console.gd", "src/ui/hud.gd", true), true);
  assert.equal(isAllowedLayerEdge("src/dev/dev_console.gd", "src/boot/boot.gd", true), false);
  assert.equal(isAllowedLayerEdge("src/dev/dev_console.gd", "tests/helper.gd", true), false);

  const devFindings = lintL11b(
    [
      {
        from: "src/game.gd",
        to: "src/dev/dev_console.gd",
        line: 10,
        kind: "load",
        compileTime: false,
      },
      {
        from: "src/game.gd",
        to: "src/dev/dev_console.gd",
        line: 11,
        kind: "preload",
        compileTime: true,
      },
      {
        from: "src/ui/hud.gd",
        to: "src/dev/dev_console.gd",
        line: 12,
        kind: "load",
        compileTime: false,
      },
    ],
    "p",
  );
  assert.deepEqual(
    devFindings.map((f) => [f.path, f.line]),
    [
      ["p/src/game.gd", 11],
      ["p/src/ui/hud.gd", 12],
    ],
  );

  const findings = lintL11b(
    [
      {
        from: "tools/harness.gd",
        to: "tests/helper.gd",
        line: 4,
        kind: "preload",
        compileTime: true,
      },
      {
        from: "src/core/a.gd",
        to: "src/ui/b.gd",
        line: 7,
        kind: "preload",
        compileTime: true,
      },
    ],
    "p",
  );
  assert.equal(findings.length, 2);
  const afterBaseline = applyBaseline(
    findings,
    { L11b: { "p/tools/harness.gd": 5, "p/src/core/a.gd": 1 } },
    () => true,
  );
  assert.equal(
    afterBaseline.some((f) => f.rule === "L11b" && f.path === "p/tools/harness.gd"),
    true,
  );
  assert.equal(
    afterBaseline.some((f) => f.rule === "L11b" && f.path === "p/src/core/a.gd"),
    false,
  );
});

test("L12 flags cross-file private reach-ins and reflection while exempting self, super, own members, and Godot virtuals", () => {
  const text = [
    "var _local_field := 0",
    "func _local_helper() -> void:",
    "\tpass",
    "func act(other, enemy) -> void:",
    "\tself._local_field = 1",
    "\tsuper._ready()",
    "\tother._local_field = 2",
    "\tother._local_helper()",
    "\tenemy._physics_process(0.016)",
    "\tenemy._secret_hp = 5",
    '\tvar v = enemy.get("_atk")',
    '\tenemy.call("_hidden_step")',
    '\tvar txt := "enemy._not_code"',
  ].join("\n");
  const hits = lintL12File("p/src/combat/a.gd", text);
  assert.deepEqual(
    hits.map((h) => [h.rule, h.line]),
    [
      ["L12", 10],
      ["L12", 11],
      ["L12", 12],
    ],
  );
});

test("the whole-file look of a rule lets no fault through that its line by line look finds", () => {
  const lines = (found) => found.map((item) => item.line);
  const odd = "a = 1\nb.\"c\" _hidden = 2\nd .\t_deep()\ne.call( '_far')\n";
  assert.deepEqual(lines(lintL12File("p/src/a.gd", odd)), [2, 3, 4]);
  const flags = [
    { path: "t.gd", text: '# "ghost"\nx = "--told=1"\ny = "--untold=1"\nz = "told"\n' },
  ];
  assert.deepEqual(lines(lintL3(flags, tuning)), [3]);
  const made = "var a = Foo.new # (1)\nvar b = Foo.new(\n2)\n";
  assert.deepEqual(lines(lintL40("p/src/a.gd", made)), [1]);
});

test("syncBaseline strictly ratchets downward and refuses any raised count, new SCC, or expanded SCC", () => {
  const current = {
    L1: [],
    L2: [],
    L3: [],
    L4: [],
    L11a: ["p/a.gd <-> p/b.gd <-> p/c.gd", "p/x.gd <-> p/y.gd"],
    W1: {},
    W2: {},
    W4: {},
    W6: {},
    W7: {},
    S8: {},
    L11b: { "p/a.gd": 3, "p/b.gd": 1 },
    L12: { "p/a.gd": 5 },
  };
  const shrunk = syncBaseline(
    [
      { rule: "L11a", path: "p/a.gd <-> p/b.gd", line: 1, message: "scc" },
      { rule: "L11b", path: "p/a.gd", line: 2, message: "up" },
      { rule: "L12", path: "p/a.gd", line: 3, message: "priv" },
      { rule: "L12", path: "p/a.gd", line: 4, message: "priv" },
    ],
    current,
  );
  assert.equal(shrunk.ok, true);
  assert.deepEqual(shrunk.baseline.L11a, ["p/a.gd <-> p/b.gd"]);
  assert.deepEqual(shrunk.baseline.L11b, { "p/a.gd": 1 });
  assert.deepEqual(shrunk.baseline.L12, { "p/a.gd": 2 });
  assert.ok(shrunk.lowered >= 3 && shrunk.removed >= 2);

  const raisedCount = syncBaseline(
    [
      { rule: "L11b", path: "p/b.gd", line: 1, message: "up" },
      { rule: "L11b", path: "p/b.gd", line: 2, message: "up" },
    ],
    current,
  );
  assert.equal(raisedCount.ok, false);

  const expandedScc = syncBaseline(
    [
      {
        rule: "L11a",
        path: "p/a.gd <-> p/b.gd <-> p/c.gd <-> p/d.gd",
        line: 1,
        message: "scc",
      },
    ],
    current,
  );
  assert.equal(expandedScc.ok, false);

  assert.equal(parseLintArgs(["--sketch", "core-loop", "--sync-baseline"]).syncBaseline, true);
  assert.equal(parseLintArgs(["--sketch", "core-loop"]).skipModelCheck, false);
  assert.equal(parseLintArgs(["--sketch", "core-loop", "--skip-model-check"]).skipModelCheck, true);
  assert.equal(parseLintArgs(["--first-half", "a"]).firstHalf, "a");
  assert.equal(parseLintArgs(["--second-half", "a"]).secondHalf, "a");
  for (const argv of [["--first-half"], ["--second-half", "--sketch", "core-loop"]])
    assert.throws(() => parseLintArgs(argv), /needs the name of its file/);
  assert.equal(parseLintArgs(["--sketch", "core-loop"]).skipUnused, false);
  assert.equal(parseLintArgs(["--sketch", "core-loop", "--skip-unused-names"]).skipUnused, true);
  assert.equal(
    parseLintArgs(["--sketch", "core-loop", "--update-arch-baseline"]).syncBaseline,
    true,
  );
});

test("L14 passes the checked-out core-loop src tree and parses test_batch_driver refs", () => {
  const driverText = readFileSync(path.join(sketchDir, "tools", "test_batch_driver.gd"), "utf8");
  const refs = parseBatchDriverRefs(driverText);
  assert.ok(refs.size >= 80, `expected >= 80 driver refs, got ${refs.size}`);
  assert.ok(refs.has("src/build/parts.gd"));
  assert.ok(refs.has("src/core/challenge_dials.gd"));
  assert.ok(L14_STATIC_VAR_BASELINE.size > 0);
  const findings = coreLoopFindings().filter((item) => item.rule === "L14");
  assert.deepEqual(findings, []);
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
  const emptyRefs = parseBatchDriverRefs("extends RefCounted\n");
  const bad = lintL14(file, rel, srcWithReset, emptyRefs, new Set());
  assert.equal(bad.length, 1);
  assert.equal(bad[0].rule, "L14");
  assert.equal(bad[0].line, 3);
  assert.match(bad[0].message, /_leaked_cache/);
  assert.match(bad[0].message, /sketches\/core-loop\/tools\/test_batch_driver\.gd _reset\(\)/);
  assert.match(bad[0].message, /clear _leaked_cache in the script's reset method/);

  const driverWithPath =
    'const Planted := preload("res://src/presentation/planted_craft_cache.gd")\n';
  const wiredRefs = parseBatchDriverRefs(driverWithPath);
  const wiredVars = parseBatchDriverVars(driverWithPath);
  assert.deepEqual(lintL14(file, rel, srcWithReset, wiredRefs, new Set(), wiredVars), []);

  const srcSecondLeak = [
    "extends RefCounted",
    "",
    "static var _leaked_cache := {}",
    "static var _second_leak := {}",
    "static func reset_for_tests() -> void:",
    "\t_leaked_cache.clear()",
    "",
  ].join("\n");
  const secondBad = lintL14(file, rel, srcSecondLeak, wiredRefs, new Set(), wiredVars);
  assert.equal(secondBad.length, 1);
  assert.equal(secondBad[0].rule, "L14");
  assert.equal(secondBad[0].line, 4);
  assert.match(secondBad[0].message, /_second_leak/);
  assert.match(
    secondBad[0].message,
    /sketches\/core-loop\/tools\/test_batch_driver\.gd _reset\(\)/,
  );
  assert.match(secondBad[0].message, /clear _second_leak in the script's reset method/);

  const driverDirect = `${driverWithPath}func _reset() -> void:\n\tPlanted._second_leak = {}\n`;
  assert.deepEqual(
    lintL14(
      file,
      rel,
      srcSecondLeak,
      parseBatchDriverRefs(driverDirect),
      new Set(),
      parseBatchDriverVars(driverDirect),
    ),
    [],
  );

  const baselined = new Set([`${rel}:_leaked_cache`]);
  assert.deepEqual(lintL14(file, rel, srcWithReset, emptyRefs, baselined), []);
  assert.deepEqual(
    lintL14(file, rel, "# static var _commented := {}\nvar ok := 1\n", emptyRefs, new Set()),
    [],
  );
});

test("L15 passes the checked-out core-loop tests tree and blocks a 60 Hz literal in find_in_fight_test.gd", () => {
  assert.ok(Object.keys(L15_HZ_BASELINE).length > 0);
  const findings = coreLoopFindings().filter((item) => item.rule === "L15");
  assert.deepEqual(findings, []);
  const findRel = "tests/find_in_fight_test.gd";
  const findText = readFileSync(path.join(sketchDir, findRel), "utf8");
  const regressed = `${findText}\nconst REGRESSED_FRAMES := int(ScreenBusy.FIND_HOLD * 60.0)\n`;
  const bad = lintL15(`sketches/core-loop/${findRel}`, findRel, regressed);
  assert.equal(bad.length, 1);
  assert.match(bad[0].message, /Engine\.physics_ticks_per_second/);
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
  const shrunk = lintL15(file, rel, badSrc, { [rel]: 4 });
  assert.equal(shrunk.length, 1);
  assert.match(shrunk[0].message, /fell to 3 from 4: lower L15_HZ_BASELINE to 3/);
  const ratcheted = lintL15(file, rel, badSrc, { [rel]: 2 });
  assert.equal(ratcheted.length, 3);
  assert.match(ratcheted[0].message, /Engine\.physics_ticks_per_second/);
  assert.match(ratcheted[0].message, /L15_HZ_BASELINE allows 2/);
});

test("L16 blocks FileAccess.get_file_as_string/get_sha256 res://src/ SHA-pinning and allows behavioral and asset hashes", () => {
  const file = "sketches/core-loop/tests/planted_sha_pin_test.gd";
  const badReadSha = [
    "extends SceneTree",
    'const PIN := "deadbeef"',
    "func _run() -> void:",
    '\tvar source := FileAccess.get_file_as_string("res://src/boss/boss.gd")',
    '\tassert(source.get_slice("a", 0).sha256_text() == PIN)',
    "",
  ].join("\n");
  const bad1 = lintL16(file, badReadSha);
  assert.equal(bad1.length, 1);
  assert.equal(bad1[0].rule, "L16");
  assert.equal(bad1[0].line, 5);
  assert.match(bad1[0].message, /SHA-pinning/);

  const badDirectSha = [
    "extends SceneTree",
    "func _run() -> void:",
    '\tassert(FileAccess.get_sha256("res://src/world/device.gd") == "abc")',
    "",
  ].join("\n");
  const bad2 = lintL16(file, badDirectSha);
  assert.equal(bad2.length, 1);
  assert.equal(bad2[0].rule, "L16");
  assert.equal(bad2[0].line, 3);

  const assetHash = [
    "extends SceneTree",
    "func _run() -> void:",
    '\tvar d := FileAccess.get_sha256("res://assets/models/props.glb")',
    "\tvar trace := JSON.stringify([1, 2]).sha256_text()",
    "",
  ].join("\n");
  assert.deepEqual(lintL16(file, assetHash), []);

  const telemetryWithSrcTokenCheck = [
    "extends SceneTree",
    "func _run() -> void:",
    '\tvar src := FileAccess.get_file_as_string("res://src/combat/enemy.gd")',
    '\tassert(not src.contains("_muzzle"))',
    '\tvar line := "|".join(["a", "b"])',
    '\tassert(line.md5_text() == "abc")',
    "",
  ].join("\n");
  assert.deepEqual(lintL16(file, telemetryWithSrcTokenCheck), []);

  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L16"),
    [],
  );
});

test("L17 blocks edit-watcher/session-residue comments, allows present-tense invariants and wrapped prose, and passes core-loop", () => {
  const file = "sketches/core-loop/src/combat/planted_residue.gd";
  const badSrc = [
    "extends RefCounted",
    "# removed old fallback timer",
    "var x := 1 # deleted legacy path",
    "# used to live in combat.gd",
    "# previously this called reset_all()",
    "# formerly named old_bar",
    "# no longer needed after wave 4",
    "# replaced old loop with sim clock",
    "# old logic was removed",
    "",
  ].join("\n");
  const bad = lintL17(file, badSrc);
  assert.deepEqual(
    bad.map((item) => `${item.rule} ${item.line}`),
    ["L17 2", "L17 3", "L17 4", "L17 5", "L17 6", "L17 7", "L17 8", "L17 9"],
  );
  assert.match(bad[0].message, /session-residue/);

  const goodSrc = [
    "extends RefCounted",
    "# Posture drains at 12 per second after 3 s without a hit.",
    "# Parts are",
    "# removed from the pool once taken by the player.",
    "# Keep the speed cap above cruise so a ram",
    "# used to break plates stays reachable.",
    'var note := "# removed old string literal is not a comment"',
    "func step() -> void:",
    "\t# Clamp dt to one sim frame so physics stays deterministic.",
    "\tpass",
    "",
  ].join("\n");
  assert.deepEqual(lintL17(file, goodSrc), []);

  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L17"),
    [],
  );
});

test("stripGdLineComment preserves # inside quotes and triple quotes, and L14/L15 respect string literals", () => {
  assert.equal(stripGdLineComment('var s := "# keep" # drop'), 'var s := "# keep" ');
  assert.equal(stripGdLineComment("var s := '# keep' # drop"), "var s := '# keep' ");
  assert.equal(stripGdLineComment('var s := "a\\"b#c" # tail'), 'var s := "a\\"b#c" ');
  assert.equal(
    stripGdLineComment('var s := """has "inner" and # keep""" # tail'),
    'var s := """has "inner" and # keep""" ',
  );
  assert.equal(
    stripGdLineComment("var s := '''has 'inner' and # keep''' # tail"),
    "var s := '''has 'inner' and # keep''' ",
  );

  const l14File = "sketches/core-loop/src/combat/planted_l14_hash.gd";
  const l14Rel = "src/combat/planted_l14_hash.gd";
  const l14Driver = new Set([l14Rel]);
  const l14Good = [
    "extends RefCounted",
    "static var _cache := {}",
    "static func reset_for_tests() -> void:",
    '\tvar tag := "#"; _cache.clear()',
    "",
  ].join("\n");
  assert.deepEqual(lintL14(l14File, l14Rel, l14Good, l14Driver, new Set()), []);

  const l14CommentOnly = [
    "extends RefCounted",
    "static var _cache := {}",
    "static func reset_for_tests() -> void:",
    "\t# _cache.clear()",
    "\tpass",
    "",
  ].join("\n");
  assert.equal(lintL14(l14File, l14Rel, l14CommentOnly, l14Driver, new Set()).length, 1);

  const l15File = "sketches/core-loop/tests/planted_l15_hash_test.gd";
  const l15Rel = "tests/planted_l15_hash_test.gd";
  const l15BadAfterHash = [
    "extends SceneTree",
    "func _run() -> void:",
    "\tawait physics_frame",
    '\tvar tag := "#"; var dt := 1.0 / 60.0',
    "",
  ].join("\n");
  const l15Bad = lintL15(l15File, l15Rel, l15BadAfterHash, {});
  assert.equal(l15Bad.length, 1);
  assert.equal(l15Bad[0].rule, "L15");
  assert.equal(l15Bad[0].line, 4);

  const l15GoodInComment = [
    "extends SceneTree",
    "func _run() -> void:",
    "\tawait physics_frame",
    "\tvar dt := 1.0 / float(Engine.physics_ticks_per_second) # not 1.0 / 60.0",
    "",
  ].join("\n");
  assert.deepEqual(lintL15(l15File, l15Rel, l15GoodInComment, {}), []);
});

test("L18: flags GeometryInstance3D.transparency writes and allows BaseMaterial3D.TRANSPARENCY_*", () => {
  const bad = [
    "extends Node3D",
    "func _fade(mesh: MeshInstance3D) -> void:",
    "\tmesh.transparency = 0.5",
  ].join("\n");
  const hits = lintL18("sketches/core-loop/src/world/planted_l18.gd", bad);
  assert.equal(hits.length, 1);
  assert.equal(hits[0].rule, "L18");
  assert.equal(hits[0].line, 3);

  const clean = [
    "extends Node3D",
    "func _mat(mat: StandardMaterial3D) -> void:",
    "\tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA",
    "\tif mat.transparency == 0:",
    "\t\tpass",
  ].join("\n");
  assert.deepEqual(lintL18("sketches/core-loop/src/world/planted_l18_ok.gd", clean), []);
});

test("L19: flags non-static Node methods or lambdas bound to WorkerThreadPool and allows static funcs", () => {
  const badLambda = [
    "extends Node3D",
    "func _start() -> void:",
    "\tWorkerThreadPool.add_task(func(): pass)",
  ].join("\n");
  assert.equal(lintL19("sketches/core-loop/src/world/planted_l19_a.gd", badLambda).length, 1);

  const badMethod = [
    "extends Node",
    "func _work() -> void:",
    "\tpass",
    "func _start() -> void:",
    "\tWorkerThreadPool.add_group_task(_work, 4)",
  ].join("\n");
  const hits = lintL19("sketches/core-loop/src/world/planted_l19_b.gd", badMethod);
  assert.equal(hits.length, 1);
  assert.equal(hits[0].rule, "L19");

  const cleanStatic = [
    "extends Node",
    "static func _work() -> void:",
    "\tpass",
    "func _start() -> void:",
    "\tWorkerThreadPool.add_task(_work)",
  ].join("\n");
  assert.deepEqual(lintL19("sketches/core-loop/src/world/planted_l19_ok.gd", cleanStatic), []);
});

test("L20: enforces strict static typing across src with unconditional audio files and return/const checks", () => {
  const bad = [
    "extends RefCounted",
    "var loose = 1",
    "static func bad_fn(a, b: int) -> int:",
    "\treturn b",
    "static func no_ret(a: int):",
    "\treturn a",
  ].join("\n");
  const hits = lintL20(
    "sketches/core-loop/src/presentation/synth.gd",
    "src/presentation/synth.gd",
    bad,
  );
  assert.equal(hits.length, 3);
  assert.ok(hits.every((h) => h.rule === "L20" && h.unconditional === true));

  const clean = [
    "extends RefCounted",
    "var typed: int = 1",
    "var inferred := 2",
    "static func good_fn(a: int, b := 3) -> int:",
    "\treturn a + b",
  ].join("\n");
  assert.deepEqual(
    lintL20("sketches/core-loop/src/presentation/harmony.gd", "src/presentation/harmony.gd", clean),
    [],
  );
  const otherHits = lintL20("sketches/core-loop/src/world/other.gd", "src/world/other.gd", bad);
  assert.equal(otherHits.length, 3);
  assert.equal(otherHits.filter((h) => h.unconditional).length, 1);
  assert.match(
    otherHits.find((h) => h.unconditional).message,
    /untyped return type on func no_ret/,
  );
  assert.equal(otherHits.filter((h) => !h.unconditional).length, 2);
});

test("L21: verifies export_presets.cfg include_filter coverage for raw res:// assets", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-l21-"));
  try {
    mkdirSync(path.join(tmp, "src"), { recursive: true });
    mkdirSync(path.join(tmp, "assets"), { recursive: true });
    writeFileSync(path.join(tmp, "assets", "data.bin"), "ok");
    writeFileSync(path.join(tmp, "src", "loader.gd"), 'const DATA := "res://assets/data.bin"\n');
    const badPreset = [
      "[preset.0]",
      'name="Linux x64"',
      'include_filter=""',
      'exclude_filter=""',
      "[preset.0.options]",
    ].join("\n");
    writeFileSync(path.join(tmp, "export_presets.cfg"), badPreset);
    const badHits = lintL21(tmp, "sketches/planted", ["Linux x64"]);
    assert.ok(badHits.length > 0);
    assert.equal(badHits[0].rule, "L21");

    const goodPreset = badPreset.replace('include_filter=""', 'include_filter="*.bin"');
    writeFileSync(path.join(tmp, "export_presets.cfg"), goodPreset);
    assert.deepEqual(lintL21(tmp, "sketches/planted", ["Linux x64"]), []);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("L22: enforces WordBudget.CAPTION_MIN_PX (>= 15px) floor in src/ui/", () => {
  const bad = [
    "extends Control",
    "const TINY_FONT := 12",
    "func _ready() -> void:",
    '\tadd_theme_font_size_override("font_size", 11)',
  ].join("\n");
  const hits = lintL22("sketches/core-loop/src/ui/planted_l22.gd", "src/ui/planted_l22.gd", bad);
  assert.equal(hits.length, 2);
  assert.ok(hits.every((h) => h.rule === "L22"));

  const clean = [
    "extends Control",
    "const GOOD_FONT := 15",
    "func _ready() -> void:",
    '\tadd_theme_font_size_override("font_size", 18)',
  ].join("\n");
  assert.deepEqual(
    lintL22("sketches/core-loop/src/ui/planted_l22_ok.gd", "src/ui/planted_l22_ok.gd", clean),
    [],
  );
});

test("L23: guards tests and src against call_deferred targeting typed Node callbacks", () => {
  const bad = [
    "extends SceneTree",
    "func _check(target: Node3D) -> void:",
    "\tpass",
    "func _run(node: Node3D) -> void:",
    '\tcall_deferred("_check", node)',
    "\t_check.call_deferred(node)",
  ].join("\n");
  const hits = lintL23("sketches/core-loop/tests/planted_l23_test.gd", bad);
  assert.equal(hits.length, 2);
  assert.ok(hits.every((h) => h.rule === "L23"));

  const srcHits = lintL23(
    "sketches/core-loop/src/ui/planted_l23.gd",
    "extends Control\nfunc _focus(card: Control) -> void:\n\tpass\nfunc _open(card) -> void:\n\t_focus.call_deferred(card)\n",
  );
  assert.deepEqual(
    srcHits.map((h) => `${h.rule} ${h.line}`),
    ["L23 5"],
  );

  const clean = [
    "extends SceneTree",
    "func _run() -> void:",
    "\tpass",
    "func _check(target) -> void:",
    "\tpass",
    "func _init() -> void:",
    "\t_run.call_deferred()",
    '\tcall_deferred("_check", null)',
  ].join("\n");
  assert.deepEqual(lintL23("sketches/core-loop/tests/planted_l23_ok_test.gd", clean), []);
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L23"),
    [],
  );
});

test("L24: bans networking classes in sketches/core-loop/src/", () => {
  const bad = [
    "extends Node",
    "var http := HTTPRequest.new()",
    "var ws := WebSocketPeer.new()",
    "var peer := ENetMultiplayerPeer.new()",
    "var api: MultiplayerAPI",
  ].join("\n");
  const hits = lintL24("sketches/core-loop/src/core/planted_l24.gd", bad);
  assert.equal(hits.length, 4);
  assert.ok(hits.every((h) => h.rule === "L24"));

  const clean = [
    "extends Node",
    "func _ready() -> void:",
    "\t# HTTPRequest is never used offline",
    "\tpass",
  ].join("\n");
  assert.deepEqual(lintL24("sketches/core-loop/src/core/planted_l24_ok.gd", clean), []);
});

test("W8: catches overtime copy collisions in shift_board.gd SEEDS run_modifier rows", () => {
  const planted = [
    "extends RefCounted",
    "const SEEDS := {",
    '\t"overtime": {"kind": "run_modifier", "gate": "first_warden",',
    '\t\t"text": "Overtime wakes Wardens one tick early and pays one more panel."},',
    '\t"shift_bonus": {"kind": "run_modifier", "gate": "mark_sable", "name": "Overtime Shift",',
    '\t\t"text": "Extra scrap in overtime."},',
    '\t"dam_night": {"kind": "stage_variant", "gate": "brindle_routed",',
    '\t\t"text": "Night overtime lights stay on."},',
    '\t"crew_short": {"kind": "run_modifier", "gate": "mark_sable",',
    '\t\t"text": "Short crew means no dam shop and a cache instead."},',
    "}",
  ].join("\n");
  const hits = lintW8("sketches/core-loop/src/core/shift_board.gd", planted);
  assert.equal(hits.length, 3);
  assert.ok(hits.every((h) => h.rule === "W8"));
  assert.deepEqual(
    hits.map((h) => h.line),
    [4, 5, 6],
  );
});

test("L25: flags cross-file private ._ reach-ins in tests and allows own privates and public API", () => {
  const planted = [
    "extends SceneTree",
    'var _t := T.new("planted")',
    "func _helper() -> void:",
    "\tpass",
    "func _initialize() -> void:",
    "\tvar done := _fresh()",
    '\t_t.check("bad dot", done._doc.has("pilots"))',
    '\t_t.check("bad reflect", done.get("_hidden") == null)',
    "\tself._helper()",
    '\t_t.eq("ok public", done.has_pilot("tarn"), true)',
  ].join("\n");
  const hits = lintL25File("sketches/core-loop/tests/planted_l25_test.gd", planted);
  assert.equal(hits.length, 2);
  assert.ok(hits.every((h) => h.rule === "L25"));
  assert.deepEqual(
    hits.map((h) => h.line),
    [7, 8],
  );
});

test("L26: flags *_test.gd files with no real assertion or verdict call", () => {
  const emptyTest = [
    "extends SceneTree",
    "func _initialize() -> void:",
    "\t# assert(true) in comment does not count",
    '\tprint("PASS")',
    "\tquit(0)",
  ].join("\n");
  const badHits = lintL26("sketches/core-loop/tests/planted_l26_test.gd", emptyTest);
  assert.equal(badHits.length, 1);
  assert.equal(badHits[0].rule, "L26");

  const realTest = [
    "extends SceneTree",
    "func _initialize() -> void:",
    '\t_t.eq("real check", 1, 1)',
    "\tquit(_t.verdict())",
  ].join("\n");
  assert.deepEqual(lintL26("sketches/core-loop/tests/planted_l26_ok_test.gd", realTest), []);

  const subclassTest = [
    'extends "res://tests/bot_six_pilots_test.gd"',
    "func _pilot() -> String:",
    '\treturn "tarn"',
  ].join("\n");
  assert.deepEqual(lintL26("sketches/core-loop/tests/planted_l26_sub_test.gd", subclassTest), []);
  assert.deepEqual(lintL26("sketches/core-loop/tests/support/helper.gd", emptyTest), []);
});

test("L40: flags a script's .new handed over as a value, which the exported game cannot compile", () => {
  const planted = [
    "func setup() -> void:",
    "\tCourse.set_view(Flood.new)",
    '\tCourse.set_view(Callable(Flood, "new"))',
    "\tvar made := Flood.new ()",
    '\tprint("Flood.new") # Flood.new',
  ].join("\n");
  const hits = lintL40("sketches/core-loop/src/presentation/planted.gd", planted);
  assert.deepEqual(
    hits.map((h) => [h.rule, h.line]),
    [["L40", 2]],
  );
});

test("L22: enforces >= 15px floor in src/presentation/ and on draw_string 6th arg", () => {
  const planted = [
    "extends Node2D",
    "const TINY_FONT := 12",
    "func _draw() -> void:",
    '\tcanvas.draw_string(font, Vector2(1.0, 2.0), "hi, there", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)',
    '\tdraw_string_outline(font, pos, "ok", HORIZONTAL_ALIGNMENT_LEFT, -1,',
    "\t\t14, 4, color)",
  ].join("\n");
  const hits = lintL22(
    "sketches/core-loop/src/presentation/planted_l22.gd",
    "src/presentation/planted_l22.gd",
    planted,
  );
  assert.deepEqual(
    hits.map((h) => `${h.rule} ${h.line}`),
    ["L22 2", "L22 4", "L22 6"],
  );

  const clean = [
    "extends Node2D",
    "const GOOD_FONT := 15",
    "func _draw() -> void:",
    '\tvar note := "draw_string(f, p, t, 0, -1, 10, c)"',
    "\t# draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)",
    '\tdraw_string(font, Vector2(1.0, 2.0), "hi, there", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)',
    '\tdraw_string(font, pos, "ok", HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.CAPTION, color)',
  ].join("\n");
  assert.deepEqual(
    lintL22(
      "sketches/core-loop/src/presentation/planted_l22_ok.gd",
      "src/presentation/planted_l22_ok.gd",
      clean,
    ),
    [],
  );
  assert.deepEqual(
    lintL22("sketches/core-loop/src/combat/other.gd", "src/combat/other.gd", planted),
    [],
  );
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L22"),
    [],
  );
});

test("W9: flags leaked CLI flags, .gd filenames, and internal symbol/ID prefixes in player copy", () => {
  const planted = [
    "Pass --self-play=1 to launch",
    "Open src/boss/boss.gd for stats",
    "Tint with Palette.AMBER",
    "Look up WorldLook.ROWS",
    "Drop into park_flume",
  ];
  for (const value of planted) {
    assert.ok(checkW9(value).length > 0, `checkW9 missed "${value}"`);
    assert.ok(codesOf(value).includes("W9"), `lintString missed W9 for "${value}"`);
    assert.ok(codesOf(value, true).includes("W9"), `voice string missed W9 for "${value}"`);
  }
  const clean = [
    "Back at the park before sundown.",
    "Two-piece hull holds steady.",
    "Check the spillway gauge.",
    "World look holds steady at dusk.",
  ];
  for (const value of clean) {
    assert.deepEqual(checkW9(value), [], `checkW9 false positive on "${value}"`);
  }
  const rel = "src/ui/camp_menu.gd";
  const text = readFileSync(path.join(sketchDir, rel), "utf8");
  const source = SOURCES.find((entry) => entry.read === "ui");
  const lines = text.split("\n");
  const at = lines.findIndex((line) => line.startsWith("func "));
  lines.splice(at + 1, 0, '\tgame.hud.toast("Enter park_dam with --heat=on via boss.gd")');
  const after = lintFile(rel, lines.join("\n"), source, wordCtx);
  const w9OnLine = after.findings.filter((item) => item.line === at + 2 && item.rule === "W9");
  assert.equal(w9OnLine.length, 3);
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "W9"),
    [],
  );
});

test("L11: dynamically parses canonical stage/world/pilot IDs and catches newly added IDs", () => {
  const liveIds = loadCanonicalIds(sketchDir);
  assert.deepEqual(liveIds, CANONICAL_IDS);

  const syntheticIds = parseCanonicalIds({
    parkDefs: 'const PARKS := [\n\t{"map": "park_sluice", "name": "Sluice"},\n]\n',
    alphaDefs: 'const DEFS := [\n\t{"map": "basin", "name": "Basin"},\n]\n',
    classDef:
      'static func all() -> Array:\n\treturn [make({"id": "spark_rigger", "role": "Zip"})]\n',
  });
  assert.deepEqual(syntheticIds, ["park_sluice", "basin", "spark_rigger"]);

  const planted = [
    'if map_id == "park_sluice":\n\tpass\n',
    'if world_id != &"basin":\n\tpass\n',
    'match pilot_id:\n\t"spark_rigger":\n\t\treturn 1\n',
    'if pilot_id.begins_with("spark_rigger"):\n\tpass\n',
  ];
  for (const src of planted) {
    assert.equal(
      lintL11("x/foo.gd", "src/combat/foo.gd", src, {}, undefined, syntheticIds).length,
      1,
      src,
    );
  }
  assert.deepEqual(
    lintL11(
      "x/foo.gd",
      "src/combat/foo.gd",
      'var row := {"map": "park_sluice", "pilot": "spark_rigger"}\n',
      {},
      undefined,
      syntheticIds,
    ),
    [],
  );

  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-lint-l11-"));
  try {
    assert.throws(() => loadCanonicalIds(tmp), /parsed 0 canonical IDs/);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("L14: fails on stale or newly-reset baseline entries and deleted files", () => {
  const file = "sketches/core-loop/src/presentation/planted_stale.gd";
  const rel = "src/presentation/planted_stale.gd";
  const driverText = 'const Planted := preload("res://src/presentation/planted_stale.gd")\n';
  const wiredRefs = parseBatchDriverRefs(driverText);
  const wiredVars = parseBatchDriverVars(driverText);
  const baseline = new Set([`${rel}:_cache`]);

  const nowReset = [
    "extends RefCounted",
    "static var _cache := {}",
    "static func reset_for_tests() -> void:",
    "\t_cache.clear()",
  ].join("\n");
  const resetStale = lintL14(file, rel, nowReset, wiredRefs, baseline, wiredVars);
  assert.equal(resetStale.length, 1);
  assert.equal(resetStale[0].rule, "L14");
  assert.match(resetStale[0].message, /no longer an unreset static var: remove the entry/);

  const removedVar = "extends RefCounted\nvar inst := 1\n";
  const removedStale = lintL14(file, rel, removedVar, wiredRefs, baseline, wiredVars);
  assert.equal(removedStale.length, 1);
  assert.match(removedStale[0].message, /no longer an unreset static var: remove the entry/);

  const missingFile = lintL14Baseline(new Set(), "sketches/core-loop", baseline);
  assert.equal(missingFile.length, 1);
  assert.equal(missingFile[0].rule, "L14");
  assert.match(missingFile[0].message, /whose file is gone: remove the entry/);
});

test("L15: flags hardcoded 90/120 Hz literals and fails on shrunk, empty, or deleted baseline entries", () => {
  const file = "sketches/core-loop/tests/planted_hz_test.gd";
  const rel = "tests/planted_hz_test.gd";
  const planted = [
    "extends SceneTree",
    "const DT90 := 1.0 / 90.0",
    "const DT90_INT := 1.0 / 90",
    "const DT120 := 1.0 / 120.0",
    "const DT120_INT := 1.0 / 120",
    "const F90 := int(2.0 * 90.0)",
    "const F120 := int(2.0 * 120.0)",
    "func _wait() -> void:",
    "\tawait physics_frame",
  ].join("\n");
  const bad = lintL15(file, rel, planted, {});
  assert.deepEqual(
    bad.map((item) => `${item.rule} ${item.line}`),
    ["L15 2", "L15 3", "L15 4", "L15 5", "L15 6", "L15 7"],
  );
  assert.match(bad[0].message, /Engine\.physics_ticks_per_second/);

  assert.deepEqual(lintL15(file, rel, planted, { [rel]: 6 }), []);
  const shrunk = lintL15(file, rel, planted, { [rel]: 8 });
  assert.equal(shrunk.length, 1);
  assert.match(shrunk[0].message, /fell to 6 from 8: lower L15_HZ_BASELINE to 6/);

  const clean = [
    "extends SceneTree",
    "func _wait() -> void:",
    "\tvar dt := 1.0 / float(Engine.physics_ticks_per_second)",
    "\tawait physics_frame",
  ].join("\n");
  const zeroLeft = lintL15(file, rel, clean, { [rel]: 2 });
  assert.equal(zeroLeft.length, 1);
  assert.match(zeroLeft[0].message, /remove the entry/);

  const deleted = lintL15Baseline(new Set(), "sketches/core-loop", {
    [rel]: 1,
  });
  assert.equal(deleted.length, 1);
  assert.equal(deleted[0].rule, "L15");
  assert.match(deleted[0].message, /test file that is gone: remove the entry/);
});

test("L27: enforces CONTACT_OWNERS for Jolt contact/overlap queries and catches drift and stale entries", () => {
  const contactOwners = {
    "src/movement/ball_rules.gd": { sites: 1, why: "sorted contacts" },
  };
  const plantedMethods = [
    "for i in body_state.get_contact_count():\n\tpass\n",
    "var hit := body.get_colliding_bodies()\n",
    "var bodies := area.get_overlapping_bodies()\n",
    "var areas := area.get_overlapping_areas()\n",
  ];
  for (const src of plantedMethods) {
    const hits = lintL27("x/foo.gd", "src/combat/foo.gd", src, contactOwners);
    assert.deepEqual(
      hits.map((h) => `${h.rule} ${h.line}`),
      ["L27 1"],
      src,
    );
    assert.match(hits[0].message, /CONTACT_OWNERS does not list/);
  }
  const cleanCommentsAndStrings = [
    "# body_state.get_contact_count()",
    'var note := "area.get_overlapping_bodies()"',
    "var ok := true",
  ].join("\n");
  assert.deepEqual(
    lintL27("x/foo.gd", "src/combat/foo.gd", cleanCommentsAndStrings, contactOwners),
    [],
  );

  const one = "for i in body_state.get_contact_count():\n\tpass\n";
  assert.deepEqual(
    lintL27("x/ball_rules.gd", "src/movement/ball_rules.gd", one, contactOwners),
    [],
  );
  const drifted = lintL27(
    "x/ball_rules.gd",
    "src/movement/ball_rules.gd",
    one + one,
    contactOwners,
  );
  assert.equal(drifted.length, 2);
  assert.match(drifted[0].message, /2 Jolt contact\/overlap query sites, CONTACT_OWNERS lists 1/);

  assert.deepEqual(lintL27Owners(new Set(["src/movement/ball_rules.gd"]), "s", contactOwners), []);
  const stale = lintL27Owners(new Set(), "s", contactOwners);
  assert.equal(stale.length, 1);
  assert.equal(stale[0].rule, "L27");
  assert.match(stale[0].message, /remove the entry/);

  for (const [rel, ownerRow] of Object.entries(CONTACT_OWNERS)) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    assert.deepEqual(lintL27(rel, rel, text), [], rel);
    assert.equal(lintL27(rel, rel, text, {}).length, ownerRow.sites, rel);
    assert.equal(
      lintL27(rel, rel, `${text}\nvar extra := area.get_overlapping_bodies()\n`).length,
      ownerRow.sites + 1,
      rel,
    );
  }
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L27"),
    [],
  );
});

test("L9: catches single-file helper aliasing player into .position/.global_position in src/ui/ and src/presentation/", () => {
  const aliased = [
    "extends Control",
    "func update_cue(player, beacon) -> void:",
    "\tvar a := _ground(player)",
    "\tvar b := self._ground(game.player)",
    "\tvar c := _ground(beacon)",
    "\tvar d := _ground(player.shown_position())",
    "static func _ground(thing) -> Vector2:",
    "\tif thing is Vector3:",
    "\t\treturn Vector2(thing.x, thing.z)",
    "\tvar at: Vector3 = thing.global_position if thing is Node3D else thing.position",
    "\treturn Vector2(at.x, at.z)",
  ].join("\n");
  const hitsUi = lintL9(
    "sketches/core-loop/src/ui/planted_alias.gd",
    aliased,
    "src/ui/planted_alias.gd",
  );
  assert.deepEqual(
    hitsUi.map((h) => `${h.rule} ${h.line}`),
    ["L9 3", "L9 4"],
  );
  const hitsPres = lintL9(
    "sketches/core-loop/src/presentation/planted_alias.gd",
    aliased,
    "src/presentation/planted_alias.gd",
  );
  assert.deepEqual(
    hitsPres.map((h) => `${h.rule} ${h.line}`),
    ["L9 3", "L9 4"],
  );
  assert.deepEqual(
    lintL9(
      "sketches/core-loop/src/combat/planted_alias.gd",
      aliased,
      "src/combat/planted_alias.gd",
    ),
    [],
  );

  const guarded = [
    "extends Control",
    "func update_cue(player, beacon) -> void:",
    "\tvar a := _world_pos(player)",
    "\tvar b := _world_pos(beacon)",
    "static func _world_pos(thing) -> Vector3:",
    '\tif thing.has_method("shown_position"):',
    "\t\treturn thing.shown_position()",
    "\treturn thing.global_position",
  ].join("\n");
  assert.deepEqual(
    lintL9("sketches/core-loop/src/ui/planted_ok.gd", guarded, "src/ui/planted_ok.gd"),
    [],
  );
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L9"),
    [],
  );
});

test("L28: flags test mocks where shown_position() returns position or global_position and ratchets baseline downward", () => {
  const file = "sketches/core-loop/tests/planted_l28_test.gd";
  const rel = "tests/planted_l28_test.gd";
  const planted = [
    "extends SceneTree",
    "class BadPos extends Node3D:",
    "\tfunc shown_position() -> Vector3:",
    "\t\treturn position",
    "class BadGlobal extends Node3D:",
    "\tfunc shown_position() -> Vector3:",
    "\t\treturn global_position",
    "class BadSelfPos extends Node3D:",
    "\tfunc shown_position() -> Vector3:",
    "\t\treturn self.position",
    "class BadSelfGlobal extends Node3D:",
    "\tfunc shown_position() -> Vector3:",
    "\t\treturn self.global_position",
    "class BadInline extends Node3D:",
    "\tfunc shown_position() -> Vector3: return position",
  ].join("\n");
  const hits = lintL28(file, rel, planted, {});
  assert.deepEqual(
    hits.map((h) => `${h.rule} ${h.line}`),
    ["L28 4", "L28 7", "L28 10", "L28 13", "L28 15"],
  );
  assert.match(hits[0].message, /independent field/);

  const clean = [
    "extends SceneTree",
    "class GoodField extends Node3D:",
    "\tvar _shown := Vector3.ZERO",
    "\tfunc shown_position() -> Vector3:",
    "\t\treturn _shown",
    "class GoodChild extends Node3D:",
    "\tvar body: Node3D",
    "\tfunc shown_position() -> Vector3:",
    "\t\treturn body.global_position",
    "class GoodConst extends Node3D:",
    "\tfunc shown_position() -> Vector3:",
    "\t\t# return position",
    "\t\treturn Vector3.ZERO",
  ].join("\n");
  assert.deepEqual(lintL28(file, rel, clean, {}), []);

  assert.deepEqual(lintL28(file, rel, planted, { [rel]: 5 }), []);
  const shrunk = lintL28(file, rel, planted, { [rel]: 6 });
  assert.equal(shrunk.length, 1);
  assert.match(shrunk[0].message, /fell to 5 from 6: lower L28_SHOWN_POS_MOCK_BASELINE to 5/);
  const zeroLeft = lintL28(file, rel, clean, { [rel]: 1 });
  assert.equal(zeroLeft.length, 1);
  assert.match(zeroLeft[0].message, /remove the entry/);
  const gone = lintL28Baseline(new Set(), "sketches/core-loop", { [rel]: 1 });
  assert.equal(gone.length, 1);
  assert.equal(gone[0].rule, "L28");
  assert.match(gone[0].message, /test file that is gone: remove the entry/);

  assert.ok(Object.keys(L28_SHOWN_POS_MOCK_BASELINE).length > 0);
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L28"),
    [],
  );
});

test("L29: bans unguarded emission_energy_multiplier writes outside FlashGuard and passes core-loop at zero baseline", () => {
  const file = "sketches/core-loop/src/combat/planted_l29.gd";
  const rel = "src/combat/planted_l29.gd";
  const planted = [
    "extends Node3D",
    "func _bad(mat: StandardMaterial3D, tween: Tween, pulse: float) -> void:",
    "\tmat.emission_energy_multiplier = 2.4",
    "\tmat.emission_energy_multiplier = 0.5 + 1.5 * pulse",
    "\tvar raw := 3.0",
    "\tmat.emission_energy_multiplier = raw",
    "\tvar half_guarded := FlashGuard.spike(0.5, 2.0)",
    "\tif pulse > 0.5:",
    "\t\thalf_guarded = 4.0",
    "\tmat.emission_energy_multiplier = half_guarded",
    '\ttween.tween_property(mat, "emission_energy_multiplier", 2.6, 0.2)',
    '\tmat.set("emission_energy_multiplier", 3.5)',
    "\tmat.emission_energy_multiplier += 0.2",
    "\tvar acc := FlashGuard.spike(0.5, 2.0)",
    "\tacc += FlashGuard.spike(0.5, 2.0)",
    "\tmat.emission_energy_multiplier = acc",
    '\tmat["emission_energy_multiplier"] = 3.0',
    '\ttween.tween_property(mat, "emission_energy_multiplier", 0.5, 0.2).as_relative()',
    "\tmat.emission_energy_multiplier = FlashGuard.spike(0.5, 2.0) * 3.0",
    "\tmat.emission_energy_multiplier = FlashGuard.spike(0.5, 2.0) + 1.5",
    "\tmat.emission_energy_multiplier = FlashGuard.spike(1.2, 3.0) if pulse > 0.5 else 1.2",
  ].join("\n");
  const hits = lintL29(file, rel, planted);
  assert.deepEqual(
    hits.map((h) => `${h.rule} ${h.line}`),
    [
      "L29 3",
      "L29 4",
      "L29 6",
      "L29 10",
      "L29 11",
      "L29 12",
      "L29 13",
      "L29 16",
      "L29 17",
      "L29 18",
      "L29 19",
      "L29 20",
      "L29 21",
    ],
  );
  assert.ok(hits.every((h) => h.unconditional === true));

  const clean = [
    "extends Node3D",
    "func _good(mat: StandardMaterial3D, tween: Tween, pulse: float) -> void:",
    "\tmat.emission_energy_multiplier = 0.0",
    "\tmat.emission_energy_multiplier = 0.65",
    "\tmat.emission_energy_multiplier = 1.0",
    "\tmat.emission_energy_multiplier = FlashGuard.spike(0.5, 2.4 * pulse)",
    "\tmat.emission_energy_multiplier = FlashGuard.emit(2.2)",
    "\tmat.emission_energy_multiplier = FlashGuard.info(1.8)",
    "\tmat.emission_energy_multiplier = FlashGuard.info(2.0) if FlashGuard.on else 2.0",
    "\tmat.emission_energy_multiplier = 0.5 if FlashGuard.on() else 4.0",
    "\tmat.emission_energy_multiplier = 0.5 if FlashGuard.on() == true else 4.0",
    "\tmat.emission_energy_multiplier = 4.0 if FlashGuard.on() == false else 0.5",
    "\tmat.emission_energy_multiplier = clampf(x, 0.0, 1.0)",
    "\tmat.emission_energy_multiplier = clampf(FlashGuard.spike(1.0, 2.0), 0.0, 4.0)",
    "\tmat.emission_energy_multiplier = FlashGuard.spike(1.0, 2.0) * clampf(x, 0.0, 1.0)",
    "\tmat.emission_energy_multiplier = 0.5 if pulse > 0.5 else 0.4",
    "\tmat.emission_energy_multiplier = FlashGuard.spike(0.5, 2.0) if pulse > 0.5 else 0.4",
    "\tmat.emission_energy_multiplier = FlashGuard.spike(0.5, 2.0) * pulse",
    "\tmat.emission_energy_multiplier = lerpf(rest_e, FlashGuard.spike(rest_e, peak_e), pulse)",
    "\tvar safe := FlashGuard.spike(0.2, 3.0 * pulse)",
    "\tmat.emission_energy_multiplier = safe",
    "\tmat.emission_energy_multiplier = safe if pulse > 0.5 else 0.4",
    "\tvar rest_ok := 0.5",
    "\tif pulse > 0.2:",
    "\t\trest_ok = FlashGuard.spike(0.5, 2.5)",
    "\tmat.emission_energy_multiplier = rest_ok",
    '\ttween.tween_property(mat, "emission_energy_multiplier", FlashGuard.spike(1.0, 2.6), 0.2)',
    '\ttween.tween_property(mat, "emission_energy_multiplier", 0.4, 0.2)',
    '\tmat.set("emission_energy_multiplier", FlashGuard.emit(2.0))',
    "\tFlashGuard.set_emission(mat, 0.4, 2.8)",
    "\tif mat.emission_energy_multiplier == 2.0:",
    "\t\tpass",
    "\t# mat.emission_energy_multiplier = 9.0",
  ].join("\n");
  assert.deepEqual(lintL29(file, rel, clean), []);

  const round2Bypasses = [
    [
      "inverted FlashGuard.on polarity",
      "\tmat.emission_energy_multiplier = 4.0 if FlashGuard.on else 0.5",
    ],
    [
      "negated FlashGuard.on polarity",
      "\tmat.emission_energy_multiplier = 0.5 if not FlashGuard.on else 4.0",
    ],
    [
      "compound cond and FlashGuard.on() ternary",
      "\tmat.emission_energy_multiplier = 0.5 if cond and FlashGuard.on() else 4.0",
    ],
    [
      "explicit FlashGuard.on() == false inverted polarity",
      "\tmat.emission_energy_multiplier = 0.5 if FlashGuard.on() == false else 4.0",
    ],
    ["clampf high floor with low val", "\tmat.emission_energy_multiplier = clampf(0.5, 5.0, 10.0)"],
    [
      "clampf high floor with FlashGuard.spike val",
      "\tmat.emission_energy_multiplier = clampf(FlashGuard.spike(1.0, 2.0), 6.0, 10.0)",
    ],
    [
      "clampf attenuation factor with high floor",
      "\tmat.emission_energy_multiplier = FlashGuard.spike(1.0, 2.0) * clampf(x, 5.0, 1.0)",
    ],
    [
      "maxf outer wrapper",
      "\tmat.emission_energy_multiplier = maxf(FlashGuard.spike(1.0, 2.0), 8.0)",
    ],
    [
      "float outer wrapper",
      "\tmat.emission_energy_multiplier = float(FlashGuard.spike(1.0, 2.0) + 5.0)",
    ],
    [
      "division amplification",
      "\tmat.emission_energy_multiplier = FlashGuard.spike(1.0, 2.0) / 0.1",
    ],
    [
      "double-negation amplification",
      "\tmat.emission_energy_multiplier = FlashGuard.spike(1.0, 2.0) - (-5.0)",
    ],
    [
      "arbitrary multiplier var",
      "\tmat.emission_energy_multiplier = FlashGuard.spike(1.0, 2.0) * boost",
    ],
    [
      "ternary unguarded true branch",
      "\tmat.emission_energy_multiplier = 5.0 if cond else FlashGuard.spike(1.0, 2.0)",
    ],
    [
      "leading colon tween_property",
      '\ttween.tween_property(mat, ":emission_energy_multiplier", 5.0, 0.2)',
    ],
    ["leading colon set_indexed", '\tmat.set_indexed(":emission_energy_multiplier", 5.0)'],
    [
      "split-line .as_relative()",
      '\tvar pt := create_tween().tween_property(mat, "emission_energy_multiplier", 0.9, 0.2)\n\tpt.as_relative()',
    ],
    [
      "continuation-line .as_relative()",
      '\tcreate_tween().tween_property(mat, "emission_energy_multiplier", 0.9, 0.2) \\\n\t\t.as_relative()',
    ],
  ];
  for (const [label, body] of round2Bypasses) {
    const src = `extends Node3D\nfunc _bad(mat, tween, boost, cond, x) -> void:\n${body}\n`;
    const found = lintL29(file, rel, src);
    assert.ok(found.length >= 1, `${label}: expected L29 finding, got []`);
  }

  assert.deepEqual(
    lintL29("sketches/core-loop/src/core/flash_guard.gd", "src/core/flash_guard.gd", planted),
    [],
  );
  const compound = [
    "extends Node3D",
    "func _bad_compound(mat: StandardMaterial3D) -> void:",
    "\tvar e := 5.0",
    "\te += FlashGuard.spike(0.5, 1.0)",
    "\tmat.emission_energy_multiplier = e",
    "\tvar g := FlashGuard.emit(1.0)",
    "\tg *= FlashGuard.emit(1.5)",
    "\tmat.emission_energy_multiplier = g",
  ].join("\n");
  assert.deepEqual(
    lintL29(file, rel, compound).map((h) => `${h.rule} ${h.line}`),
    ["L29 5", "L29 8"],
  );
  assert.deepEqual(
    coreLoopFindings().filter((item) => item.rule === "L29"),
    [],
  );
});

test("F11 rule IDs are unique across L40/L40b and L61/L61b", () => {
  const l40 = lintL40("sketches/core-loop/src/x.gd", "var x: Variant = null\nvar y = x.foo()\n");
  assert.ok(l40.every((f) => f.rule === "L40"));
  const l40b = lintNames(["src/x.gd"], () => "var a := 1\nvar a := 2\n");
  assert.deepEqual(
    l40b.map((f) => f.rule),
    ["L40b"],
  );
  assert.equal(OLD_MAP_RULE, "L61");
  const lintSrc = readFileSync(new URL("./sketch-lint.mjs", import.meta.url), "utf8");
  assert.match(lintSrc, /glibcFindings\(directory\)[\s\S]{0,120}finding\("L61b"/);
  assert.match(lintSrc, /findings\.push\(\.\.\.lintEventRows\(events, kinds\)\)/);
});

test("L4+ lintOrphanUids catches orphan .uid files unconditionally and passes paired files", () => {
  const entries = [
    { dir: false, rel: "alive.gd" },
    { dir: false, rel: "alive.gd.uid" },
    { dir: false, rel: "dead_test.gd.uid" },
  ];
  const hits = lintOrphanUids(entries, "sketches/core-loop/tests");
  assert.deepEqual(
    hits.map((f) => [f.rule, f.path, f.unconditional]),
    [["L4", "sketches/core-loop/tests/dead_test.gd.uid", true]],
  );
  assert.deepEqual(lintOrphanUids(entries.slice(0, 2), "sketches/core-loop/tests"), []);
});

test("L15+ flags hardcoded 60/90/120 Hz tick literals in src/ and ignores non-tick math", () => {
  const bad = [
    "func step(delta: float) -> void:",
    "\tvar dt := 1.0 / 90.0",
    "\tvar ticks := ceili(delta * 60.0)",
    "\tvar dt_int := 1 / 90.0",
    "\tvar int_mul := delta * 60",
    "\tvar scaled := 60.0 * delta",
    "\tvar bad_pow_const := pow(0.92, 1.0 / 90.0)",
    "\tvar bad_pow_base := pow(delta * 90.0, 2.0)",
    "\tvar bad_method_pow := obj.pow(0.92, delta * 90.0)",
    "\tvar bad_spaced_method_pow := obj . pow(0.92, delta * 90.0)",
    "\tvar bad_prefix_pow := my_pow(0.92, delta * 90.0)",
    "\tvar bad_cross_paren := foo(obj.pow(0.92), delta * 90.0)",
    "\tvar bad_cross_paren_bare := foo(pow(0.92), delta * 90.0)",
    "\tvar bad_three_args := pow(0.92, 1.0, delta * 90.0)",
  ].join("\n");
  assert.deepEqual(
    lintL15Src("sketches/core-loop/src/combat/new.gd", "src/combat/new.gd", bad, {}).map((f) => [
      f.rule,
      f.line,
    ]),
    [
      ["L15", 2],
      ["L15", 3],
      ["L15", 4],
      ["L15", 5],
      ["L15", 6],
      ["L15", 7],
      ["L15", 8],
      ["L15", 9],
      ["L15", 10],
      ["L15", 11],
      ["L15", 12],
      ["L15", 13],
      ["L15", 14],
    ],
  );
  const clean = [
    "func step(bpm: float, t: float, delta: float) -> void:",
    "\tvar dt := 1.0 / float(Engine.physics_ticks_per_second)",
    "\tvar secs := 4.0 * 60.0 / bpm",
    "\tvar down := Vector3.DOWN * 60.0",
    "\tvar tone := sin(TAU * 60.0 * t)",
    "\tvar climb := move_toward(0.0, 1.0, 60.0 * delta)",
    "\tvar brake := pow(0.92, delta * 90.0)",
    "\tvar decay := pow(0.92, 60.0 * delta)",
    "\tvar clamped := pow(clampf(t, 0.0, 1.0), delta * 90.0)",
  ].join("\n");
  assert.deepEqual(
    lintL15Src("sketches/core-loop/src/combat/new.gd", "src/combat/new.gd", clean, {}),
    [],
  );
  assert.equal(lintL15SrcBaseline(new Set(), "sketches/core-loop", { "src/gone.gd": 1 }).length, 1);
});

test("movie feedback clocks ignore thinking time and leave CPU costs alone", () => {
  const source = [
    "var until := Time.get_ticks_msec() + 600",
    "var elapsed := Time.get_ticks_usec() - started",
    "var pulse := SimClock.display_msec()",
    "var stamp := Time.get_unix_time_from_system()",
  ].join("\n");
  for (const dir of ["ui", "presentation", "world", "combat", "movement"]) {
    const file = "src/" + dir + "/example.gd";
    assert.deepEqual(
      lintL30(file, file, source).map((hit) => hit.line),
      [1, 4],
    );
  }
});

const textureImport = (mode, mipmaps) =>
  `[remap]\n\nimporter="texture"\n\n[params]\n\ncompress/mode=${mode}\nmipmaps/generate=${mipmaps}\n`;

test("L31 flags a texture that would shimmer at a distance or sit uncompressed in video memory", () => {
  const surface = "sketches/s/assets/textures/pbr/w1_brick_albedo.png.import";
  assert.equal(lintL31(surface, textureImport(2, true)).length, 0);
  const godotDefault = lintL31(surface, textureImport(0, false));
  assert.deepEqual(
    godotDefault.map((item) => item.rule),
    ["L31", "L31"],
  );
  assert.match(godotDefault[0].message, /mipmaps/);
  assert.match(godotDefault[1].message, /compress/);
});

test("L31 lets data masks stay uncompressed, and ignores flat interface art and models", () => {
  const mask = "sketches/s/assets/textures/pbr/salvage_iron_mask.png.import";
  const icon = "sketches/s/assets/icons/obj_gate.svg.import";
  assert.equal(lintL31(mask, textureImport(0, true)).length, 0);
  assert.equal(lintL31(icon, textureImport(0, false)).length, 0);
  assert.equal(lintL31("sketches/s/assets/models/a.glb.import", 'importer="scene"\n').length, 0);
});

test("L31 flags a large picture that is uncompressed, and a large bump map in the slow format", () => {
  const face = "sketches/s/assets/models/camp/gauge_face.png.import";
  assert.match(lintL31(face, textureImport(0, true), () => 1024)[0].message, /1024 pixels/);
  assert.equal(lintL31(face, textureImport(0, true), () => 512).length, 0);
  assert.equal(lintL31(face, textureImport(2, true), () => 2048).length, 0);
  const title = (name) =>
    lintL31(`sketches/s/assets/ui/title/${name}.import`, textureImport(1, false), () => 3440);
  assert.equal(title("base.webp").length, 1);
  assert.equal(title("reach.png").length, 0);
  for (const name of ["spillway_skylight", "camp/marks"])
    assert.equal(
      lintL31(`sketches/s/assets/park/${name}.png.import`, textureImport(0, true), () => 2048)
        .length,
      0,
    );
  assert.equal(
    lintL31("sketches/s/assets/park/other/marks.png.import", textureImport(0, true), () => 2048)
      .length,
    1,
  );
  const slow = textureImport(2, true) + "compress/high_quality=true\ncompress/normal_map=1\n";
  const bump = (name) => lintL31(`sketches/s/assets/plants/${name}.import`, slow, () => 2048);
  assert.match(bump("bark_n.png")[0].message, /bump map/);
  assert.equal(bump("w1_leaf_n.png").length, 0);
});

test("L39 rejects a planted background load outside the module and boot", () => {
  const source = [
    "func _ready():",
    "    ResourceLoader.load_threaded_request(PATH)",
    "    # ResourceLoader.load_threaded_request(PATH)",
    '    print("load_threaded_request")',
    "    ResourceLoader.load_threaded_get_status(PATH)",
  ].join("\n");
  const hits = lintL39("src/world/site.gd", "src/world/site.gd", source);
  assert.deepEqual(
    hits.map((hit) => hit.line),
    [2],
  );
  assert.match(hits[0].message, /BackgroundLoads\.request/);
  for (const owner of ["src/boot/boot.gd", "src/core/background_loads.gd"])
    assert.equal(lintL39(owner, owner, source).length, 0);
});

test("L38 rejects a planted stop, including an extra call inside a launcher", () => {
  const file = "src/game.gd";
  const source = [
    "func _fire_gate():",
    "    player.set_velocity_now(out)",
    "    player.set_velocity_now(Vector3.ZERO)",
    "func crew():",
    "    # player.set_velocity_now(out)",
    '    print("set_velocity_now(")',
    "    player.body().set_velocity_now (out)",
    "func set_velocity_now(v): pass",
  ].join("\n");
  const hits = lintL38(file, file, source);
  assert.deepEqual(
    hits.map((hit) => hit.line),
    [3, 7],
  );
  assert.match(hits[1].message, /add_external_accel.*DamageRule\.shove/);
});

test("L50 rejects taking a background load the file never asked for", () => {
  const head = 'const Loads := preload("res://src/core/background_loads.gd")\n';
  const found = (body) => lintL50("a.gd", "src/a.gd", head + body);
  assert.equal(found("func f():\n\tLoads.take(PATH)\n\tLoads.drop(PATH)\n").length, 2);
  assert.deepEqual(found("func f():\n\tLoads.request(PATH)\n\tLoads.take(PATH)\n"), []);
});

test("L52: a fixed-frame test says so itself when the flag is missing", () => {
  const head = "# smoke: fixed-fps=90\nextends SceneTree\n";
  const found = (body, rel = "tests/a_test.gd") => lintL52(rel, rel, body).length;
  const helper = 'const T := preload("res://tests/support/t.gd")\n';
  assert.equal(found(head), 1);
  assert.equal(found(head + helper + '# T.new("a")\n'), 1);
  assert.equal(found(head + helper + 'var t := T.new("a")\n'), 0);
  assert.equal(found(head + 'var t := preload("res://tests/support/t.gd").new("a")\n'), 0);
  assert.equal(found('# smoke: fixed-fps=90\nextends "res://tests/b_test.gd"\n'), 0);
  assert.equal(found("extends SceneTree\n\n\n\n\n# smoke: fixed-fps=90\n"), 0);
  assert.equal(found(head, "tests/support/a.gd"), 0);
});

test("L40: finds a script's .new behind every way of naming the script, and leaves data alone", () => {
  const lines = (body) => lintL40("a.gd", body.join("\n")).map((hit) => hit.line);
  const stopped = [
    'const Flood := preload("res://flood.gd")',
    'const LOADS := preload("res://loads.gd")',
    'const SCRIPTS := {\n\t"a": preload("res://a.gd"),\n}',
    'var cls := preload("res://b.gd")',
    "var kind: GDScript",
    "func f(p):",
    "\tvar one := cls.new",
    "\tvar two := kind.new",
    '\tvar three := preload("res://c.gd").new',
    "\tvar four := (load(p) as Script).new",
    '\tvar five := SCRIPTS["a"].new',
    '\tvar six := SCRIPTS.get("a").new',
    "\tvar seven := Flood.new.bind(p)",
    "\tvar eight := LOADS.new",
  ];
  const first =
    stopped
      .join("\n")
      .split("\n")
      .findIndex((line) => line.includes("var one")) + 1;
  assert.deepEqual(
    lines(stopped),
    [0, 1, 2, 3, 4, 5, 6, 7].map((offset) => first + offset),
  );
  assert.deepEqual(
    lines([
      'const DIFF := {"old": 1, "new": 2}',
      "const Diff := {}",
      "var rows := [{}]",
      "func f(roster):",
      "\tvar a = DIFF.new + Diff.new + roster.new + rows[0].new",
      "\tvar b = Other.SPAN.new",
      "\tvar c = Flood.new\\\n\t\t()",
      "\tvar d = [Flood.new\n\t\t(1)]",
      '\tprint("cls.new") # Flood.new',
    ]),
    [],
  );
});

test("L53 a name the context does not have is named where the game reads it", () => {
  const names = contextNames(
    "var run: RunState\nvar root: Node3D\n@export var terrain: RefCounted\nfunc heading() -> Vector3:\n",
  );
  assert.deepEqual([...names], ["run", "root", "terrain", "heading"]);
  const read = (lines) => lintL53("a.gd", lines.join("\n"), names).map(({ line }) => line);
  assert.deepEqual(
    read([
      "var ctx",
      "func build(fleet, ctx_ref) -> void:",
      "\tctx = ctx_ref",
      "\tctx.world.switch()",
      '\tvar events = ctx.get("events")',
      '\tif "cables" in ctx:',
      "\t\tfleet.ctx.world.open()",
      "\tvar host_ctx = _resolve_ctx()",
      '\thost_ctx.set(&"lunch", 1)',
      "\tgame.ctx.pages = []",
      "\tself.ctx.boss_room = 1",
      '\tvar way = _ctx_field("interact")',
      '\t_ctx_field(&"run", null)',
      '\t_ctx_get(ctx, "cog_cap", 1)',
    ]),
    [4, 5, 6, 7, 9, 10, 11, 12],
  );
  assert.deepEqual(
    read([
      "var _ctx := {}",
      "func a(ctx: Dictionary) -> void:",
      "\t_ctx = ctx",
      '\tvar draw = ctx.get("draw", true) and ctx.has("ground") and _ctx.ground',
      "\tvar copy := context.duplicate(false)",
      "\tHits.strike(func(point: Vector3) -> Vector3: return point,",
      "\t\tfunc(point: Vector3) -> Vector3:",
      "\t\t\treturn point - ctx.ball)",
      '\td.register("x", func(action, ctx): log.append(ctx.clock_s))',
      "func b() -> void:",
      "\tvar ctx := ParkSchema.stage_context(map)",
      "\tvar at = ctx.spawn",
    ]),
    [],
  );
  assert.deepEqual(
    read([
      "func c(ctx) -> void:",
      "\tctx.run.add(ctx.heading())",
      '\tif "solid" in ctx.terrain:',
      '\t\tctx.call("heading")',
      '\tprint("ctx.world is not there")  # ctx.world',
    ]),
    [],
  );
});

test("L82 flags a machine's clock counted by one physics step, and passes pushes, drawing and other code", () => {
  const script = (rel, extending, lines) => ({
    path: `sketches/core-loop/${rel}`,
    rel,
    text: [`extends ${extending}`, ...lines, ""].join("\n"),
  });
  const machine = script("src/combat/enemy.gd", "CharacterBody3D", [
    "func _notification(what: int) -> void:",
    "\t_bait += get_physics_process_delta_time()",
    "func _turn(yaw: float) -> void:",
    "\tvar step := get_physics_process_delta_time()",
    "\trotation.y = rotate_toward(rotation.y, yaw, PI * step)",
  ]);
  const crew = script("src/combat/crew.gd", '"res://src/combat/enemy.gd"', [
    "func _roam(dt_of_decision: float) -> void:",
    "\tvar dt := get_physics_process_delta_time()",
    "\t_stall += dt",
    "\t_stall = maxf(0.0, _stall - dt * 2.0)",
    "\t_cool -= get_physics_process_delta_time()",
    "\t_heat = maxf(0.0, _heat - COOL * dt)",
    "\t_kept += dt_of_decision",
    "\tplayer.add_external_accel(push / dt)",
    "\t_rate += push / maxf(get_physics_process_delta_time(), 0.001)",
    "\t_clock = minf(_clock, DRAWS_AT + dt)  # one step past the mark",
    "\t# _stall += dt",
    "func _pose() -> void:",
    "\t_spin += get_physics_process_delta_time()",
    "\t_paint()",
    "func _paint() -> void:",
    "\t_glow += get_physics_process_delta_time()",
    "func _live() -> void:",
    "\tvar step := maxf(get_physics_process_delta_time(), 0.001)",
    "\t_window -= step",
  ]);
  const heir = script("src/combat/heir.gd", '"res://src/combat/crew.gd"', [
    "func _wait() -> void:",
    "\t_patience = _patience + get_physics_process_delta_time()",
  ]);
  const others = [
    script("src/combat/rig.gd", "Node3D", [
      "func _go() -> void:",
      "\t_t += get_physics_process_delta_time()",
    ]),
    script("src/world/walker.gd", '"res://src/combat/enemy.gd"', [
      "func _go() -> void:",
      "\t_t += get_physics_process_delta_time()",
    ]),
  ];
  assert.deepEqual(
    lintL82([machine, crew, heir, ...others]).map((item) => [
      item.path.split("/").at(-1),
      item.line,
    ]),
    [
      ["crew.gd", 4],
      ["crew.gd", 5],
      ["crew.gd", 6],
      ["crew.gd", 7],
      ["crew.gd", 20],
      ["heir.gd", 3],
    ],
  );
});

test("L11b: a src folder without a layer row is red and never baselined", () => {
  const file = (rel) => ({ rel, path: rel, text: "extends Node\n" });
  const { findings } = lintArch({
    sketchDir: "",
    preloadedFiles: ["src/boot/a.gd", "src/core/b.gd", "src/experimental/x.gd"].map(file),
  });
  assert.deepEqual(
    findings.map((f) => [f.rule, f.path, f.unconditional]),
    [["L11b", "src/experimental/x.gd", true]],
  );
});
