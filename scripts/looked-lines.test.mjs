import assert from "node:assert/strict";
import test from "node:test";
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
  ];
  for (const file of looks) assert.equal(isLook(game + file), true, file);
  const none = ["src/presentation/sfx_bank.gd", "src/core/clock.gd", "tests/lamp_test.gd"];
  for (const file of [...none, "assets/sfx/hit.wav"])
    assert.equal(isLook(game + file), false, file);
});
