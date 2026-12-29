import assert from "node:assert/strict";
import test from "node:test";
import { lintL73 } from "./test-quality-check.mjs";

test("L73a flags unparenthesized mixed and/or in assertions (including outer parens and multiline) and allows parenthesized conditions", () => {
  const bad = [
    '_t.check("x", a and b or c, "msg")',
    '_t.check("outer", (a and b or c))',
    '_t.check("neg", not (a and b or c))',
    '_t.check("multiline", a and',
    "\tb or c)",
    '_t.check("ternary",',
    "\ttrue",
    "\tif a and b or c",
    "\telse false)",
  ].join("\n");
  assert.deepEqual(
    lintL73("tests/a_test.gd", bad).map((f) => [f.rule, f.line]),
    [
      ["L73", 1],
      ["L73", 2],
      ["L73", 3],
      ["L73", 4],
      ["L73", 6],
    ],
  );
  const clean = [
    '_t.check("x", a and (b or c), "msg")',
    '_t.check("call", foo(a and b, c or d))',
    "if a and b or c:",
    "\tpass",
  ].join("\n");
  assert.deepEqual(lintL73("tests/a_test.gd", clean), []);
});

test("L73b flags vacuous empty guards around assertions (including single-line and unrelated prior check) and allows same-statement prior checks, else branches, return loops, and fail-fast false assertions", () => {
  const bad = [
    "func test_x(items, arr):",
    '\t_t.check("setup ok", true)',
    "\tvar local_items := items",
    "\tif not local_items.is_empty():",
    '\t\t_t.check("ok", local_items[0] > 0)',
    '\tif not arr.is_empty(): _t.check("single-line vacuous", arr[0] > 0)',
  ].join("\n");
  assert.deepEqual(
    lintL73("tests/a_test.gd", bad).map((f) => [f.rule, f.line]),
    [
      ["L73", 4],
      ["L73", 6],
    ],
  );

  const cleanPrior = [
    "func test_x(items):",
    '\t_t.check("non-empty", not items.is_empty())',
    "\tif not items.is_empty():",
    '\t\t_t.check("ok", items[0] > 0)',
  ].join("\n");
  assert.deepEqual(lintL73("tests/a_test.gd", cleanPrior), []);

  const cleanFailFast = [
    "func test_x(missing):",
    "\tif not missing.is_empty():",
    '\t\t_t.check("none missing", false, str(missing))',
  ].join("\n");
  assert.deepEqual(lintL73("tests/a_test.gd", cleanFailFast), []);

  const cleanReturn = [
    "func test_x(items):",
    "\tif not items.is_empty():",
    '\t\t_t.check("ok", items[0] > 0)',
    "\t\treturn",
  ].join("\n");
  assert.deepEqual(lintL73("tests/a_test.gd", cleanReturn), []);
});

test("L73c flags unguarded -1 sentinel comparisons from find() and -1 vars while allowing >= 0 guards and < 0 not-found checks", () => {
  const badDirect = '_t.check("order", arr.find("a") < arr.find("b"))\n';
  assert.deepEqual(
    lintL73("tests/a_test.gd", badDirect).map((f) => [f.rule, f.line]),
    [["L73", 1]],
  );

  const badVar = [
    "func f(limit):",
    "\tvar hit_t := -1.0",
    '\t_t.check("fast", hit_t < 2.0)',
    "\tvar idx := -1",
    '\t_t.check("flipped", 5 > idx)',
    '\t_t.check("flipped_eq", limit >= idx)',
  ].join("\n");
  assert.deepEqual(
    lintL73("tests/a_test.gd", badVar).map((f) => [f.rule, f.line]),
    [
      ["L73", 3],
      ["L73", 5],
      ["L73", 6],
    ],
  );

  const flippedOnly = ["func f() -> void:", "\tvar idx := -1", '\t_t.check("gt", 5 > idx)'].join(
    "\n",
  );
  assert.deepEqual(
    lintL73("tests/a_test.gd", flippedOnly).map((f) => [f.rule, f.line]),
    [["L73", 3]],
  );

  const clean = [
    "func f(arr):",
    '\t_t.check("missing", arr.find("a") < 0)',
    '\t_t.check("order", arr.find("a") >= 0 and arr.find("a") < arr.find("b"))',
    "\tvar hit_t := -1.0",
    '\t_t.check("range", hit_t >= 0.0 and hit_t < 2.0)',
    "\tvar idx := -1",
    '\t_t.check("bounded_flipped", idx >= 0 and 5 > idx)',
    '\t_t.check("sentinel_zero", 0 > idx)',
    '\t_t.check("sentinel_neg1", -1 >= idx)',
  ].join("\n");
  assert.deepEqual(lintL73("tests/a_test.gd", clean), []);
});

test("L73d flags >=600 frame spin-loops and >=300 unconditional frame spin-loops (including const counts and dotted await tree.physics_frame)", () => {
  const bad = [
    "const SPIN := 600",
    "func f(tree):",
    "\tfor i in SPIN:",
    "\t\tawait physics_frame",
    "\t\tif done:",
    "\t\t\tbreak",
    "\tfor j in 300:",
    "\t\tawait physics_frame",
    "\tfor k in 600:",
    "\t\tawait tree.physics_frame",
    "\tfor m in 300:",
    "\t\tawait get_tree().process_frame",
    "\tfor n in 600: await tree.physics_frame",
    "\tfor p in range(0, 600):",
    "\t\tawait tree.physics_frame",
    "\tfor q in range(0, SPIN): await tree.physics_frame",
  ].join("\n");
  assert.deepEqual(
    lintL73("tests/a_test.gd", bad).map((f) => [f.rule, f.line]),
    [
      ["L73", 3],
      ["L73", 7],
      ["L73", 9],
      ["L73", 11],
      ["L73", 13],
      ["L73", 14],
      ["L73", 16],
    ],
  );

  const clean = [
    "func f(tree):",
    "\tfor i in 120:",
    "\t\tawait tree.physics_frame",
    "\tfor j in 300:",
    "\t\tawait tree.physics_frame",
    "\t\tif done:",
    "\t\t\tbreak",
    "\tfor k in 120: await tree.physics_frame",
    "\tfor m in range(0, 120):",
    "\t\tawait tree.physics_frame",
  ].join("\n");
  assert.deepEqual(lintL73("tests/a_test.gd", clean), []);
});
