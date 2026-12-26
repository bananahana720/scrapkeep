import assert from "node:assert/strict";
import test from "node:test";
import { isSignalRed, lintSignalRed, redsIn } from "./signal-red.mjs";

const rgb = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);

test("the danger red and its neighbours are told from orange, rust and pink", () => {
  for (const hex of ["ff3420", "ff5a3c", "fd613e", "e6101e"])
    assert.ok(isSignalRed(...rgb(hex)), hex);
  for (const hex of ["ff8654", "ffb55f", "7a2a1a", "d98c80", "32789e", "ff30a0"])
    assert.ok(!isSignalRed(...rgb(hex)), hex);
  assert.equal(
    redsIn('Color(1.0, 0.2, 0.13, 0.5), Color8(255, 52, 32), Color("#FF3420")').length,
    3,
  );
});

const domains = `const DOMAINS := {
	"player": {
		"extends": [],
		"dirs": ["res://src/combat/actives/"],
		"files": ["res://src/presentation/player_fx.gd"],
	},
}`;

const files = {
  "src/core/colour_meanings.gd": domains,
  "src/combat/actives/saw.gd": 'const HOT := Color("ff3420")\n',
  "src/presentation/player_fx.gd": "var a := Color(1.0, 0.6, 0.1)\n# was Color(1.0, 0.1, 0.1)\n",
  "src/presentation/looks.gd":
    'const L := {1: {"fog": Color("32789e"), "sun": Color("ffb55f")},\n\t2: {"fog": Color("32789e"), "fill": Palette.HAZARD}}\n',
  "src/combat/enemy.gd": 'const WARNING := Color("ff3420")\n',
};

test("a player effect or an arena light in danger red is found, a warning is not", () => {
  const found = lintSignalRed(Object.keys(files), (rel) => files[rel]);
  assert.deepEqual(
    found.map(({ rel, line }) => `${rel}:${line}`),
    ["src/combat/actives/saw.gd:1", "src/presentation/looks.gd:2"],
  );
  assert.match(found[0].message, /a player effect.*stops seeing the warnings/);
});

test("an arena light is found by one key written in two ways", () => {
  const rel = "src/world/sky.gd";
  const text = 'const A := {"sky" : Color.RED, "deep": {"x": {}, "sky": 1}}\n';
  const read = (file) => (file === rel ? text : files[file]);
  const found = lintSignalRed(["src/core/colour_meanings.gd", rel], read);
  assert.deepEqual(
    found.map((item) => item.line),
    [1],
  );
});
