import assert from "node:assert/strict";
import test from "node:test";
import { lintColourKeeps, meaningOf } from "./colour-keeps.mjs";

const rgb = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);
const found = (files) =>
  lintColourKeeps(Object.keys(files), (rel) => files[rel]).map(
    (item) => `${item.rule} ${item.rel}:${item.line}`,
  );

test("the goal's amber is told from cream, copper, orange and scrap yellow", () => {
  for (const hex of ["e5a044", "ff9d2e", "e9aa48", "ffb000", "ffa500", "ffae38"])
    assert.equal(meaningOf(...rgb(hex)), "amber");
  for (const hex of ["ff3420", "ff5434"]) assert.equal(meaningOf(...rgb(hex)), "red");
  for (const hex of [
    "f7f1e3",
    "ffe5b0",
    "b77843",
    "ff7a29",
    "28f6db",
    "d9b44a",
    "c6a274",
    "ffc070",
  ])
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
      "L78a src/world/crate.gd:1",
      "L78r src/world/crate.gd:2",
      "L78a src/world/crate.gd:3",
      "L78r src/world/crate.gd:4",
      "L78r src/world/crate.gd:5",
      "L78a assets/shaders/glow.gdshader:1",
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
    ["L78a src/combat/big_brute.gd:3", "L78r src/core/event_kinds.gd:2"],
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
    ["L78r src/world/sign.gd:4", "L78a src/world/sign.gd:5", "L78r src/world/sign.gd:6"],
  );
});

test("the other ways to write a colour are seen, and what only looks like one is not", () => {
  assert.deepEqual(
    found({
      "src/ui/ui_tokens.gd": "const ACCENT := Palette.AMBER # goal: the name it goes by here",
      "src/ui/bar.gd": [
        "var a := UiTokens.ACCENT",
        "var b := Color(",
        "\t1.0, 0.2, 0.13)",
        "var c := Color.hex(0xff3420ff)",
        "var d := Color(2.0, 0.3, 0.2)",
        'var e := "[color=#e5a044]x[/color]"',
        "var f := Color('#e5a044')",
        "var g := Color.RED",
        "var k := Color.DARK_ORANGE",
        "var h := Color8(229, 160, 68)",
        "var worn := Color(0.88, 0.06, 0.0)",
        "var i := Color(1.0, 0.1, 0.0)",
        'var j := "#1" + str(Palette.AMBER)',
      ].join("\n"),
      "assets/shaders/a.gdshaderinc": "/* vec3(1.0, 0.2, 0.13) */ // vec3(1.0, 0.2, 0.13)",
      "src/dev/tool.gd": "var a := Palette.AMBER",
      "src/boss/claw.gd": "var a := Palette.HAZARD",
    }),
    [
      "L78a src/ui/bar.gd:1",
      "L78r src/ui/bar.gd:2",
      "L78r src/ui/bar.gd:4",
      "L78r src/ui/bar.gd:5",
      "L78a src/ui/bar.gd:6",
      "L78a src/ui/bar.gd:7",
      "L78r src/ui/bar.gd:8",
      "L78a src/ui/bar.gd:9",
      "L78a src/ui/bar.gd:10",
      "L78r src/ui/bar.gd:12",
      "L78a src/ui/bar.gd:13",
    ],
  );
});

test("a reason may run over several lines, but does not reach past other code", () => {
  const reason = "# Goal: the lamp over the way out,\n# lit once the toll is paid\n";
  assert.deepEqual(found({ "src/a.gd": `${reason}var a := Palette.AMBER` }), []);
  assert.deepEqual(found({ "src/a.gd": `${reason}var b := 1\nvar a := Palette.AMBER` }), [
    "L78a src/a.gd:4",
  ]);
});
