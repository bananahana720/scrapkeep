import assert from "node:assert/strict";
import test from "node:test";
import { BALL_HARM, FAIRNESS, ballHarm, secondsOf } from "./ball-harm.mjs";

const FILE = "src/combat/a.gd";
const PLAIN = [
  "const WARN := 0.9",
  "func _go_live() -> void:",
  "\tif ring.contains(ball):",
  "\t\thit_player.emit(DAMAGE, Vector3.ZERO)",
].join("\n");
const MARK = { [`${FILE} _go_live`]: { by: "mark", s: "WARN" } };

const red = (text, rows = MARK, rel = FILE, fairness = FAIRNESS) =>
  ballHarm([rel], () => text, rows, fairness).findings.map((item) => item.message);

test("a blow with a mark it asks, filled long enough, passes and is listed with its time", () => {
  const { findings, list } = ballHarm([FILE], () => PLAIN, MARK);
  assert.deepEqual(findings, []);
  assert.deepEqual(
    list.map(({ name, line, seconds }) => [name, line, seconds]),
    [["_go_live", 4, 0.9]],
  );
});

test("every way to hurt the ball needs a row", () => {
  for (const line of [
    "hit_player.emit(DAMAGE, Vector3.ZERO)",
    "counter_hit.emit(DAMAGE, Vector3.ZERO)",
    "deal_big_hit(Vector3.ZERO)",
    'ctx.run.big_hit("new_blow")',
    'ctx.run.damage(5.0, "new_blow")',
    'run.call(&"damage", 5.0, "new_blow")',
    'var hit := Callable(run, "big_hit")',
    "run.hp -= 5.0",
    "ctx.run.hp = 3.0",
    "run_ref.hp -= 3.0",
    "hit_player.emit.call_deferred(DAMAGE, Vector3.ZERO)",
    'ctx.run.call_deferred(&"damage", 5.0, "new_blow")',
    'var fall := Callable(fleet.combat, "_on_player_hit").bind(12.0)',
    "run.set_max_hp(run.max_hp - 5.0)",
  ]) {
    const [message] = red(`func _new_blow():\n\t${line}\n`, {});
    assert.match(message ?? "", /_new_blow hurts the ball and no row/, line);
  }
  for (const line of ["if run.hp == 3.0:", "# run.damage(5.0)", "enemy.damage(5.0)"])
    assert.deepEqual(red(`func f():\n\t${line}\n`, {}), [], line);
});

test("a warning that is too short, or whose time is gone, turns red", () => {
  assert.match(red(PLAIN.replace("0.9", "0.5"))[0], /announced 0.5 s before the blow/);
  assert.match(red(`${PLAIN}\n\twarn_seconds = 0.2`)[0], /announced 0.2 s before the blow/);
  const quick = { [`${FILE} _go_live`]: { by: "mark", s: "WARN", pace: [FILE, "PACE"] } };
  assert.match(red(`const PACE := 2.0\n${PLAIN}`, quick)[0], /announced 0.45 s before the blow/);
  assert.match(red(PLAIN.replace("WARN", "WAIT"))[0], /a time that is not to be found/);
});

test("a blow that does not ask its mark turns red", () => {
  assert.match(
    red(PLAIN.replace("ring.contains(ball)", "near(ball)"))[0],
    /without asking its mark/,
  );
});

test("a second blow in the same function, and a row without a blow, turn red", () => {
  assert.match(red(`${PLAIN}\n\thit_player.emit(1.0, Vector3.UP)`)[0], /in 2 lines/);
  assert.match(red("func _go_live():\n\tpass")[0], /no more/);
});

test("who hands a blow to a door needs a row of its own", () => {
  const text = 'func _hurt(kind):\n\tctx.run.big_hit(kind)\nfunc _bite():\n\t_hurt("bite")\n';
  assert.match(
    red(text, { [`${FILE} _hurt`]: { by: "door" } })[0],
    /_bite hurts the ball and no row/,
  );
});

test("a boss's blow that the recorder of the runs would call unknown turns red", () => {
  const rel = "src/boss/a.gd";
  const rows = { [`${rel} _go_live`]: { by: "mark", s: "WARN", boss: ["brindle_crate"] } };
  assert.deepEqual(red(PLAIN, rows, rel), []);
  assert.match(
    red(PLAIN, rows, rel, { ...FAIRNESS, bossAttacks: {} })[0],
    /brindle_crate has no row/,
  );
});

test("a blow of the world that the recorder would call unknown turns red", () => {
  const rows = { [`${FILE} _go_live`]: { by: "mark", s: "WARN", world: "great_ball" } };
  assert.deepEqual(red(PLAIN, rows), []);
  assert.match(
    red(PLAIN, rows, FILE, { ...FAIRNESS, worldCauses: [] })[0],
    /great_ball is not in worldCauses/,
  );
});

test("an exported game that can switch the experiments on turns red", () => {
  const shut = [
    "var experimental_override := false",
    "func _attach_experimental() -> void:",
    "\tif not experimental_override and (test_mode or not _experimental_asked()):",
    "\t\treturn",
    "static func _experimental_asked() -> bool:",
    '\tif not OS.has_feature("editor"):',
    "\t\treturn false",
    "",
  ].join("\n");
  const says = (text) =>
    ballHarm(
      ["src/game.gd", "src/experimental/a.gd"],
      (rel) => (rel === "src/game.gd" ? text : ""),
      {},
    ).findings.map((item) => item.message);
  assert.deepEqual(says(shut), []);
  assert.match(says(shut.replace('"editor"', '"pc"'))[0], /can switch on src\/experimental/);
  for (const [from, to] of [
    [":= false", ":= true"],
    [":= false", ": bool = true"],
    ["void:\n", "void:\n\tload(EXPERIMENTAL_BRIDGE)\n"],
  ])
    assert.match(says(shut.replace(from, to))[0], /can switch on src\/experimental/, to);
  assert.match(says(`${shut}\texperimental_override = true\n`)[0], /Only a test may do that/);
});

test("what is down as harmless keeps the line that makes it so", () => {
  const rows = { [`${FILE} f`]: { by: "safe", why: "never the last", holds: /maxf\(1\.0,/ } };
  assert.deepEqual(red("func f():\n\trun.hp = maxf(1.0, run.hp - 5.0)", rows), []);
  assert.match(red("func f():\n\trun.hp = run.hp - 5.0", rows)[0], /down as harmless/);
});

test("the time is the shortest the name is ever set to", () => {
  assert.equal(
    secondsOf("var warn_seconds := 1.0\nfunc f():\n\twarn_seconds = 0.7", "warn_seconds"),
    0.7,
  );
  assert.equal(secondsOf('const A := [{"warn": 1.5}, {"warn": 1.1}]', "warn"), 1.1);
  assert.equal(secondsOf("const A := B + 0.5\nconst B := 0.4", "A"), 0.9);
  for (const [key, row] of Object.entries(BALL_HARM)) assert.ok(row.by, key);
});
