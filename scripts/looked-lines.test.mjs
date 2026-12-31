import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import test from "node:test";
import { rangeCommits } from "./lib/git.mjs";
import { isLook, judgeLooks, lineFor } from "./looked-lines.mjs";
import { bareCode } from "./prove-check.mjs";

const game = "sketches/core-loop/";
const glow = `${game}assets/shaders/glow.gdshader`;
const lamp = `${game}src/presentation/lamp.gd`;
const change = (file, old = "a = 1", now = "a = 2") => ({ file, status: "M", old, now });
const commit = (text, ...files) => ({ text, files });
const judge = (files, ...commits) => judgeLooks(files, commits, bareCode);
const seen = "fix: glow\n\nLooked: fresh reviewer, before, during and after the flash";

test("a changed look without a line is red, with a line it is a claim, printed as one", () => {
  const without = judge([change(glow)], commit("fix: glow", glow));
  assert.equal(without.ok, false);
  assert.match(without.says[0], /glow\.gdshader.*no commit message says who looked/);
  assert.match(without.says[0], /never a name or a machine, and nothing of the story/);
  const claimed = judge([change(glow)], commit(seen, glow));
  assert.equal(claimed.ok, true);
  assert.match(claimed.says[0], /^says it was looked at: glow\.gdshader: fresh reviewer/);
});

test("a look that changes after the line needs a new one", () => {
  const later = commit("fix: glow again", glow);
  assert.equal(judge([change(glow)], later, commit(seen, glow)).ok, false);
  const named = "a\n\nLooked: author, glow.gdshader at the first and last picture";
  assert.equal(judge([change(glow)], later, commit(named, "docs/a.md")).ok, false);
  assert.equal(judge([change(glow)], commit(named, "docs/a.md"), later).ok, true);
});

test("a line speaks for its own commit, and for a file or folder it names", () => {
  const files = [change(glow), change(lamp)];
  const other = commit("feat: lamp", lamp);
  assert.equal(judge(files, commit(seen, glow), other).ok, false);
  const folder = (name) => commit(`a\n\nLooked: author, ${name} from the front, whole loop`, glow);
  assert.equal(judge(files, folder("src/presentation"), other).ok, true);
  assert.equal(judge(files, folder("src/present"), other).ok, false);
  assert.equal(lineFor(lamp, [other]), null);
});

test("nobody could look: it passes, and stays on the list of what no eye has checked", () => {
  const out = judge([change(glow)], commit("a\n\nNot-looked: this machine cannot draw", glow));
  assert.deepEqual([out.ok, out.notSeen], [true, 1]);
  assert.match(out.says[0], /^not checked by eye: glow\.gdshader/);
});

test("a line that does not say who and what counts for nothing", () => {
  for (const line of ["Looked: yes", "Looked: fresh reviewer", "Looked:", "Not-looked: no"])
    assert.equal(judge([change(glow)], commit(`a\n\n${line}`, glow)).ok, false, line);
});

test("comments and sentences are no look, sound is none, a baked map is one", () => {
  assert.equal(judge([change(lamp, "a = 1 # old", "a = 1 # new")], commit("a", lamp)).ok, true);
  assert.equal(judge([change("docs/a.md")], commit("a", "docs/a.md")).ok, true);
  const looks = [
    "assets/park/park_1.res",
    "assets/models/pilot.glb",
    "src/ui/card.gd",
    "src/boss/a.gdshader",
    "assets/fonts/Kalam-Regular.ttf",
    "assets/models/pilot.glb.import",
    "project.godot",
    "main.tscn",
  ];
  for (const file of looks) assert.equal(isLook(game + file), true, file);
  const none = ["src/presentation/sfx_bank.gd", "src/core/clock.gd", "tests/lamp_test.gd"];
  for (const file of [...none, "assets/sfx/hit.wav", "assets/sfx/hit.wav.import"])
    assert.equal(isLook(game + file), false, file);
});

test("code outside the drawing folders counts when a line that sets a colour changes", () => {
  const palette = `${game}src/core/palette.gd`;
  const red = change(palette, 'const RED := Color("f00")', 'const RED := Color("f30")');
  assert.equal(judge([red], commit("a", palette)).ok, false);
  const other = change(
    palette,
    'const RED := Color("f00")\nvar a = 1',
    'const RED := Color("f00")',
  );
  assert.equal(judge([other], commit("a", palette)).ok, true);
});

test("nothing to see: it says why, passes, and does not join the unchecked", () => {
  const out = judge([change(lamp)], commit("a\n\nNot-looked: nothing to see, only a type", lamp));
  assert.deepEqual([out.ok, out.notSeen], [true, 0]);
  assert.match(out.says[0], /^says there is nothing to see: lamp\.gd/);
  const bare = judge([change(lamp)], commit("a\n\nNot-looked: nothing to see", lamp));
  assert.equal(bare.notSeen, 1);
});

test("a look changed by hand while joining two branches needs a line after the join", () => {
  const cwd = mkdtempSync(path.join(tmpdir(), "looked-"));
  const git = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd,
      stdio: ["ignore", "pipe", "ignore"],
    });
  const save = (glowText, message, file = "glow") => {
    writeFileSync(path.join(cwd, file), glowText);
    git("add", ".");
    git("commit", "-qm", message);
  };
  try {
    git("init", "-qb", "trunk");
    save("one\n", "start");
    git("switch", "-qc", "mine");
    save("two\n", "mine\n\nLooked: author, glow before and after");
    git("switch", "-q", "trunk");
    save("three\n", "theirs");
    git("switch", "-q", "mine");
    assert.throws(() => git("merge", "-q", "trunk"));
    save("four\n", "join");
    assert.equal(lineFor("glow", rangeCommits("trunk", { cwd, merges: true })), null);
    assert.notEqual(lineFor("glow", rangeCommits("trunk", { cwd })), null);
    save("x", "note\n\nLooked: author, glow before and after", "note");
    assert.notEqual(lineFor("glow", rangeCommits("trunk", { cwd, merges: true })), null);
    git("switch", "-q", "trunk");
    save("y", "elsewhere", "other");
    git("switch", "-q", "mine");
    git("merge", "-q", "trunk");
    assert.notEqual(lineFor("glow", rangeCommits("trunk", { cwd, merges: true })), null);
  } finally {
    rmSync(cwd, { recursive: true });
  }
});
