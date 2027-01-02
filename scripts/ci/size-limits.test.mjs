import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { check, grown, isMeasured, measure, measureGd } from "./size-limits.mjs";

const lines = (count) => "\tx += 1\n".repeat(count);
const branches = (count) => "\tif x:\n\t\tx += 1\n".repeat(count);
const gd = (name, body) => `func ${name}(x: int) -> void:\n${body}`;
const GAME = "sketches/core-loop/src/a.gd";
const SCRIPT = "scripts/a.mjs";

test("a GDScript function counts its code lines and its decision paths, each arm of a match too", () => {
  const text = `var y := 1

static func one(x: int) -> int:
	# if this were code
	var said := "if and or"  # or while

	match x:
		1, 2:
			return 1
		3 when x > y and y > 0:
			return 2
		_:
			return 3
	return 4


class Inner:
	func two(x: int) -> void:
		if x > 1 or x < 0:
			pass
		elif x == 1:
			pass
`;
  assert.deepEqual(measureGd(text), [
    { name: "one", lines: 10, paths: 4 },
    { name: "two", lines: 5, paths: 4 },
  ]);
});

test("text in quotes over several lines adds no branch and hides none after it", () => {
  const text = 'func a(x: int) -> void:\n\tvar s := """\nif x and y:\n"""\n\tif x:\n\t\tpass\n';
  assert.equal(measureGd(text)[0].paths, 2);
});

test("a signature over several lines does not end the function", () => {
  const text = `func a(\n\tx: int,\n) -> void:\n${branches(3)}func b() -> void:\n\tpass\n`;
  assert.deepEqual(measureGd(text), [
    { name: "a", lines: 9, paths: 4 },
    { name: "b", lines: 2, paths: 1 },
  ]);
});

test("a new function over a limit is named, one at the limit is not", () => {
  const at = measure(new Map([[GAME, gd("fits", lines(79)) + gd("forks", branches(14))]]));
  assert.deepEqual(grown([], at), []);
  const over = measure(new Map([[GAME, gd("long", lines(80)) + gd("forks", branches(15))]]));
  assert.deepEqual(
    grown([], over).map(({ name, key, now }) => `${name} ${key} ${now}`),
    ["long lines 81", "forks paths 16"],
  );
});

const big = (count) => measure(new Map([[GAME, gd("big", lines(count))]]));

test("an old large function may stay, shrink or move, but not grow or come twice", () => {
  const moved = big(100).map((size) => ({ ...size, file: "sketches/core-loop/src/b.gd" }));
  assert.deepEqual(grown(big(100), big(100)), []);
  assert.deepEqual(grown(big(100), big(90)), []);
  assert.deepEqual(grown(big(100), moved), []);
  assert.equal(grown(big(100), big(101))[0].was, 101);
  assert.equal(grown(big(100), [...big(100), ...moved]).length, 1);
});

test("a function of the same name in another file excuses nothing", () => {
  const other = (count) => big(count).map((size) => ({ ...size, file: "scripts/b.mjs" }));
  assert.equal(grown([...big(70), ...other(300)], big(250)).length, 1);
  assert.equal(grown([...big(70), ...other(119)], [...big(110), ...other(60)]).length, 1);
  assert.equal(grown(other(100), [...big(100), ...other(60)]).length, 1);
});

test("a script is measured the same way, and an arrow function goes by the name it is given", () => {
  const body = "  if (x) x += 1;\n".repeat(15);
  const text = `export function plain(x) {\n${body}}\nconst arrow = (x) => {\n${body}};\n`;
  assert.deepEqual(
    grown([], measure(new Map([[SCRIPT, text]]))).map(({ name, now }) => `${name} ${now}`),
    ["plain 16", "arrow 16"],
  );
  assert.throws(() => measure(new Map([[SCRIPT, "function ("]])), /could not read/);
});

