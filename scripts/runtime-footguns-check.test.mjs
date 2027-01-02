import assert from "node:assert/strict";
import test from "node:test";
import { lintFailedLoads, lintL71 } from "./runtime-footguns-check.mjs";

test("L71a catches unguarded dynamic ImmediateMesh.surface_begin and allows guarded/lazy/fixed draws", () => {
  const bad = [
    "func draw(pts):",
    "\tim.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tfor p in pts:",
    "\t\tim.surface_add_vertex(p)",
    "\tim.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      bad,
    ).map((f) => [f.rule, f.line]),
    [["L71", 2]],
  );

  const cleanGuarded = [
    "func draw(pts):",
    "\tif pts.is_empty():",
    "\t\treturn",
    "\tim.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tfor p in pts:",
    "\t\tim.surface_add_vertex(p)",
    "\tim.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      cleanGuarded,
    ),
    [],
  );

  const badRangeTwoArg = [
    "func draw(mesh, pts):",
    "\tmesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tfor i in range(0, pts.size()):",
    "\t\tmesh.surface_add_vertex(pts[i])",
    "\tmesh.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      badRangeTwoArg,
    ).map((f) => [f.rule, f.line]),
    [["L71", 2]],
  );

  const badNestedIf = [
    "func draw(mesh, pts, show_trails):",
    "\tmesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tif show_trails:",
    "\t\tfor p in pts:",
    "\t\t\tmesh.surface_add_vertex(p)",
    "\tmesh.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      badNestedIf,
    ).map((f) => [f.rule, f.line]),
    [["L71", 2]],
  );

  const badBareSize = [
    "func draw_size_bypass(im, pts):",
    "\tvar _n := pts.size()",
    "\tim.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tfor p in pts:",
    "\t\tim.surface_add_vertex(p)",
    "\tim.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      badBareSize,
    ).map((f) => [f.rule, f.line]),
    [["L71", 3]],
  );

  const badPriorLoopSize = [
    "func draw_after_loop(im, pts):",
    "\tfor i in range(0, pts.size()):",
    "\t\tpass",
    "\tim.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tfor p in pts:",
    "\t\tim.surface_add_vertex(p)",
    "\tim.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      badPriorLoopSize,
    ).map((f) => [f.rule, f.line]),
    [["L71", 4]],
  );

  const cleanSizeCmp = [
    "func draw_guarded(im, pts):",
    "\tif pts.size() < 2:",
    "\t\treturn",
    "\tim.surface_begin(Mesh.PRIMITIVE_TRIANGLES)",
    "\tfor p in pts:",
    "\t\tim.surface_add_vertex(p)",
    "\tim.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      cleanSizeCmp,
    ),
    [],
  );

  const cleanLazy = [
    "func draw(pts):",
    "\tfor p in pts:",
    "\t\tif not _line_open:",
    "\t\t\tim.surface_begin(Mesh.PRIMITIVE_LINES)",
    "\t\t\t_line_open = true",
    "\t\tim.surface_add_vertex(p)",
    "\tif _line_open:",
    "\t\tim.surface_end()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/presentation/a.gd",
      "src/presentation/a.gd",
      cleanLazy,
    ),
    [],
  );
});

test("L71b unconditionally catches PROCESS_MODE_DISABLED on combat/physics bodies without keep-active guard (LIVE-32)", () => {
  const bad = [
    "func freeze_enemy(enemy):",
    "\tenemy.process_mode = Node.PROCESS_MODE_DISABLED",
  ].join("\n");
  assert.deepEqual(
    lintL71("sketches/core-loop/src/combat/a.gd", "src/combat/a.gd", bad).map(
      (f) => [f.rule, f.line, f.unconditional],
    ),
    [["L71", 2, true]],
  );

  const cleanKeepActive = [
    "func freeze_enemy(enemy):",
    "\tenemy.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE",
    "\tenemy.process_mode = Node.PROCESS_MODE_DISABLED",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/combat/a.gd",
      "src/combat/a.gd",
      cleanKeepActive,
    ),
    [],
  );

  const cleanFree = [
    "func kill(node):",
    "\tnode.process_mode = Node.PROCESS_MODE_DISABLED",
    "\tnode.queue_free()",
  ].join("\n");
  assert.deepEqual(
    lintL71("sketches/core-loop/src/combat/a.gd", "src/combat/a.gd", cleanFree),
    [],
  );

  const cleanHolder = [
    "func warm():",
    "\tholder.process_mode = Node.PROCESS_MODE_DISABLED",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/boss/boss.gd",
      "src/boss/boss.gd",
      cleanHolder,
    ),
    [],
  );
});

