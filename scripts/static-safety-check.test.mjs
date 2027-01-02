import assert from "node:assert/strict";
import test from "node:test";
import {
  lintColourMeanings,
  lintCopiedFunctions,
  lintIdentityValue,
  lintNewWorldCost,
  lintEventRows,
  lintOutsideReach,
  lintPresentationRandom,
  lintRegexBackslashB,
  parseCaveVaultBoxes,
  scanGroundGrid,
  scanIdentityValue,
} from "./static-safety-check.mjs";

test("L65(a) flags unescaped \\b in RegEx.compile / create_from_string and allows \\\\b and r strings", () => {
  const bad = ['var a := RegEx.create_from_string("\\bNode\\b")', 're.compile("foo\\bbar")']
    .join("\n")
    .replace(/\\\\b/g, "\\b");
  assert.deepEqual(
    lintRegexBackslashB("tests/a.gd", bad).map((f) => [f.rule, f.line, f.unconditional]),
    [
      ["L65", 1, true],
      ["L65", 2, true],
    ],
  );

  const clean = [
    'var a := RegEx.create_from_string("\\\\bNode\\\\b")',
    'var b := RegEx.create_from_string(r"\\bNode\\b")',
    '# RegEx.create_from_string("\\bNode\\b")',
    "const sample := 're.compile(\"\\bNode\\b\")'",
  ].join("\n");
  assert.deepEqual(lintRegexBackslashB("tests/a.gd", clean), []);
});

test("L65(b)+(c2) catches get_instance_id ordering, arithmetic, signi, taint, seeds, and stale exemptions", () => {
  const planted = [
    ["ordering", "if a.get_instance_id() < b.get_instance_id():\n\tpass", 1],
    ["signi", "var s := signi(get_instance_id())", 1],
    ["taint modulo", "var x := node.get_instance_id()\nvar y := x % 7", 1],
    ["seed", "rng.seed = get_instance_id()", 1],
    ["non-key format", 'var k := "x_%d" % get_instance_id()', 1],
    ["equality clean", "if a.get_instance_id() == b.get_instance_id():\n\tpass", 0],
    ["dict key clean", "_dict[node.get_instance_id()] = 1", 0],
    ["key format clean", 'var key := "%d" % get_instance_id()', 0],
    ["subscript inside numeric call clean", "var n := int(_wound[enemy.get_instance_id()])", 0],
    [
      "inner class func resets taint",
      "class Inner:\n\tfunc f(n):\n\t\tvar x := n.get_instance_id()\n\t\treturn x\n\tfunc g():\n\t\tvar x := 3\n\t\treturn x + 1\n",
      0,
    ],
  ];
  for (const [label, src, want] of planted) {
    assert.equal(scanIdentityValue(src).length, want, label);
  }

  const stale = lintIdentityValue(
    [
      {
        path: "sketches/core-loop/src/combat/drill_crew.gd",
        rel: "src/combat/drill_crew.gd",
        text: "extends Node\n",
      },
    ],
    { checkExemptions: true },
  );
  assert.equal(stale.length, 1);
  assert.match(stale[0].message, /stale IDENTITY_EXEMPT/);
});

test("L65(c1) catches bare RNG/shuffle/seed calls and enforces exact 2 session-seed count", () => {
  const bad = [
    {
      path: "sketches/core-loop/src/presentation/fx.gd",
      rel: "src/presentation/fx.gd",
      text: "func f():\n\tvar x := randf()\n\tarr.shuffle()\n\tseed(1)\n\tvar tag := '#tag'; var y := randf()\n\tseed (42)\n",
    },
  ];
  assert.deepEqual(
    lintPresentationRandom(bad, { checkSessionSeedCount: false }).map((f) => [f.rule, f.line]),
    [
      ["L65", 2],
      ["L65", 3],
      ["L65", 4],
      ["L65", 5],
      ["L65", 6],
    ],
  );

  const clean = [
    {
      path: "sketches/core-loop/src/game.gd",
      rel: "src/game.gd",
      text: "var s := randi() # lint: session seed\n",
    },
    {
      path: "sketches/core-loop/src/core/run_state.gd",
      rel: "src/core/run_state.gd",
      text: 'var s := randi() # lint: session seed\nconst DOC := "never call randf()"\n',
    },
    {
      path: "sketches/core-loop/src/build/build.gd",
      rel: "src/build/build.gd",
      text: "func go():\n\tseed(42) # lint: route seed\n\tvar x := rng.randf()\n",
    },
  ];
  assert.deepEqual(lintPresentationRandom(clean, { checkSessionSeedCount: true }), []);
  assert.equal(
    lintPresentationRandom(clean.slice(0, 1), { checkSessionSeedCount: true }).length,
    1,
  );
});

