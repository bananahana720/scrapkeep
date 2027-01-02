import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";
import { parseGlb } from "./model-check.mjs";

const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
const skip = !existsSync(sketch);
const KIT = "tools/blender/park/props/kit.py";
const SHADER = "assets/shaders/park_prop.gdshader";
const PROPS = "assets/models/park/props";
const read = (rel) => readFileSync(path.join(sketch, rel), "utf8");
const FIX =
  'name the material: of("<stuff>", colour) in the prop\'s recipe and build it again, or for a Tripo model run tools/tripo/name_stuff.py on it';

function kitTable(text) {
  const body = text.match(/^STUFFS = \{\n([\s\S]*?)^\}/m)?.[1].replace(/#.*/g, "") ?? "";
  return {
    steps: Number(text.match(/^STUFF_STEPS = (\d+)/m)?.[1]),
    codes: Object.fromEntries([...body.matchAll(/"(\w+)": *(\d+)/g)].map((m) => [m[1], +m[2]])),
  };
}

const bare = (code) => code.replace(/\/\/.*|\/\*[\s\S]*?\*\/|^\s*#.*/gm, "");

function shaderTable(text) {
  const code = bare(text);
  return {
    steps: Number(code.match(/\bconst float STUFF_STEPS = ([\d.]+);/)?.[1]),
    codes: Object.fromEntries(
      [...code.matchAll(/\bconst int (\w+) = (\d+);/g)].map((m) => [m[1].toLowerCase(), +m[2]]),
    ),
  };
}

function modelFault({ doc, bin }, { codes, steps }) {
  const stuffAt = new Map();
  for (const code of Object.values(codes)) {
    const exact = (code / steps) * 65535;
    for (const raw of [Math.floor(exact), Math.ceil(exact)]) stuffAt.set(raw, code);
  }
  const place = (index) => {
    const acc = doc.accessors[index];
    const view = doc.bufferViews[acc.bufferView];
    return { ...acc, at: (view.byteOffset ?? 0) + (acc.byteOffset ?? 0), stride: view.byteStride };
  };
  const faces = (doc.meshes ?? []).flatMap((mesh) => mesh.primitives);
  if (!faces.length) return "has no faces";
  for (const prim of faces) {
    if (prim.attributes.COLOR_0 === undefined) return "has no COLOR_0";
    const paint = place(prim.attributes.COLOR_0);
    if (paint.componentType !== 5123 || paint.type !== "VEC4" || !paint.normalized)
      return "has a COLOR_0 that is not 16-bit RGBA";
    const stuff = new Uint8Array(paint.count);
    for (let i = 0; i < paint.count; i++) {
      const raw = bin.readUInt16LE(paint.at + i * (paint.stride ?? 8) + 6);
      const code = stuffAt.get(raw);
      if (code === undefined)
        return `has a corner whose alpha is ${((raw / 65535) * steps).toFixed(2)}/${steps}, which is no material`;
      stuff[i] = code;
    }
    if ((prim.mode ?? 4) !== 4 || prim.indices === undefined) return "is not indexed triangles";
    const corners = place(prim.indices);
    const size = { 5121: 1, 5123: 2, 5125: 4 }[corners.componentType];
    const of = (i) => stuff[bin.readUIntLE(corners.at + i * size, size)];
    for (let i = 0; i < corners.count; i += 3)
      if (of(i) !== of(i + 1) || of(i) !== of(i + 2))
        return `has a face of two materials (codes ${of(i)}, ${of(i + 1)}, ${of(i + 2)})`;
  }
  return null;
}

// The near and middle model of a pictured prop wear a shader of their own, which does not read the alpha.
function picturedModels(manifests) {
  return new Set(
    manifests
      .flatMap((manifest) => Object.values(manifest.kinds))
      .flatMap((kind) => Object.values(kind.variants))
      .filter((variant) => variant.pictured === true)
      .flatMap((variant) => variant.lod.slice(0, 2)),
  );
}

function modelFaults(models, manifests, table) {
  const pictured = picturedModels(manifests);
  return models.flatMap(({ res, load }) => {
    const fault = pictured.has(res) ? null : modelFault(load(), table);
    return fault ? [`${res} ${fault}`] : [];
  });
}

// A colour may only be read to make a colour. Any other value made from it is a guess at what the face is.
function guesses(text) {
  const colours = new Set(["COLOR", "ALBEDO"]);
  const found = [];
  for (const part of bare(text)
    .replace(/\bCOLOR\.a\b/g, "")
    .split(/[;{}]/)) {
    const line = part.trim().replace(/\s+/g, " ");
    const [, type, name, value] = line.match(/^(?:(vec[34]) )?(\w+) [-+*/]?= (.*)$/) ?? [];
    const reads = (value ?? line).match(/\w+(?:\.\w+)?/g) ?? [];
    if (!reads.some((word) => colours.has(word.split(".")[0]))) continue;
    if (type) colours.add(name);
    else if (!colours.has(name)) found.push(line);
  }
  return found;
}

test("every face of every park prop names its material", { skip }, () => {
  const table = kitTable(read(KIT));
  assert.ok(Object.keys(table.codes).length > 0, `no STUFFS in ${KIT}`);
  const files = walkFiles(path.join(sketch, PROPS));
  const manifests = files
    .filter(({ rel }) => path.basename(rel) === "manifest.json")
    .map(({ full }) => JSON.parse(readFileSync(full, "utf8")));
  const models = files
    .filter(({ rel }) => rel.endsWith(".glb"))
    .map(({ rel, full }) => ({
      res: `res://${PROPS}/${rel}`,
      load: () => parseGlb(readFileSync(full)),
    }));
  assert.ok(models.length > 0, `no models in ${PROPS}`);
  const faults = modelFaults(models, manifests, table);
  const shown = faults.slice(0, 20).join("\n");
  assert.equal(faults.length, 0, `${faults.length} of ${models.length} models: ${FIX}\n${shown}`);
});

test("the kit and the shader hold the same material codes", { skip }, () => {
  const kit = kitTable(read(KIT));
  const codes = Object.values(kit.codes);
  assert.ok(codes.length > 0, `no STUFFS in ${KIT}`);
  assert.equal(new Set(codes).size, codes.length, `two STUFFS in ${KIT} share a code`);
  assert.ok(
    codes.every((code) => code > 0 && code < kit.steps),
    `a code in ${KIT} is not between 0 and ${kit.steps}: those two mean unnamed`,
  );
  assert.deepEqual(shaderTable(read(SHADER)), kit, `${SHADER} and ${KIT} differ`);
});

test("the shader takes the material from the alpha and never from the colour", { skip }, () => {
  const code = read(SHADER);
  const found = guesses(code);
  assert.equal(found.length, 0, `${SHADER} works out from the colour:\n${found.join("\n")}`);
  assert.ok(
    /\bstuff = int\(round\(COLOR\.a \* STUFF_STEPS\)\);/.test(bare(code)),
    `${SHADER} does not read stuff from COLOR.a`,
  );
});

test("a planted fault turns each rule red", () => {
  const table = { steps: 16, codes: { stone: 1, wood: 3 } };
  const model = (...codes) => {
    const bin = Buffer.alloc(codes.length * 10);
    codes.forEach((code, i) => {
      bin.writeUInt16LE(Math.round((code / 16) * 65535), i * 8 + 6);
      bin.writeUInt16LE(i, codes.length * 8 + i * 2);
    });
    const [colour, index] = [
      { bufferView: 0, componentType: 5123, type: "VEC4", normalized: true, count: codes.length },
      { bufferView: 1, componentType: 5123, type: "SCALAR", count: codes.length },
    ];
    return {
      bin,
      doc: {
        meshes: [{ primitives: [{ attributes: { COLOR_0: 0 }, indices: 1 }] }],
        accessors: [colour, index],
        bufferViews: [{}, { byteOffset: codes.length * 8 }],
      },
    };
  };
  assert.equal(modelFault(model(1, 1, 1, 3, 3, 3), table), null);
  assert.match(modelFault(model(1, 1, 1, 16, 16, 16), table), /16\.00\/16, which is no material/);
  assert.match(modelFault(model(2, 2, 2), table), /no material/);
  assert.match(modelFault(model(3.01, 3.01, 3.01), table), /no material/);
  assert.match(modelFault(model(3, 3, 3, 1, 1, 3), table), /two materials \(codes 1, 1, 3\)/);
  const unpainted = model(1, 1, 1);
  unpainted.doc.meshes[0].primitives[0].attributes = {};
  assert.match(modelFault(unpainted, table), /no COLOR_0/);

  const lod = ["res://a.glb", "res://a_lod1.glb", "res://a_lod2.glb"];
  const red = (flag, ...bareModels) =>
    modelFaults(
      lod.map((res, i) => ({
        res,
        load: () => model(...Array(3).fill(bareModels.includes(i) ? 16 : 1)),
      })),
      [{ kinds: { crate: { variants: { a: { lod, ...flag } } } } }],
      table,
    ).map((fault) => fault.split(" ")[0]);
  assert.deepEqual(red({ pictured: true }, 0, 1), []);
  assert.deepEqual(red({ pictured: true }, 2), [lod[2]]);
  assert.deepEqual(red({}, 0), [lod[0]]);

  const kit = 'STUFFS = {\n    "stone": 1,  # "salt": 9\n    "wood": 3,\n}\nSTUFF_STEPS = 16\n';
  const shader =
    "const float STUFF_STEPS = 16.0;\nconst int STONE = 1;\nconst int WOOD = 3;\n// const int TAR = 7;\n";
  assert.deepEqual(kitTable(kit), table);
  assert.deepEqual(shaderTable(shader), table);
  for (const [from, to] of [
    ["WOOD = 3", "WOOD = 2"],
    ["WOOD", "TIMBER"],
    ["const int WOOD = 3;", ""],
    ["16.0", "15.0"],
  ])
    assert.notDeepEqual(shaderTable(shader.replace(from, to)), table, `${from} -> ${to}`);

  const honest =
    "stuff = int(round(COLOR.a * STUFF_STEPS)); vec3 col = COLOR.rgb * base; if (stuff == WOOD) { col = mix(col, vec3(dot(col, GREY)), 0.5); } ALBEDO = col;";
  assert.deepEqual(guesses(honest), []);
  for (const guess of [
    "stuff = stuff_of(COLOR.rgb);",
    "vec3 c = sqrt(COLOR.rgb); float iron = 1.0 - smoothstep(0.1, 0.2, c.r);",
    "if (col.r > col.b) { metal = 0.25; }",
    "rough += 0.1 * col.g;",
  ])
    assert.equal(guesses(`${honest} ${guess}`).length, 1, guess);
});