test("L71c catches unparented queue_free() patterns (take_off, not is_inside_tree, bare/dotted remove_child, single-line)", () => {
  const badTakeOff = [
    "func drop(machine):",
    '\tvar loose := machine.take_off("Part_Float1")',
    "\tloose.queue_free()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/combat/a.gd",
      "src/combat/a.gd",
      badTakeOff,
    ).map((f) => [f.rule, f.line, Boolean(f.unconditional)]),
    [["L71", 3, true]],
  );

  const badNotInside = [
    "func drop(node):",
    "\tif not node.is_inside_tree():",
    "\t\tnode.queue_free()",
    "\tif not node.is_inside_tree(): node.queue_free()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/combat/a.gd",
      "src/combat/a.gd",
      badNotInside,
    ).map((f) => [f.rule, f.line, Boolean(f.unconditional)]),
    [
      ["L71", 3, true],
      ["L71", 4, true],
    ],
  );

  const badRemove = [
    "func drop(parent, old, x):",
    "\tparent.remove_child(old)",
    "\told.queue_free()",
    "\tremove_child(x)",
    "\tx.queue_free()",
    "\tremove_child(x); x.queue_free()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/combat/a.gd",
      "src/combat/a.gd",
      badRemove,
    ).map((f) => [f.rule, f.line, Boolean(f.unconditional)]),
    [
      ["L71", 3, false],
      ["L71", 5, false],
      ["L71", 6, false],
    ],
  );

  const cleanFree = [
    "func drop(machine):",
    '\tvar loose := machine.take_off("Part_Float1")',
    "\tloose.free()",
  ].join("\n");
  assert.deepEqual(
    lintL71("sketches/core-loop/src/combat/a.gd", "src/combat/a.gd", cleanFree),
    [],
  );

  const cleanBareAddChild = [
    "func reparent(pool):",
    "\tvar x := pool.take_off()",
    "\tadd_child(x)",
    "\tx.queue_free()",
  ].join("\n");
  assert.deepEqual(
    lintL71(
      "sketches/core-loop/src/combat/a.gd",
      "src/combat/a.gd",
      cleanBareAddChild,
    ),
    [],
  );
});

test("L71d: outside exception_hold.gd nobody changes the exceptions of something called a ball or body()", () => {
  const lines = (rel, text) =>
    lintL71(rel, rel, text).map((f) => [f.rule, f.path, f.line]);
  const old =
    "func install(w):\n\tw.target.body().add_collision_exception_with(w)\n";
  assert.deepEqual(lines("src/combat/warden_islands.gd", old), [
    ["L71", "src/combat/warden_islands.gd", 2],
  ]);
  assert.deepEqual(
    lines("src/a.gd", "\t_ball.remove_collision_exception_with(w)"),
    [["L71", "src/a.gd", 1]],
  );
  assert.deepEqual(lines("src/movement/exception_hold.gd", old), []);
  assert.deepEqual(
    lines(
      "src/a.gd",
      "\t# _ball.add_collision_exception_with(w)\n\thull.add_collision_exception_with(ball)",
    ),
    [],
  );
});

test("L71e: a failed load in a list is not looked for with null", () => {
  const lines = (text) =>
    lintL71("src/a.gd", "src/a.gd", text).map((f) => f.line);
  assert.deepEqual(
    lines("\tif not rings.has(null):\n\tif a.find(null) < 0:"),
    [1, 2],
  );
  assert.deepEqual(
    lines("\tif rings.all(is_instance_valid): # not rings.has(null)"),
    [],
  );
  assert.deepEqual(lines("\treturn weights.get(key, null)"), []);
  const inTest = lintFailedLoads(
    "tests/a_test.gd",
    "extends SceneTree\n\tif blades.has(null):",
  );
  assert.deepEqual(
    inTest.map((f) => [f.rule, f.line]),
    [["L71", 2]],
  );
});

test("L71f: only a function handed to the drawing thread asks the graphics card for a picture", () => {
  const lines = (rel, text) => lintL71(rel, rel, text).map((f) => f.line);
  const ask = "\tvar format := card.texture_get_format(held)\n";
  const handed =
    "func grab():\n\tRenderingServer.call_on_render_thread(_read.bind(rid))\n\nstatic func _read(rid):\n";
  assert.deepEqual(lines("src/a.gd", `func grab():\n${ask}`), [2]);
  assert.deepEqual(lines("src/a.gd", handed + ask), []);
  assert.deepEqual(
    lines("src/a.gd", `${handed}\tpass\n\nfunc other():\n${ask}`),
    [8],
  );
  assert.deepEqual(
    lines("src/a.gd", "func grab():\n\t# card.texture_get_format(held)\n"),
    [],
  );
});

test("L71g: play does not read back what it gave the drawing", () => {
  const lines = (rel, text) => lintL71(rel, rel, text).map((f) => f.line);
  const ask =
    'func step():\n\tvar lit = lamp.get_instance_shader_parameter("lit")\n';
  assert.deepEqual(lines("src/world/a.gd", ask), [2]);
  assert.deepEqual(lines("src/dev/a.gd", ask), []);
  assert.deepEqual(lines("tests/a.gd", ask), []);
});
