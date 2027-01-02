import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";

const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
const skip = !existsSync(sketch);
const read = (file) => readFileSync(path.join(sketch, file), "utf8");
const shader = (file) => read(file).replace(/(?<!:)\/\/.*|\/\*[\s\S]*?\*\//g, "");
const has = (text, pattern, message) => assert.ok(pattern.test(text), message);
const WALLS = ["cliff_rock", "dam_concrete", "poured_concrete", "spillway_wall", "weir_apron"];

function number(file, name) {
  const found = shader(file).match(new RegExp(`const float ${name} = ([\\d.]+);`));
  assert.ok(found, `${file} has no ${name}`);
  return Number(found[1]);
}

function eyeWay(code) {
  for (const call of code.matchAll(
    /\bworld_(rock|concrete)\(((?:[^()]|\((?:[^()]|\([^()]*\))*\))*)\)/g,
  )) {
    const args = call[2].split(/,(?![^(]*\))/).map((arg) => arg.trim());
    const eye = args[call[1] === "rock" ? 5 : 2];
    if (eye && eye !== "vec3(0.0)") return eye;
  }
}

test("only the five walls draw depth, never in a shadow, and all shade it", { skip }, () => {
  const found = [];
  for (const root of ["assets", "src"])
    for (const name of readdirSync(path.join(sketch, root), { recursive: true })) {
      if (!name.endsWith(".gdshader")) continue;
      const code = shader(path.join(root, name));
      const eye = eyeWay(code);
      if (!eye) continue;
      const wall = path.basename(name, ".gdshader");
      found.push(wall);
      has(
        eye,
        /^IN_SHADOW_PASS \? vec3\(0\.0\) : \w+ - CAMERA_POSITION_WORLD$/,
        `${wall} must ask for no depth in the shadow pass`,
      );
      const shade = code.lastIndexOf("depth_shade(");
      assert.ok(
        shade > 0,
        `${wall} draws depth but never calls depth_shade, so its hollows stay lit`,
      );
      assert.ok(
        !/\bAO(_LIGHT_AFFECT)?\s*=/.test(code.slice(shade)),
        `${wall} sets AO after depth_shade and loses the shade`,
      );
      if (/\bworld_rock\(/.test(code))
        has(
          code,
          /^#define ROCK_DEPTH$[\s\S]*world_surface\.gdshaderinc/m,
          `${wall} must define ROCK_DEPTH before it includes the rock`,
        );
    }
  assert.deepEqual(
    found.sort(),
    WALLS,
    "walls with drawn depth; ground that balls roll on gets none",
  );
});

test("depth stays near the true face, fades out, and leaves flat ground alone", { skip }, () => {
  const allowed = Number(
    readFileSync(path.join(REPO_ROOT, "docs", "DESIGN.md"), "utf8").match(
      /at most ([\d.]+) m from its drawing/,
    )[1],
  );
  const concrete = "assets/shaders/world_concrete.gdshaderinc";
  const rock = "assets/shaders/rock_depth.gdshaderinc";
  const depth = "assets/shaders/surface_depth.gdshaderinc";
  for (const [file, name] of [
    [rock, "ROCK_DEEP"],
    [concrete, "CONCRETE_DEEP"],
  ]) {
    const deep = number(file, name);
    assert.ok(
      deep > 0 && deep <= allowed,
      `${name} is ${deep} m; a drawing may leave its solid by ${allowed} m`,
    );
    assert.ok(shader(file).includes(`return min(below, ${name});`), `${file} must stop at ${name}`);
  }
  const skin = Number(read("tests/cliff_skin_test.gd").match(/^const ALLOWED_M := ([\d.]+)/m)[1]);
  const cliff = shader("assets/park/cliff_rock.gdshader");
  const moved = Number(cliff.match(/^#define DEPTH_MOVED ([\d.]+)/m)?.[1] ?? 1);
  const off = skin + number(rock, "ROCK_DEEP") * moved;
  assert.ok(
    off <= allowed,
    `a cliff can be drawn ${off.toFixed(2)} m from its solid: ${skin} m by its bake, the rest by its depth`,
  );
  assert.ok(
    number(depth, "DEPTH_GONE_M") > number(depth, "DEPTH_FULL_M"),
    "depth must be gone farther out than it is full",
  );
  has(
    shader(concrete),
    /share = depth_share\(eye\) \* depth_upright\(facet\.y\)/,
    "concrete a ball can roll on gets no depth",
  );
  has(
    shader(rock),
    /share = depth_share\(eye\) \* depth_upright\(facet\.y\)/,
    "rock a ball can roll on gets no depth",
  );
});

test("depth is off on low and outside a park, and on for high", { skip }, () => {
  const presets = read("src/presentation/graphics_preset.gd");
  const levels = [...presets.matchAll(/"surface_depth": ([\d.]+)/g)].map((m) => Number(m[1]));
  const low = presets.match(/"low": \{[^}]*"surface_depth": ([\d.]+)/);
  assert.equal(Number(low?.[1]), 0, "the low preset must draw no depth");
  assert.ok(
    levels.length === 2 && levels[0] > 0 && levels[0] <= 1,
    "the high preset must draw depth, at most in full",
  );
  has(
    read("project.godot"),
    /^surface_depth=\{\s*"type": "vec4",\s*"value": Vector4\(0, 0, 0, 0\)/m,
    "depth must be off until the game sets it",
  );
  const steps = read("project.godot").match(
    /^surface_depth_steps=\{\s*"type": "vec2",\s*"value": Vector2\(([\d.]+), ([\d.]+)\)/m,
  );
  assert.ok(
    steps && Number(steps[1]) <= 12 && Number(steps[2]) <= 3,
    "more than 12 steps into the wall and 3 to the sun cost time and showed nothing more",
  );
  const [running, leaving] = read("src/presentation/presentation.gd").split("func _exit_tree(");
  has(
    running,
    /global_shader_parameter_set\(&"surface_depth", relief\)/,
    "the game must hand sun and depth to the shaders",
  );
  has(
    running,
    /steps := GraphicsPreset\.relief_steps\(get_viewport\(\)\)[\s\S]*global_shader_parameter_set\(&"surface_depth_steps", steps\)/,
    "the game must hand the steps for its picture's size to the shaders",
  );
  has(
    leaving,
    /global_shader_parameter_set\(&"surface_depth", Vector4\.ZERO\)/,
    "depth must be reset when the game leaves",
  );
});

test("each texture of a look into rock or concrete takes one sample", { skip }, () => {
  const rock = shader("assets/shaders/rock_depth.gdshaderinc");
  assert.ok(
    !/\btextureGrad\(|\bworld_(stone|cut|plane)\(/.test(rock),
    "a look with gradients takes up to four samples, and a wall takes up to twenty looks: use textureLod",
  );
  const concrete = shader("assets/shaders/world_concrete.gdshaderinc");
  const looks = concrete.slice(
    concrete.indexOf("float depth_below("),
    concrete.indexOf("return min(below, CONCRETE_DEEP)"),
  );
  assert.ok(
    looks.includes("textureLod(") && !looks.includes("textureGrad("),
    "a look into concrete with gradients takes up to four samples: use textureLod",
  );
  has(
    shader("assets/shaders/surface_depth.gdshaderinc"),
    /count = ceil\(surface_depth_steps\.x \* \(deep < 0\.1 \? 0\.5 : DEPTH_MOVED\) \* share/,
    "a surface that moves less, or fades out, must take fewer steps",
  );
});

test(
  "the run before the picture does not work out the stone; only the flat slab under sand still pays twice",
  { skip },
  () => {
    const light = shader("assets/shaders/stone_light.gdshaderinc");
    has(
      light,
      /normalize\(NORMAL \+ stone_lean/,
      "light() must keep the dents and cracks that decals put into NORMAL",
    );
    has(light, /ROUGHNESS \+ stone_rougher/, "light() must keep the roughness that decals leave");
    for (const wall of [...WALLS, "crag_rock", "canal_lining"].filter(
      (name) => name !== "weir_apron",
    )) {
      const code = shader(`assets/park/${wall}.gdshader`);
      has(code, /stone_light\.gdshaderinc/, `${wall} must light its stone in light()`);
      has(
        code,
        /\bNORMAL = [\s\S]*\bstone_face = NORMAL;[\s\S]*\bstone_lean = [^;]* - NORMAL;[\s\S]*\bstone_rougher = [^;]* - ROUGHNESS;/,
        `${wall} must hand its stone to light()`,
      );
      for (const [, name, value] of code.matchAll(/\b(NORMAL|ROUGHNESS) = ([^;]*);/g)) {
        assert.ok(
          !/\b(rock|stone|s)\.normal\b|\b(rock|stone)\.roughness\b|^roughness$/.test(value),
          `${wall} gives ${name} what the stone's scans say, so the card works out the stone twice`,
        );
        if (/\bs\.roughness\b/.test(value))
          has(
            code,
            /s\.roughness = STONE_PLAIN_ROUGH;[\s\S]*s\.along = [^;]*world/,
            `${wall} gives ROUGHNESS what the stone's scans say`,
          );
      }
    }
  },
);

test("the ground of a park gives the run before the picture its plain face", { skip }, () => {
  const ground = shader("src/world/park/park_terrain.gd");
  has(
    ground,
    /banks\.code \+ GROUND_RELIEF \+ GROUND_ONCE/,
    "the drawn ground must end with GROUND_ONCE, or the card works its paint out twice",
  );
  has(ground, /_paint_of\(banks\), paint, GROUND_ONCE\]/, "loose ground must end with GROUND_ONCE");
  for (const paint of ["pit_strata", "highdraft_ground", "flume_canyon"])
    has(
      shader(`assets/park/${paint}.gdshaderinc`),
      /#define GROUND_MIRROR\(/,
      `standing water in ${paint} must tell its own roughness, or it no longer mirrors the sky`,
    );
});
