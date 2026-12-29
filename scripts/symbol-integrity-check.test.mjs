import assert from "node:assert/strict";
import test from "node:test";
import {
  discoverAudioBuses,
  discoverInputActions,
  discoverPilotIds,
  discoverShaderGlobals,
  discoverShaderUniforms,
  lintAudioBuses,
  lintGlobalShaderParams,
  lintInputActions,
  lintLegacySignals,
  lintLiteralLoads,
  lintPilotIds,
  lintShaderParams,
} from "./symbol-integrity-check.mjs";

test("L64(a) validates set/get_shader_parameter against .gdshader, .gdshaderinc, and inline shader.code", () => {
  const uniforms = discoverShaderUniforms(
    [
      "shader_type spatial;\nuniform float glow : hint_range(0, 1);\n// uniform float fake_comment;\n",
    ],
    [
      'var s := Shader.new()\ns.code = "shader_type spatial;\\nuniform vec3 tint;\\n"\n# uniform float fake_gd_comment;\n',
    ],
  );
  assert.ok(uniforms.has("glow"));
  assert.ok(uniforms.has("tint"));
  assert.ok(!uniforms.has("fake_comment"));
  assert.ok(!uniforms.has("fake_gd_comment"));

  const bad = [
    'mat.set_shader_parameter("no_such_uniform", 1.0)',
    'mat.set_shader_parameter(&"typo", 0.0)',
    'var x = mat.get_shader_parameter(StringName("missing"))',
    'mat.set_shader_parameter(StringName(&"sn_amp_missing"), 1.0)',
    'mat.set_shader_parameter( # inline comment\n\t"comment_arg_missing", 1.0)',
  ].join("\n");
  assert.deepEqual(
    lintShaderParams("src/a.gd", bad, uniforms).map((f) => [f.rule, f.line, f.unconditional]),
    [
      ["L64", 1, true],
      ["L64", 2, true],
      ["L64", 3, true],
      ["L64", 4, true],
      ["L64", 5, true],
    ],
  );

  const clean = [
    'mat.set_shader_parameter("glow", 0.5)',
    'mat.set_shader_parameter(\n\t&"tint",\n\tVector3.ONE)',
    '# mat.set_shader_parameter("fake", 1.0)',
    "const sample := 'mat.set_shader_parameter(\"fake\", 1.0)'",
  ].join("\n");
  assert.deepEqual(lintShaderParams("src/a.gd", clean, uniforms), []);
});

test("L64(b) validates global_shader_parameter_* against project.godot [shader_globals]", () => {
  const globals = discoverShaderGlobals(
    '[rendering]\nfoo=1\n[shader_globals]\nwind_dir={\n"type": "vec3"\n}\nsun_fade={\n"type": "float"\n}\n[display]\n',
  );
  assert.deepEqual([...globals].sort(), ["sun_fade", "wind_dir"]);
  assert.deepEqual(
    lintGlobalShaderParams(
      "src/a.gd",
      'RenderingServer.global_shader_parameter_set("missing_global", 1.0)\n',
      globals,
    ).map((f) => [f.rule, f.line, f.unconditional]),
    [["L64", 1, true]],
  );
  assert.deepEqual(
    lintGlobalShaderParams(
      "src/a.gd",
      'RenderingServer.global_shader_parameter_set("wind_dir", Vector3.UP)\n',
      globals,
    ),
    [],
  );
});

test("L64(c) validates input actions against bindings.gd, project.godot, and Godot ui_* builtins", () => {
  const actions = discoverInputActions(
    'const VERBS := {"jump": {"actions": {"cl_jump": {"keys": [KEY_SPACE]}}}}\nconst EXTRA_ACTIONS := {"cl_pause": {"keys": [KEY_P]}}\n',
    "[input]\ncustom_act={\n}\n",
  );
  const bad = [
    'if Input.is_action_pressed("cl_typo"):',
    'var v := Input.get_axis("cl_jump", "cl_missing")',
    'var ax := Input.get_axis(StringName("cl_jump"), "totally_fake_right")',
    'var vec := Input.get_vector(StringName("cl_jump"), "cl_pause", "ui_up", "bogus_down")',
  ].join("\n");
  assert.deepEqual(
    lintInputActions("src/a.gd", bad, actions).map((f) => [f.rule, f.line, f.unconditional]),
    [
      ["L64", 1, true],
      ["L64", 2, true],
      ["L64", 3, true],
      ["L64", 4, true],
    ],
  );
  const clean = [
    'if Input.is_action_just_pressed("cl_jump"):',
    'if event.is_action_pressed("ui_accept"):',
    'var custom := obj.get_axis("not_an_input_action")',
    'InputMap.add_action("left_by_a_test")',
  ].join("\n");
  assert.deepEqual(lintInputActions("src/a.gd", clean, actions), []);
});