test("tests, fixtures and the bought-in plugins are not measured", () => {
  for (const file of [GAME, SCRIPT, "sketches/core-loop/tools/film.gd"])
    assert.ok(isMeasured(file));
  for (const file of [
    "scripts/a.test.mjs",
    "scripts/gate/fixtures/a.mjs",
    "sketches/core-loop/tests/a_test.gd",
    "sketches/core-loop/addons/p/a.gd",
  ])
    assert.ok(!isMeasured(file), file);
});

function inHistory(play) {
  const cwd = mkdtempSync(path.join(os.tmpdir(), "size-limits-test-"));
  const env = { ...process.env };
  for (const key of Object.keys(env)) if (key.startsWith("GIT_")) delete env[key];
  const git = (when, ...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd,
      encoding: "utf8",
      env: { ...env, GIT_COMMITTER_DATE: when, GIT_AUTHOR_DATE: when },
    }).trim();
  const commit = (when, body, file = GAME) => {
    mkdirSync(path.dirname(path.join(cwd, file)), { recursive: true });
    writeFileSync(path.join(cwd, file), body);
    git(when, "add", "-A");
    git(when, "commit", "-qm", "x");
    return git(when, "rev-parse", "HEAD");
  };
  try {
    git("2026-01-01T00:00:00Z", "init", "-q");
    play({ cwd, git, commit });
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
}

test("old work goes in as it is, also when a new commit touches its file", () =>
  inHistory(({ cwd, git, commit }) => {
    const base = commit("2026-01-01T00:00:00Z", gd("a", lines(3)));
    commit("2026-01-02T00:00:00Z", gd("a", lines(90)));
    assert.equal(check(base, { cwd, since: "2026-01-03T00:00:00Z" }).length, 0);
    commit("2026-01-04T00:00:00Z", gd("a", lines(90)) + gd("b", lines(2)));
    assert.equal(check(base, { cwd, since: "2026-01-03T00:00:00Z" }).length, 0);
    commit("2026-01-05T00:00:00Z", gd("a", lines(91)));
    assert.equal(check(base, { cwd, since: "2026-01-03T00:00:00Z" })[0].now, 92);
    const late = "2026-01-06T00:00:00Z";
    const old = "2026-01-02T00:00:00Z";
    const spaced = (first, last) =>
      gd("a", `${lines(first)}\tx -= 1\n${lines(90)}\ty -= 1\n${lines(last)}`);
    git(late, "checkout", "-q", "--detach", base);
    const start = commit(old, spaced(1, 1));
    const one = commit(old, spaced(6, 1));
    git(late, "checkout", "-q", "--detach", start);
    commit(old, spaced(1, 8));
    git(late, "merge", "-q", "--no-edit", one);
    assert.equal(check(start, { cwd, since: "2026-01-03T00:00:00Z" }).length, 0);
    assert.ok(check(start, { cwd, since: "2026-01-01T00:00:00Z" }).length > 0);
  }));

// quirk: the middle has lines that no side touches, so git joins the two sides by itself.
const sized = (file, first, last) => {
  const line = file === GAME ? "\tx += 1\n" : "  x += 1;\n";
  const body = `${line.repeat(first)}${line.replace("1", "2").repeat(60)}${line.repeat(last)}`;
  return file === GAME ? gd("a", body) : `export function a(x) {\n${body}}\n`;
};
const NEW = "2027-01-06T00:00:00Z";
const over = (base, cwd) => check(base, { cwd, since: "2027-01-03T00:00:00Z" }).length;

