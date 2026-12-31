import assert from "node:assert/strict";
import test from "node:test";
import { lintPlaceBus } from "./place-bus.mjs";

const found = (rel, text) => lintPlaceBus([rel], () => text).map((item) => item.line);

test("a place's sound on plain SFX is found in every way it was written", () => {
  for (const line of [
    '\tchime.bus = "SFX"',
    '\t_sound.bus = &"SFX"',
    '\tvoice.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"',
    '\treturn FoleyAudio.spatial_player("Hum", hum, "SFX", 0.0, 1.0, 2.0)',
  ])
    assert.deepEqual(found("src/world/a.gd", `func f():\n${line}\n`), [2], line);
  assert.deepEqual(
    found("src/world/a.gd", 'const ROOM := "SFX"\nfunc f():\n\tp.bus = ROOM\n'),
    [3],
  );
  assert.deepEqual(
    found("src/world/a.gd", 'static func sfx_bus() -> String:\n\treturn "SFX"\n'),
    [2],
  );
});

test("a lane, a warning's fallback, a comparison and a named exception pass", () => {
  for (const line of [
    "\tp.bus = FoleyAudio.sfx_bus()",
    '\tp.bus = "SfxWarn" if AudioServer.get_bus_index("SfxWarn") >= 0 else "SFX"',
    '\tif p.bus == "SFX":',
    '\t# p.bus = "SFX"',
  ])
    assert.deepEqual(found("src/world/a.gd", `func f():\n${line}\n`), [], line);
  const air = 'func f():\n\t_air.bus = "SFX"\n\t_hum.bus = "SFX"\n';
  assert.deepEqual(found("src/presentation/great_show.gd", air), [3]);
});
