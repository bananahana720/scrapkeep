import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { inflateSync } from "node:zlib";
import { REPO_ROOT } from "./lib/cli.mjs";

const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
const skip = !existsSync(sketch);
const read = (res) => readFileSync(path.join(sketch, res.replace("res://", "")));
const MAPS = ["fields", "slopes"].map((name) => `res://assets/textures/wear/wear_${name}.png`);

function shaderWithIncludes(res, seen = new Set()) {
  if (seen.has(res)) return "";
  seen.add(res);
  const code = read(res)
    .toString()
    .replace(/(?<!:)\/\/.*|\/\*[\s\S]*?\*\//g, "");
  const included = [...code.matchAll(/^\s*#include\s+"([^"]+)"/gm)];
  return code + included.map((m) => shaderWithIncludes(m[1], seen)).join("");
}

function pixels(png) {
  const chunks = [];
  for (let at = 8; at < png.length; at += 12 + png.readUInt32BE(at))
    if (png.toString("latin1", at + 4, at + 8) === "IDAT")
      chunks.push(png.subarray(at + 8, at + 8 + png.readUInt32BE(at)));
  const [width, height] = [png.readUInt32BE(16), png.readUInt32BE(20)];
  assert.deepEqual([...png.subarray(24, 29)], [8, 6, 0, 0, 0], "an 8-bit RGBA PNG, not interlaced");
  const raw = inflateSync(Buffer.concat(chunks));
  const stride = width * 4;
  const data = new Uint8Array(stride * height);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    for (let x = 0; x < stride; x++) {
      const i = y * stride + x;
      const a = x >= 4 ? data[i - 4] : 0;
      const b = y ? data[i - stride] : 0;
      const c = x >= 4 && y ? data[i - stride - 4] : 0;
      const p = a + b - c;
      const [pa, pb, pc] = [Math.abs(p - a), Math.abs(p - b), Math.abs(p - c)];
      const paeth = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      data[i] = raw[y * (stride + 1) + 1 + x] + [0, a, b, (a + b) >> 1, paeth][filter];
    }
  }
  return { width, height, data };
}

test(
  "park props take their grain from the maps, not from noise worked out per pixel",
  { skip },
  () => {
    const props = read("res://src/presentation/park_props.gd").toString();
    const name = props.match(/mat\.shader = (\w+)/)[1];
    const res = props.match(new RegExp(`const ${name} := preload\\("([^"]+)"\\)`))[1];
    const code = shaderWithIncludes(res);
    const noise = code.match(
      /\w*(?:noise|fbm|hash|voronoi|worley)\w*(?=\s*\()|fract\s*\(\s*sin\b/gi,
    );
    assert.deepEqual([...new Set(noise)], [], `noise per pixel in ${res}`);
    assert.match(code, /texture\w*\(\s*wear_fields\b/, `${res} reads the shared maps`);
  },
);

test("the wear maps stay small, tile at their edges and average one half", { skip }, () => {
  for (const res of MAPS) {
    const { width, height, data } = pixels(read(res));
    assert.ok(width <= 512 && height <= 512, `${res} is ${width} x ${height}, over 512`);
    for (const [channel, letter] of [..."RGBA"].entries()) {
      const at = (x, y) => data[(y * width + x) * 4 + channel] / 255;
      let sum = 0;
      for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) sum += at(x, y);
      const mean = sum / (width * height);
      assert.ok(Math.abs(mean - 0.5) < 0.005, `${res} ${letter} averages ${mean.toFixed(4)}`);
      for (const [edge, size, across, pixel] of [
        ["left and right", width, height, (i, j) => at(i, j)],
        ["top and bottom", height, width, (i, j) => at(j, i)],
      ]) {
        const steps = Array.from({ length: size }, (_, i) => {
          let step = 0;
          for (let j = 0; j < across; j++) step += Math.abs(pixel((i + 1) % size, j) - pixel(i, j));
          return step / across;
        });
        const seam = steps.pop();
        const most = Math.max(...steps);
        assert.ok(
          seam <= most * 1.25,
          `${res} ${letter} seam ${edge}: step ${seam.toFixed(3)}, inside at most ${most.toFixed(3)}`,
        );
      }
    }
  }
});

test("the wear maps reach the game unharmed and with mipmaps", { skip }, () => {
  for (const res of MAPS) {
    const settings = read(`${res}.import`).toString();
    for (const line of [
      "mipmaps/generate=true",
      "compress/mode=0",
      "process/fix_alpha_border=false",
    ])
      assert.ok(settings.split("\n").includes(line), `${res} needs ${line}: alpha holds data too`);
  }
});