test("L65(c3) catches forbidden-domain palette uses and stale KNOWN rows", () => {
  const palette = {
    path: "sketches/core-loop/src/core/palette.gd",
    rel: "src/core/palette.gd",
    text: 'const HAZARD := Color("ff3420")\nconst ARC := Color("20f0b0")\n',
  };
  const meanings = {
    path: "sketches/core-loop/src/core/colour_meanings.gd",
    rel: "src/core/colour_meanings.gd",
    text: [
      'const MEANINGS := {"danger": "HAZARD", "live": "ARC"}',
      'const REWARD_RUNGS := {"common": "ARC"}',
      'const RESERVED := {"HAZARD": {"meaning": "danger", "never": ["player"]}}',
      'const DOMAINS := {"player": {"extends": [], "dirs": [], "files": ["res://src/build/p.gd", "res://src/build/k.gd"]}}',
      'const KNOWN := [{"path": "res://src/build/k.gd", "colour": "HAZARD", "kind": "overload", "why": "legacy"}]',
    ].join("\n"),
  };
  const playerClean = {
    path: "sketches/core-loop/src/build/p.gd",
    rel: "src/build/p.gd",
    text: 'const Palette := preload("res://src/core/palette.gd")\nvar c := Palette.ARC\n',
  };
  const knownLive = {
    path: "sketches/core-loop/src/build/k.gd",
    rel: "src/build/k.gd",
    text: 'const Palette := preload("res://src/core/palette.gd")\nvar c := Palette.HAZARD\n',
  };
  assert.deepEqual(lintColourMeanings([palette, meanings, playerClean, knownLive]), []);

  const playerBad = {
    ...playerClean,
    text: 'const Palette := preload("res://src/core/palette.gd")\nvar c := Palette.HAZARD\n',
  };
  const stray = lintColourMeanings([palette, meanings, playerBad, knownLive]);
  assert.equal(stray.length, 1);
  assert.equal(stray[0].rule, "L65");

  const knownStale = { ...knownLive, text: "var c := Color.WHITE\n" };
  const stale = lintColourMeanings([palette, meanings, playerClean, knownStale]);
  assert.equal(stale.length, 1);
  assert.match(stale[0].message, /delete its KNOWN row/);
});

test("L65(c4) detects synthetic ground spikes outside and inside cave boxes while exempting slopes and deck teeth", () => {
  const side = 11;
  const step = 2.0;
  const half = 10.0;
  const flat = new Float32Array(side * side);
  for (let j = 0; j < side; j++) {
    for (let i = 0; i < side; i++) flat[j * side + i] = i * 4.0;
  }
  assert.deepEqual(scanGroundGrid(flat, { side, step, half }), { outside: [], insideCave: [] });

  const spiked = new Float32Array(flat);
  spiked[5 * side + 5] += 15.0;
  const outRes = scanGroundGrid(spiked, { side, step, half });
  assert.equal(outRes.outside.length, 1);
  assert.equal(outRes.insideCave.length, 0);

  const caveRes = scanGroundGrid(spiked, {
    side,
    step,
    half,
    caveBox: { x0: -2, z0: -2, x1: 2, z1: 2 },
  });
  assert.equal(caveRes.outside.length, 0);
  assert.equal(caveRes.insideCave.length, 1);

  const boxes = parseCaveVaultBoxes(
    'const PARKS := {\n\t"park_a": {"low": 10.0},\n\t"park_sinkhole": {"box": Rect2(-404, -664, 712, 1088)},\n}\n',
  );
  assert.equal(boxes.has("park_a"), false);
  assert.deepEqual(boxes.get("park_sinkhole"), { x0: -404, z0: -664, x1: 308, z1: 424 });
});

