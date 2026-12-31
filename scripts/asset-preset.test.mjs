import assert from "node:assert/strict";
import { test } from "node:test";
import { preset, withPreset } from "./asset-preset.mjs";

const godotDefault = [
  'importer="texture"',
  "compress/mode=0",
  "compress/high_quality=false",
  "compress/normal_map=0",
  "mipmaps/generate=false",
  "process/size_limit=0",
  "detect_3d/compress_to=1",
  "",
].join("\n");

test("a colour picture becomes BPTC with smaller steps, and nothing else changes", () => {
  const out = withPreset(godotDefault, "w1_brick_albedo.png");
  assert.match(out, /^compress\/mode=2$/m);
  assert.match(out, /^compress\/high_quality=true$/m);
  assert.match(out, /^compress\/normal_map=2$/m);
  assert.match(out, /^mipmaps\/generate=true$/m);
  assert.match(out, /^process\/size_limit=0$/m);
});

test("a bump map takes the format that packs in no time", () => {
  for (const file of ["cannon_gear_n.webp", "w1_timber_normal.png"]) {
    assert.equal(preset(file)["compress/high_quality"], "false");
    assert.equal(preset(file)["compress/normal_map"], "1");
  }
  assert.equal(preset("iron.png")["compress/normal_map"], "2");
});

test("a sidecar that is no texture is refused", () => {
  assert.throws(() => withPreset('importer="scene"\n', "a.glb"), /has no compress\/mode/);
});