for (const file of [GAME, SCRIPT])
  test(`a join of two sides that are each fine is fine, and what somebody adds to it is not: ${file}`, () =>
    inHistory(({ cwd, git, commit }) => {
      const start = commit(NEW, sized(file, 5, 5), file);
      const one = commit(NEW, sized(file, 12, 5), file);
      git(NEW, "checkout", "-q", "--detach", start);
      const two = commit(NEW, sized(file, 5, 12), file);
      git(NEW, "merge", "-q", "--no-edit", one);
      assert.ok(git(NEW, "show", `HEAD:${file}`).split("\n").length > 82);
      assert.equal(over(start, cwd), 0);
      commit(NEW, sized(file, 12, 13), file);
      assert.equal(over(start, cwd), 1, "a later commit");
      git(NEW, "checkout", "-q", "--detach", two);
      git(NEW, "merge", "-q", "--no-commit", one);
      commit(NEW, sized(file, 12, 42), file);
      assert.equal(git(NEW, "rev-list", "--count", "--merges", `${start}..HEAD`), "1");
      assert.equal(over(start, cwd), 1, "in the join itself");
    }));

test("a side that went over the limit answers for it, also when the trunk holds a larger one", () =>
  inHistory(({ cwd, git, commit }) => {
    const start = commit(NEW, sized(GAME, 5, 5));
    const trunk = commit(NEW, sized(GAME, 24, 5));
    git(NEW, "checkout", "-q", "--detach", start);
    commit(NEW, sized(GAME, 5, 22));
    git(NEW, "merge", "-q", "--no-edit", trunk);
    assert.equal(over(trunk, cwd), 1);
  }));

test("a copy, and a join that undoes or adds to what its sides did, are new work", () => {
  const long = (count) => gd("a", "\tx += 1\n".repeat(count));
  const COPY = GAME.replace("a.gd", "b.gd");
  inHistory(({ cwd, commit }) => {
    const start = commit(NEW, long(99));
    mkdirSync(path.dirname(path.join(cwd, COPY)), { recursive: true });
    writeFileSync(path.join(cwd, COPY), long(99));
    commit(NEW, long(99).replace("x += 1", "x += 2"));
    assert.equal(over(start, cwd), 1, "copied into a second file");
  });
  const joinOf = (fork, one, two, join, ...how) =>
    inHistory(({ cwd, git, commit }) => {
      const start = commit(NEW, fork);
      const trunk = commit(NEW, one);
      git(NEW, "checkout", "-q", "--detach", start);
      commit(NEW, two);
      git(NEW, "merge", "-q", "--no-commit", ...how, trunk);
      commit(NEW, join);
      assert.equal(over(trunk, cwd), 1, `${how} ${join.length}`);
    });
  joinOf(sized(GAME, 20, 20), sized(GAME, 0, 20), sized(GAME, 20, 0), sized(GAME, 20, 20));
  joinOf(sized(GAME, 5, 5), sized(GAME, 15, 5), `${sized(GAME, 15, 5)}\n`, sized(GAME, 25, 5));
  const kept = `${sized(GAME, 20, 10)}\n`;
  joinOf(sized(GAME, 20, 10), sized(GAME, 0, 10), kept, kept, "-s", "ours");
});

test("in a shallow clone the check loads nothing and says what is missing, unless it is told that it may", () =>
  inHistory(({ cwd, git, commit }) => {
    const start = commit(NEW, sized(GAME, 5, 5));
    const one = commit(NEW, sized(GAME, 12, 5));
    git(NEW, "checkout", "-q", "--detach", start);
    commit(NEW, sized(GAME, 5, 12));
    git(NEW, "merge", "-q", "--no-edit", one);
    git(NEW, "branch", "joined");
    for (const depth of [1, 2]) {
      const near = path.join(cwd, `near-${depth}`);
      git(NEW, "clone", "-q", `--depth=${depth}`, "--branch=joined", `file://${cwd}`, near);
      git(NEW, "-C", near, "fetch", "-q", "--depth=1", "origin", start);
      const isShallow = () => git(NEW, "-C", near, "rev-parse", "--is-shallow-repository");
      assert.throws(() => over(start, near), /shallow[^]*Nothing was loaded/);
      assert.equal(isShallow(), "true");
      assert.equal(
        check(start, { cwd: near, since: "2027-01-03T00:00:00Z", mayFetch: true }).length,
        0,
      );
      assert.equal(isShallow(), "false");
    }
  }));