test("L65w catches hardcoded world/map/boss references outside HOMES and skips guards/comments", () => {
  const bad = [
    "if world == 2:",
    'if boss == "brindle":',
    'var p := "park_dam"',
    "var c := '#112233'; if world == 2:",
  ].join("\n");
  assert.deepEqual(
    lintNewWorldCost("sketches/core-loop/src/combat/x.gd", "src/combat/x.gd", bad).map((f) => [
      f.rule,
      f.line,
    ]),
    [
      ["L65w", 1],
      ["L65w", 2],
      ["L65w", 3],
      ["L65w", 4],
    ],
  );
  assert.deepEqual(
    lintNewWorldCost("sketches/core-loop/src/core/park_defs.gd", "src/core/park_defs.gd", bad),
    [],
  );
  const clean = 'if world > 0 and world >= 1:\n\t# "park_dam"\n\tpass\n';
  assert.deepEqual(
    lintNewWorldCost("sketches/core-loop/src/combat/x.gd", "src/combat/x.gd", clean),
    [],
  );
});

test("L79: object decoding, other programs, links and the whole clock keep to their owners", () => {
  const bad = [
    "var a = str_to_var(saved)",
    'OS.execute("sh", [])',
    "OS.shell_open(address)",
    "Engine.time_scale = 0.05",
    "Engine.time_scale *= 0.5",
    'Engine.set("time_scale", 0.1)',
    "worker.start(OS.execute)",
  ].join("\n");
  const at = (rel, text) => lintOutsideReach("f.gd", rel, text).map((f) => [f.rule, f.line]);
  assert.deepEqual(
    at("src/combat/x.gd", bad),
    [1, 2, 3, 4, 5, 6, 7].map((n) => ["L79", n]),
  );
  assert.deepEqual(at("src/game.gd", "Engine.time_scale = base * scale"), []);
  const clean = [
    "var step := delta / maxf(Engine.time_scale, 0.01)",
    "if Engine.time_scale == 1.0:",
    "# never write Engine.time_scale = 0.1",
    'say("OS.execute(x)")',
    "func get_var(name):",
  ].join("\n");
  assert.deepEqual(at("src/combat/x.gd", clean), []);
});

test("L80: every signal of the game has its event row, and every row its signal", () => {
  const events = { path: "e.gd", text: "extends Node\nsignal hit(at: Vector3)\nsignal thrown\n" };
  const kinds = (rows) => ({
    path: "k.gd",
    text: `const A := {\n\t"no": 1,\n}\nconst ROWS := {\n${rows}}\n`,
  });
  const at = (rows) => lintEventRows(events, kinds(rows)).map((f) => [f.rule, f.path, f.line]);
  assert.deepEqual(at('\t"hit": {"a": 1},\n\t"thrown": {},\n'), []);
  assert.deepEqual(at('\t"hit": {"a": 1},\n'), [["L80", "e.gd", 3]]);
  assert.deepEqual(at('\t"hit": {},\n\t"thrown": {},\n\t"gone": {},\n'), [["L80", "k.gd", 7]]);
  assert.equal(lintEventRows(events, { path: "k.gd", text: "" }).length, 2);
  const lent = kinds('\t"hit": {},\n');
  lent.text += 'const LINE_SIGNALS := {"thrown": "hit"}\n';
  assert.deepEqual(lintEventRows(events, lent), []);
});

test("L83: a function copied word for word is refused on all but the first file", () => {
  const body = (tabs) =>
    Array.from({ length: 10 }, (_, n) => `${tabs}var v${n} := ${n}\n`).join("");
  const plain = `func a(x) -> void:\n${body("\t")}`;
  const inner = `class In:\n\tstatic func b(\n\t\t\ty,\n\t) -> void:\n\t\t# note\n\n${body("\t\t")}`;
  const at = (...texts) =>
    lintCopiedFunctions(texts.map((text, n) => ({ path: `${"ba"[n]}.gd`, text }))).map((f) => [
      f.rule,
      f.path,
      f.line,
      f.message,
    ]);
  const found = ["L83", "b.gd", 1, "the same function stands in a.gd:2; share it"];
  assert.deepEqual(at(plain, inner), [found]);
  assert.deepEqual(at(plain, plain.replace("v9 := 9", "v9 := 8")), []);
  assert.deepEqual(at(plain, plain.replace("\tvar v9", "\t\tvar v9")), []);
  assert.deepEqual(at(plain.replace(/.*v9.*\n/, ""), inner.replace(/.*v9.*\n/, "")), []);
});
