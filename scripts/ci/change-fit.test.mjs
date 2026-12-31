import assert from "node:assert/strict";
import test from "node:test";
import {
  changedParts,
  deadGuards,
  guardsOf,
  hunksOf,
  rankTests,
  readTests,
  unfoundTests,
} from "./change-fit.mjs";

const OLD = `extends Node

const LIMIT := 4


func spin_wheel(speed: float) -> void:
	wheel_angle += speed


func drop_anchor() -> void:
	anchor_depth = 0.0
`;
const NOW = OLD.replace("wheel_angle += speed", "wheel_angle += speed * 2.0");
const SPIN = {
  rel: "src/rig.gd",
  diff: "@@ -7 +7 @@\n-	wheel_angle += speed\n+	wheel_angle += speed * 2.0\n",
  old: OLD,
  now: NOW,
};
const TESTS = [
  ["tests/anchor_test.gd", "func _init():\n	drop_anchor()\n	check(anchor_depth)\n"],
  ["tests/wheel_test.gd", "func _init():\n	rig.spin_wheel(2.0)\n	check(wheel_angle)\n"],
  ["tests/far_test.gd", "func _init():\n	play_whole_match()\n"],
  ["tests/other_test.gd", "func _init():\n	nothing_alike()\n"],
];

test("a hunk with no lines on one side still points at its function", () => {
  assert.deepEqual(hunksOf("@@ -7,2 +6,0 @@"), { old: [[6, 8]], now: [[5, 6]] });
});

test("only the function that was touched speaks for a change", () => {
  const parts = changedParts([SPIN]);
  assert.deepEqual(
    parts.map((part) => part.name),
    ["spin_wheel"],
  );
  assert.ok(parts[0].words.has("wheel_angle"));
  assert.ok(!parts[0].words.has("anchor_depth"));
});

test("a removed function is still known by its old text", () => {
  const cut = OLD.slice(0, OLD.indexOf("func drop_anchor"));
  const parts = changedParts([{ rel: "src/rig.gd", diff: "@@ -10,2 +9,0 @@", old: OLD, now: cut }]);
  assert.ok(parts.some((part) => part.name === "drop_anchor" && part.words.has("anchor_depth")));
});

test("the test that uses the changed function comes first", () => {
  const ranked = rankTests(readTests(TESTS), changedParts([SPIN]));
  assert.deepEqual(
    ranked.map((row) => row.test),
    ["tests/wheel_test.gd"],
  );
});

test("a guards line puts a test first when its function changes, and only then", () => {
  const tests = TESTS.with(2, [TESTS[2][0], `# guards: src/rig.gd spin_wheel\n${TESTS[2][1]}`]);
  assert.equal(rankTests(readTests(tests), changedParts([SPIN]))[0].test, "tests/far_test.gd");
  const other = { ...SPIN, rel: "src/other.gd" };
  assert.notEqual(rankTests(readTests(tests), changedParts([other]))[0].test, "tests/far_test.gd");
});

test("a guards line can name several functions", () => {
  assert.deepEqual(guardsOf("# guards: src/a.gd one two\nfunc x():\n"), [
    { rel: "src/a.gd", name: "one" },
    { rel: "src/a.gd", name: "two" },
  ]);
});

test("a guards line must name something the game still has", () => {
  const tests = [
    ["tests/a_test.gd", "# guards: src/rig.gd spin_wheel gone_now\n# guards: src/no.gd x_y\n"],
  ];
  assert.deepEqual(
    deadGuards(tests, (rel) => (rel === "src/rig.gd" ? NOW : undefined)).map((row) => row.name),
    ["gone_now", "x_y"],
  );
});

test("a new test no change leads to is reported until it says what it guards", () => {
  const ask = (tests, own) => unfoundTests(readTests(tests), [SPIN], { places: 1, ...own });
  const far = { added: ["tests/far_test.gd"], edited: ["tests/wheel_test.gd"] };
  assert.deepEqual(ask(TESTS, far), ["tests/far_test.gd"]);
  assert.deepEqual(ask(TESTS, { added: ["tests/wheel_test.gd"], edited: [] }), []);
  assert.deepEqual(
    ask(TESTS, { added: [], edited: ["tests/far_test.gd", "tests/wheel_test.gd"] }),
    [],
  );
  const said = TESTS.with(2, [TESTS[2][0], `# guards: src/rig.gd spin_wheel\n${TESTS[2][1]}`]);
  assert.deepEqual(ask(said, far), []);
});
