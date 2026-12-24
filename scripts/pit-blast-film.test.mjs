import assert from "node:assert/strict";
import { test } from "node:test";
import { readFilm } from "./pit-blast-film.mjs";

test("the table and the seconds of the pictures come out of the engine's log", () => {
  const film = readFilm("Godot\n| take ride  \nnoise | no\n| 1.00 rail\nSTILLS 1.50 2.75\n");
  assert.deepEqual(film.table, ["take ride", "1.00 rail"]);
  assert.deepEqual(film.stills, [1.5, 2.75]);
});

test("a film that stopped early has no pictures", () => {
  assert.deepEqual(readFilm("| take ride\nSCRIPT ERROR").stills, []);
});
