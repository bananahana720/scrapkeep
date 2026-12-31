import assert from "node:assert/strict";
import test from "node:test";
import { lookWith } from "./look-with.mjs";

const SKETCH = "sketches/core-loop";

test("every kind of change a player sees names the tool that shows it", () => {
  const tool = (file) => lookWith([`${SKETCH}/${file}`])[0]?.command ?? "";
  assert.match(tool("assets/models/pilot_kest_anim.glb"), /motion-check.*clip-look/);
  assert.match(tool("src/combat/hooker.gd"), /attack-film/);
  assert.match(tool("src/world/ramps.gd"), /robots/);
  assert.match(tool("src/ui/hud.gd"), /combat-visual-check/);
  assert.match(tool("src/presentation/barrow_show.gd"), /agent-play/);
});

test("files nobody sees ask for no look, and one tool is named once", () => {
  assert.deepEqual(
    lookWith(["README.md", `${SKETCH}/tests/a_test.gd`, `${SKETCH}/src/core/x.gd`]),
    [],
  );
  assert.equal(lookWith([`${SKETCH}/src/ui/a.gd`, `${SKETCH}/src/ui/b.gd`]).length, 1);
});