test("L64(d) validates literal preload/load paths and ignores dynamic paths, comments, and embedded strings", () => {
  const present = new Set(["src/core/ok.gd", "assets/models/a.glb"]);
  const bad = [
    'const A := preload("res://src/does_not_exist.gd")',
    'var b = load("res://assets/gone.png")',
    'var c = ResourceLoader.load("res://src/missing.tscn", "PackedScene")',
    "const D := preload(",
    "\t# comment inside preload",
    '\t"res://src/missing_multiline.gd"',
    ")",
  ].join("\n");
  assert.deepEqual(
    lintLiteralLoads("src/a.gd", bad, (rel) => present.has(rel)).map((f) => [
      f.rule,
      f.line,
      f.unconditional,
    ]),
    [
      ["L64", 1, true],
      ["L64", 2, true],
      ["L64", 3, true],
      ["L64", 4, true],
    ],
  );
  const clean = [
    'const OK := preload("res://src/core/ok.gd")',
    "const OK_ML := preload(",
    "\t# valid multiline preload",
    '\t"res://src/core/ok.gd"',
    ")",
    'var dyn = load("res://assets/" + name)',
    '# preload("res://src/commented.gd")',
    "const txt := 'preload(\"res://src/in_string.gd\")'",
  ].join("\n");
  assert.deepEqual(
    lintLiteralLoads("src/a.gd", clean, (rel) => present.has(rel)),
    [],
  );
});

