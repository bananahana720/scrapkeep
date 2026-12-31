import assert from "node:assert/strict";
import test from "node:test";
import { lintL67 } from "./signal-lifetime-check.mjs";

test("L67 flags unguarded cross-node event-bus lambda .connect(func on Node subclasses", () => {
  const bad1 = [
    "extends Node3D",
    "func _ready() -> void:",
    "\tctx.events.enemy_killed.connect(func(_k, _a, _s): pass)",
  ].join("\n");
  assert.deepEqual(
    lintL67("sketches/core-loop/src/combat/a.gd", "src/combat/a.gd", bad1).map((f) => [
      f.rule,
      f.line,
    ]),
    [["L67", 3]],
  );

  const bad2 = [
    "extends Node",
    "func bind(w) -> void:",
    "\tw.fleet.events().shot_fired.connect(func(_w, _f, _t): pass)",
  ].join("\n");
  assert.deepEqual(
    lintL67("sketches/core-loop/src/presentation/b.gd", "src/presentation/b.gd", bad2).map((f) => [
      f.rule,
      f.line,
    ]),
    [["L67", 3]],
  );
  const badMultiline = [
    "extends Node3D",
    "func setup(_events, enemy):",
    "\t_events.stage_started.connect(",
    "\t\tfunc():",
    "\t\t\tpass",
    "\t)",
    "\t_events.stage_started.connect(func():",
    "\t\tenemy.tree_exiting.connect(func(): pass, CONNECT_ONE_SHOT)",
    "\t)",
    "\t_events.stage_started.connect(func():",
    "\t\tvar arr := [1, CONNECT_ONE_SHOT]",
    "\t\tuse(arr)",
    "\t)",
    "\t_events.stage_started.connect(func():",
    '\t\tvar d := {"a": 1, "b": CONNECT_ONE_SHOT}',
    "\t\tuse(d)",
    "\t)",
  ].join("\n");
  assert.deepEqual(
    lintL67("sketches/core-loop/src/combat/c.gd", "src/combat/c.gd", badMultiline).map((f) => [
      f.rule,
      f.line,
    ]),
    [
      ["L67", 3],
      ["L67", 7],
      ["L67", 10],
      ["L67", 14],
    ],
  );
});

test("L67 allows SignalLifetime.listen, multiline CONNECT_ONE_SHOT, RefCounted, and self/UI signals", () => {
  const cleanListen = [
    "extends Node3D",
    "func _ready() -> void:",
    "\tSignalLifetime.listen(self, events.enemy_killed, func(_k, _a, _s): pass)",
  ].join("\n");
  assert.deepEqual(
    lintL67("sketches/core-loop/src/combat/a.gd", "src/combat/a.gd", cleanListen),
    [],
  );

  const cleanOneShot = [
    "extends Node3D",
    "func _ready() -> void:",
    "\tevents.stage_entered.connect(func(_s, _r):",
    '\t\tvar d := {"a": 1}',
    "\t\tuse(d), CONNECT_ONE_SHOT)",
  ].join("\n");
  assert.deepEqual(
    lintL67("sketches/core-loop/src/combat/a.gd", "src/combat/a.gd", cleanOneShot),
    [],
  );

  const cleanRefCounted = [
    "extends RefCounted",
    "func bind(events) -> void:",
    "\tevents.run_started.connect(func(_c): pass)",
  ].join("\n");
  assert.deepEqual(
    lintL67("sketches/core-loop/src/core/r.gd", "src/core/r.gd", cleanRefCounted),
    [],
  );

  const cleanUi = [
    "extends Control",
    "func _ready() -> void:",
    "\tbtn.pressed.connect(func(): pass)",
  ].join("\n");
  assert.deepEqual(lintL67("sketches/core-loop/src/ui/u.gd", "src/ui/u.gd", cleanUi), []);
});
