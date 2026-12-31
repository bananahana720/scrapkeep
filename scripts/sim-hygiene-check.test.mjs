import assert from "node:assert/strict";
import test from "node:test";
import { lintL72, lintRunStateParity } from "./sim-hygiene-check.mjs";

test("L72a flags func _process() in simulation layers and allows presentation/ui layers", () => {
  const proc = "extends Node3D\nfunc _process(_delta: float) -> void:\n\tpass\n";
  assert.deepEqual(
    lintL72("sketches/core-loop/src/combat/foo.gd", "src/combat/foo.gd", proc).map((f) => [
      f.rule,
      f.line,
      Boolean(f.unconditional),
    ]),
    [["L72", 2, false]],
  );
  assert.deepEqual(
    lintL72("sketches/core-loop/src/presentation/fx.gd", "src/presentation/fx.gd", proc),
    [],
  );
});

test("L72b unconditionally enforces RunState begin() reset parity and entrance/park serialization parity", () => {
  const cleanRunState = [
    "extends RefCounted",
    "var events",
    "var extra_hook := Callable()",
    "var stage := 1",
    "var score := 0",
    "var flag: bool:",
    "\tget: return stage > 1",
    "func begin(_c) -> void:",
    "\tstage = 1",
    "\tscore = 0",
    'const ENTRANCE_KEYS := {"schema": "int", "stage": "int"}',
    'const ENTRANCE_OPTIONAL := {"score": "int"}',
    'const PARK_ONLY := {"stage_time": "num"}',
    "func to_entrance_doc(_tree = null) -> Dictionary:",
    "\tvar doc := {}",
    '\tdoc.merge({"schema": 1, "stage": stage}, true)',
    '\tdoc["score"] = score',
    "\treturn doc",
    "func from_entrance_doc(doc) -> bool:",
    '\tstage = int(doc["stage"])',
    '\tscore = int(doc.get("score", 0))',
    "\treturn true",
    "func to_now_doc(tree) -> Dictionary:",
    '\treturn {"run": to_entrance_doc(tree), "park": {"stage_time": 0.0}}',
    "func take_up_now(doc: Dictionary) -> bool:",
    "\tvar t = float(doc.park.stage_time)",
    "\treturn t >= 0.0",
  ].join("\n");
  assert.deepEqual(
    lintRunStateParity("sketches/core-loop/src/core/run_state.gd", cleanRunState),
    [],
  );

  const missingReset = cleanRunState.replace(
    "var score := 0",
    "var score := 0\nvar leak_counter := 0",
  );
  const resetHits = lintRunStateParity("sketches/core-loop/src/core/run_state.gd", missingReset);
  assert.equal(resetHits.length, 1);
  assert.equal(resetHits[0].unconditional, true);
  assert.match(resetHits[0].message, /leak_counter/);

  const missingRoundTrip = cleanRunState.replace(
    '\tdoc["score"] = score',
    '\tdoc["score"] = score\n\tdoc["ghost_field"] = 1',
  );
  const serHits = lintRunStateParity("sketches/core-loop/src/core/run_state.gd", missingRoundTrip);
  assert.equal(serHits.length, 2);
  const readOnlyInBegin = cleanRunState
    .replace("var score := 0", "var score := 0\nvar leak_counter := 0")
    .replace("\tscore = 0", "\tscore = 0\n\tvar _snap := leak_counter");
  const readOnlyHits = lintRunStateParity(
    "sketches/core-loop/src/core/run_state.gd",
    readOnlyInBegin,
  );
  assert.equal(readOnlyHits.length, 1);
  assert.match(readOnlyHits[0].message, /leak_counter/);

  const secondMerge = cleanRunState.replace(
    '\tdoc["score"] = score',
    '\tdoc.merge({"score": score, "ghost_second": 1}, true)',
  );
  const secondMergeHits = lintRunStateParity(
    "sketches/core-loop/src/core/run_state.gd",
    secondMerge,
  );
  assert.equal(secondMergeHits.length, 2);
  assert.ok(secondMergeHits.some((h) => h.message.includes("ghost_second")));
});