test("L64(e) validates audio buses (catching LIVE-14) and canonical pilot IDs (catching LIVE-26)", () => {
  const buses = discoverAudioBuses({
    mixRowsText:
      'const BUS_DB := {"Music": -1.0, "SFX": -9.0, "UI": -8.0, "Ambient": -7.0}\nconst REST_BUS := "SfxRest"\nconst LANES := {"warn": {"bus": "SfxWarn"}}\n',
    audioText:
      'var volumes := {"Music": 0.8, "SFX": 1.0, "UI": 1.0}\nconst ACE_STEM_BUSES := {"drums": "AceDrums"}\nfunc set_volume(bus: String, level: float) -> void:\n\tif bus == "Master" or bus == "Overall":\n\t\treturn\n',
    musicDspText: 'const STINGER_BUS := "StingerMusic"\n',
  });
  const badAudio = [
    '_audio.set_volume("Ambient", 0.0)',
    'for bus in ["Music", "Ambient"]:',
    "\t_audio.set_volume(bus, 0.0)",
    'AudioServer.get_bus_index("NoBus")',
    'for bus: String in ["Music", "Ambient"]:',
    "\t_audio.set_volume(bus, 0.0)",
    'for bus in ["Music", "Ambient"]: _audio.set_volume(bus, 0.0)',
    'my_audio.set_volume("Ambient", 0.5)',
    'rig.set_volume("NoBus", 0.5)',
  ].join("\n");
  assert.deepEqual(
    lintAudioBuses("tests/a.gd", "tests/a.gd", badAudio, buses).map((f) => [f.rule, f.line]),
    [
      ["L64", 1],
      ["L64", 3],
      ["L64", 4],
      ["L64", 6],
      ["L64", 7],
      ["L64", 8],
      ["L64", 9],
    ],
  );
  const cleanAudio = [
    '_audio.set_volume("Music", 0.5)',
    'my_audio.set_volume("SFX", 0.5)',
    'settings.set_volume("music", 0.5)',
    'AudioServer.get_bus_index("Ambient")',
    'AudioServer.get_bus_index("StingerMusic")',
  ].join("\n");
  assert.deepEqual(lintAudioBuses("tests/a.gd", "tests/a.gd", cleanAudio, buses), []);

  const pilotIds = discoverPilotIds(
    'make({"id": "pylon_engineer"})\nmake({"id": "line_splicer"})\n',
  );
  const badPilot = [
    'var c = ClassDef.by_id("patch")',
    'if pilot_id == "sable":',
    'var row := {"class_id": "patch", "pilots": ["sable"]}',
    'var d = ClassDef.by_id(StringName("patch"))',
    'if "sable" == pilot_id:',
    'if &"patch" == class_id:',
    'if StringName("sable") == pilot_id:',
    'if StringName(&"patch") == class_id:',
    'if class_id in ["pylon_engineer", "phantom"]:',
    'if pilot_id not in ["phantom"]:',
    "var sq := {'class_id': 'phantom', 'pilots': ['sable']}",
    "var ml := Relics.fits(",
    "\titem,",
    '\t"phantom"',
    ")",
  ].join("\n");
  assert.deepEqual(
    lintPilotIds("src/a.gd", "src/a.gd", badPilot, pilotIds).map((f) => [f.rule, f.line]),
    [
      ["L64", 1],
      ["L64", 2],
      ["L64", 3],
      ["L64", 3],
      ["L64", 4],
      ["L64", 5],
      ["L64", 6],
      ["L64", 7],
      ["L64", 8],
      ["L64", 9],
      ["L64", 10],
      ["L64", 11],
      ["L64", 11],
      ["L64", 12],
    ],
  );
  const cleanPilot = [
    'var c = ClassDef.by_id("line_splicer")',
    'if class_id in ["pylon_engineer", "line_splicer"]:',
    "\tpass",
    "var ml_ok := Relics.fits(",
    "\titem,",
    '\t"line_splicer"',
    ")",
    "var sq_ok := {'class_id': 'line_splicer', 'pilots': ['pylon_engineer']}",
    'var row := {"pilot": "sable", "class_id": "str"}',
    'if row.get("default") == class_id:',
    "\treturn true",
    'if row.get("pilot") == pilot_id:',
    "\treturn true",
    'if OS.get_environment("PILOT") == pilot_id:',
    "\treturn true",
    'if dict.get("id", "none") == pilot_id:',
    "\treturn true",
  ].join("\n");
  assert.deepEqual(
    lintPilotIds("src/core/line_rows.gd", "src/core/line_rows.gd", cleanPilot, pilotIds),
    [],
  );

  const live26Bad = [
    'const PILOT_CAST := ["pylon_engineer", "line_splicer"]',
    'const SHORT_TOKENS := {"pylon_engineer": "sable", "line_splicer": "patch"}',
    "static func record_overtime(pilot_id: String, run_tier: int, profile) -> bool:",
    "\tif not pilot_id in CAST_ORDER:",
    "\t\treturn false",
    "static func overtime_rung(pilot_id: String) -> int:",
    "\tif pilot_id not in CAST_ORDER:",
    "\t\treturn 0",
  ].join("\n");
  assert.deepEqual(
    lintPilotIds("src/core/pilot_story.gd", "src/core/pilot_story.gd", live26Bad, pilotIds).map(
      (f) => [f.rule, f.line],
    ),
    [
      ["L64", 4],
      ["L64", 7],
    ],
  );
  const live26Fixed = [
    'const PILOT_CAST := ["pylon_engineer", "line_splicer"]',
    'const SHORT_TOKENS := {"pylon_engineer": "sable", "line_splicer": "patch"}',
    "static func _cast_of(pilot_id: String) -> String:",
    "\treturn pilot_id if pilot_id in CAST_ORDER else String(SHORT_TOKENS.get(pilot_id, pilot_id))",
    "static func record_overtime(pilot_id: String, run_tier: int, profile) -> bool:",
    "\tvar cast := _cast_of(pilot_id)",
    "\tif not cast in CAST_ORDER:",
    "\t\treturn false",
  ].join("\n");
  assert.deepEqual(
    lintPilotIds("src/core/pilot_story.gd", "src/core/pilot_story.gd", live26Fixed, pilotIds),
    [],
  );
});

