import assert from "node:assert/strict";
import test from "node:test";
import { lintColourKeeps, meaningOf } from "./colour-keeps.mjs";

const rgb = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);
const found = (files) =>
  lintColourKeeps(Object.keys(files), (rel) => files[rel]).map(
    (item) => `${item.rule} ${item.rel}:${item.line}`,
  );

test("the goal's amber is told from cream, copper, orange and scrap yellow", () => {
  for (const hex of ["e5a044", "ff9d2e", "e9aa48"]) assert.equal(meaningOf(...rgb(hex)), "amber");
  for (const hex of ["ff3420", "ff5434"]) assert.equal(meaningOf(...rgb(hex)), "red");
  for (const hex of ["f7f1e3", "ffe5b0", "b77843", "ff7a29", "28f6db", "d9b44a"])
    assert.equal(meaningOf(...rgb(hex)), "", hex);
});

test("a new amber or red is found by name, by row, by hex, by numbers and in a shader", () => {
  assert.deepEqual(
    found({
      "src/world/crate.gd": [
        "var a := Palette.AMBER",
        '\t"slot": "HAZARD",',
        'var b := Color("e6a146")',
        "var c := Color(1.0, 0.2, 0.13)",
        'var d := Meanings.of("danger")',
        "# was Palette.AMBER",
        "var e := Palette.LEDGER_CREAM",
      ].join("\n"),
      "assets/shaders/glow.gdshader":
        "uniform vec3 lit = vec3(1.0, 0.62, 0.26);\nvec3 x = vec3(1.0, 0.0, 0.0);",
    }),
    [
      "L76a src/world/crate.gd:1",
      "L76r src/world/crate.gd:2",
      "L76a src/world/crate.gd:3",
      "L76r src/world/crate.gd:4",
      "L76r src/world/crate.gd:5",
      "L76a assets/shaders/glow.gdshader:1",
    ],
  );
});

test("attack code may be red but not amber, through any number of bases", () => {
  assert.deepEqual(
    found({
      "src/combat/enemy.gd": "var a := Palette.HAZARD",
      "src/combat/brute.gd": 'extends "res://src/combat/enemy.gd"\nvar a := Palette.HAZARD',
      "src/combat/big_brute.gd":
        'extends "res://src/combat/brute.gd"\nvar a := Palette.HAZARD\nvar b := Palette.AMBER',
      "src/core/event_kinds.gd":
        '\t"E1": {"allegiance": "hostile", "color": Palette.HAZARD},\n\t"cup": {"color": Palette.HAZARD},',
    }),
    ["L76a src/combat/big_brute.gd:3", "L76r src/core/event_kinds.gd:2"],
  );
});

test("a comment that says what it warns of or points at is enough, an empty or a wrong one is not", () => {
  assert.deepEqual(
    found({
      "src/world/sign.gd": [
        "var a := Palette.AMBER # goal: the lamp over the way out",
        "# danger: the pipe bursts where this ring fills",
        "var b := Palette.HAZARD",
        "var c := Palette.HAZARD",
        "var d := Palette.AMBER # goal: yes",
        "var e := Palette.HAZARD # goal: the lamp over the way out",
      ].join("\n"),
    }),
    ["L76r src/world/sign.gd:4", "L76a src/world/sign.gd:5", "L76r src/world/sign.gd:6"],
  );
});
