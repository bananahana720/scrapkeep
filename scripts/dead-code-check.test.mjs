import assert from "node:assert/strict";
import test from "node:test";
import { collectProdDeadState, collectTestRefs, lintL69 } from "./dead-code-check.mjs";

test("L69 catches dead unreferenced src/ scripts unconditionally and test-only prod functions (LIVE-41)", () => {
  const prodState = collectProdDeadState({
    srcFiles: [
      {
        path: "sketches/core-loop/src/presentation/spillway_fx.gd",
        rel: "src/presentation/spillway_fx.gd",
        text: "extends Node3D\nfunc step_mist(dt: float) -> void:\n\tpass\nfunc live_draw() -> void:\n\tpass\n",
      },
      {
        path: "sketches/core-loop/src/world/dead_module.gd",
        rel: "src/world/dead_module.gd",
        text: "extends RefCounted\nfunc never_used() -> void:\n\tpass\n",
      },
      {
        path: "sketches/core-loop/src/game.gd",
        rel: "src/game.gd",
        text: 'const Fx := preload("res://src/presentation/spillway_fx.gd")\nfunc go(fx):\n\tfx.live_draw()\n',
      },
    ],
    sceneFiles: [
      {
        path: "sketches/core-loop/main.tscn",
        rel: "main.tscn",
        text: '[ext_resource type="Script" path="res://src/game.gd" id="1"]\n',
      },
    ],
  });
  const testRefs = collectTestRefs({
    testFiles: [
      {
        path: "sketches/core-loop/tests/tom2_test.gd",
        rel: "tests/tom2_test.gd",
        text: 'const Fx := preload("res://src/presentation/spillway_fx.gd")\nfunc run(fx):\n\tfx.step_mist(0.016)\n',
      },
    ],
  });
  const findings = lintL69({ prodState, testRefs });
  assert.deepEqual(
    findings.map((f) => [f.rule, f.path, f.line, Boolean(f.unconditional)]),
    [
      ["L69", "sketches/core-loop/src/world/dead_module.gd", 1, true],
      ["L69", "sketches/core-loop/src/presentation/spillway_fx.gd", 2, false],
    ],
  );
});

test("L69 allows dynamic script templates, polymorphic/scene calls, and virtual/reset hooks", () => {
  const prodState = collectProdDeadState({
    srcFiles: [
      {
        path: "sketches/core-loop/src/dev/agent_play.gd",
        rel: "src/dev/agent_play.gd",
        text: 'func go(name):\n\treturn load("res://src/dev/%s_yard.gd" % name)\n',
      },
      {
        path: "sketches/core-loop/src/dev/door_yard.gd",
        rel: "src/dev/door_yard.gd",
        text: "extends Node\nfunc _physics_process(_dt):\n\tpass\nstatic func _reset():\n\tpass\n",
      },
      {
        path: "sketches/core-loop/src/combat/a.gd",
        rel: "src/combat/a.gd",
        text: "extends Node\nfunc break_attack():\n\tpass\nfunc _on_hit():\n\tpass\n",
      },
      {
        path: "sketches/core-loop/src/combat/b.gd",
        rel: "src/combat/b.gd",
        text: 'const A := preload("res://src/combat/a.gd")\nconst Agent := preload("res://src/dev/agent_play.gd")\nfunc hit(enemy):\n\tenemy.break_attack()\n',
      },
    ],
    sceneFiles: [
      {
        path: "sketches/core-loop/main.tscn",
        rel: "main.tscn",
        text: '[ext_resource type="Script" path="res://src/combat/b.gd" id="1"]\n[connection signal="body_entered" from="." to="." method="_on_hit"]\n',
      },
    ],
  });
  const testRefs = collectTestRefs({
    testFiles: [
      {
        path: "sketches/core-loop/tests/a_test.gd",
        rel: "tests/a_test.gd",
        text: "func check(a):\n\ta.break_attack()\n\ta._on_hit()\n\ta._reset()\n",
      },
    ],
  });
  assert.deepEqual(lintL69({ prodState, testRefs }), []);
  const fastTestRefs = collectTestRefs({
    testFiles: [
      {
        path: "sketches/core-loop/tests/a_test.gd",
        rel: "tests/a_test.gd",
        text: "func check(a):\n\ta.break_attack()\n\ta._on_hit()\n\ta._reset()\n",
      },
    ],
    prodState,
  });
  assert.deepEqual(lintL69({ prodState, testRefs: fastTestRefs }), []);
});