test("L64(e) loop-dataflow seeding allows applied BUS_DB buses and catches invalid or invalidated seeds", () => {
  const buses = discoverAudioBuses({
    mixRowsText:
      'const BUS_DB := {"Music": -1.0, "SFX": -9.0, "UI": -8.0, "Ambient": -7.0}\nconst REST_BUS := "SfxRest"\nconst LANES := {"warn": {"bus": "SfxWarn"}}\n',
    audioText:
      'var volumes := {"Music": 0.8, "SFX": 1.0, "UI": 1.0}\nconst ACE_STEM_BUSES := {"drums": "AceDrums"}\nfunc set_volume(bus: String, level: float) -> void:\n\tif bus == "Master" or bus == "Overall":\n\t\treturn\n',
    musicDspText: 'const STINGER_BUS := "StingerMusic"\n',
  });
  assert.deepEqual([...buses.audioAppliedBuses].sort(), [
    "Ambient",
    "Master",
    "Music",
    "Overall",
    "SFX",
    "UI",
  ]);
  assert.ok(!buses.audioAppliedBuses.has("SfxWarn"));
  assert.ok(!buses.audioAppliedBuses.has("SfxRest"));
  assert.ok(!buses.audioAppliedBuses.has("StingerMusic"));

  const cleanSeeded = [
    'for bus in ["Music", "Ambient"]:',
    "\t# Weather, water, wind and surroundings.",
    "\t_audio.volumes[bus] = 0.0",
    "\t_audio.set_volume(bus, 0.0)",
    'for bus: String in ["Music", "Ambient"]:',
    "\taudio.volumes[bus] = 0.0",
    "\taudio.set_volume(bus, 0.0)",
  ].join("\n");
  assert.deepEqual(lintAudioBuses("tests/a.gd", "tests/a.gd", cleanSeeded, buses), []);

  const cases = [
    [
      "seeded unapplied AudioServer bus SfxWarn",
      [
        'for bus in ["Music", "SfxWarn"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "seeded bogus bus NoSuchBus",
      [
        'for bus in ["Music", "NoSuchBus"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "reverse-order set_volume before seed",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.set_volume(bus, 0.0)",
        "\t_audio.volumes[bus] = 0.0",
      ].join("\n"),
      [["L64", 2, true]],
    ],
    [
      "conditional seed in nested if block",
      [
        'for bus in ["Music", "Ambient"]:',
        "\tif flag:",
        "\t\t_audio.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 4, true]],
    ],
    [
      "conditional seed on single line",
      [
        'for bus in ["Music", "Ambient"]:',
        "\tif flag: _audio.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "erased seed before set_volume",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\t_audio.volumes.erase(bus)",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 4, true]],
    ],
    [
      "conditionally erased seed before set_volume",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\tif flag:",
        "\t\t_audio.volumes.erase(bus)",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 5, true]],
    ],
    [
      "cleared seed before set_volume",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\t_audio.volumes.clear()",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 4, true]],
    ],
    [
      "reassigned volumes dictionary before set_volume",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\t_audio.volumes = {}",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 4, true]],
    ],
    [
      "mismatched non-audio receiver",
      [
        'for bus in ["Music", "Ambient"]:',
        "\tother.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "mismatched audio vs _audio receiver",
      [
        'for bus in ["Music", "Ambient"]:',
        "\taudio.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "mismatched qualified receiver",
      [
        'for bus in ["Music", "Ambient"]:',
        "\tother._audio.volumes[bus] = 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "comparison == instead of assignment =",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.volumes[bus] == 0.0",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 3, true]],
    ],
    [
      "seed inside string literal or comment",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t# _audio.volumes[bus] = 0.0",
        '\tvar s := "; _audio.volumes[bus] = 0.0"',
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 4, true]],
    ],
    [
      "inline loop body with seed",
      'for bus in ["Music", "Ambient"]: _audio.volumes[bus] = 0.0; _audio.set_volume(bus, 0.0)',
      [["L64", 1, true]],
    ],
    [
      "4-space indented loop body",
      'for bus in ["Music", "NotABus"]:\n    _audio.set_volume(bus, 0.0)',
      [["L64", 2, true]],
    ],
    [
      "4-space indented loop header and body",
      '    for bus in ["Music", "NotABus"]:\n        _audio.set_volume(bus, 0.0)',
      [["L64", 2, true]],
    ],
    [
      "tab-indented loop with tab+space body",
      '\tfor bus in ["Music", "Ambient"]:\n\t    _audio.set_volume(bus, 0.0)',
      [["L64", 2, true]],
    ],
    [
      "volumes.assign({}) invalidates seed before set_volume",
      [
        'for bus in ["Music", "Ambient"]:',
        "\t_audio.volumes[bus] = 0.0",
        "\t_audio.volumes.assign({})",
        "\t_audio.set_volume(bus, 0.0)",
      ].join("\n"),
      [["L64", 4, true]],
    ],
  ];
  for (const [label, src, expected] of cases) {
    assert.deepEqual(
      lintAudioBuses("tests/a.gd", "tests/a.gd", src, buses).map((f) => [
        f.rule,
        f.line,
        f.unconditional,
      ]),
      expected,
      label,
    );
  }
  const cleanSpaceSeeded = [
    '    for bus in ["Music", "Ambient"]:',
    "        _audio.volumes[bus] = 0.0",
    "        _audio.set_volume(bus, 0.0)",
  ].join("\n");
  assert.deepEqual(lintAudioBuses("tests/a.gd", "tests/a.gd", cleanSpaceSeeded, buses), []);
});

test("L64s flags legacy string .connect() and emit_signal() in src/ and allows typed Signal calls", () => {
  const bad = ['events.connect("hit", cb)', 'emit_signal("hit", 1)'].join("\n");
  assert.deepEqual(
    lintLegacySignals("src/a.gd", "src/a.gd", bad).map((f) => [f.rule, f.line]),
    [
      ["L64s", 1],
      ["L64s", 2],
    ],
  );
  const clean = ["events.hit.connect(cb)", "events.hit.emit(1)"].join("\n");
  assert.deepEqual(lintLegacySignals("src/a.gd", "src/a.gd", clean), []);
});
