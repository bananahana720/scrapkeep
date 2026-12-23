import assert from "node:assert/strict";
import test from "node:test";
import { judge, timeLimitSeconds } from "./shader-check.mjs";

const PATHS = ["res://a.gdshader", "res://b.gdshader", "res://c.gdshader"];
const drawn = (shader) => `shader_check: ${shader}\n`;

test("a run that draws every shader has nothing to report", () => {
  assert.deepEqual(judge(PATHS.map(drawn).join(""), PATHS, null), []);
});

test("shaders the time limit cut off are not called never drawn", () => {
  const lines = judge(drawn(PATHS[0]), PATHS, 138);
  assert.deepEqual(lines, [
    "res://b.gdshader: not reached, stopped by the time limit of 138 s",
    "res://c.gdshader: not reached, stopped by the time limit of 138 s",
  ]);
});

test("a shader the engine never drew on its own is still reported so", () => {
  assert.deepEqual(judge(drawn(PATHS[0]) + drawn(PATHS[2]), PATHS, null), [
    "res://b.gdshader: was never drawn",
  ]);
});

test("a refused shader keeps the card's line, also when the limit stops a later one", () => {
  const log = `ERROR: 7:12: 'x' : undeclared identifier\n   at: compile (servers/rendering/shader_rd.cpp:1)\n${drawn(PATHS[0])}`;
  const lines = judge(log, PATHS.slice(0, 2), 132);
  assert.equal(
    lines[0],
    "res://a.gdshader: ERROR: 7:12: 'x' : undeclared identifier",
  );
  assert.match(lines[1], /b\.gdshader: not reached, stopped by the time limit/);
});

test("the time limit grows with the number of shaders", () => {
  assert.equal(timeLimitSeconds(1), 126);
  assert.ok(timeLimitSeconds(216) > 1000);
});
