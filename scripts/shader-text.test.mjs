import assert from "node:assert/strict";
import test from "node:test";
import { lintShaderText, screenSlopes, unevenCorners, zeroDepths } from "./shader-text.mjs";

const patch = (corner) => `float patch_of(vec2 p) {
	vec2 cell = floor(p);
	float a = world_grain(cell);
	float b = world_grain(${corner});
	return mix(a, b, fract(p.x));
}`;

test("a corner read at cell + 1.0 is found, the two safe readings are not", () => {
  assert.deepEqual(unevenCorners(patch("cell + vec2(1.0, 0.0)")), [4]);
  assert.deepEqual(unevenCorners(patch("cell + 1.0")), [4]);
  assert.deepEqual(unevenCorners(patch("floor(cell + 1.5)")), []);
  assert.deepEqual(unevenCorners(patch("world_next(cell, vec2(1.0, 0.0))")), []);
  assert.deepEqual(unevenCorners(patch("p + 1.0")), []);
  assert.deepEqual(unevenCorners(`// world_grain(cell + 1.0)\n${patch("cell")}`), []);
});

const bend = (height, rest = "") => `void fragment() {
	vec3 dx = dFdx(VERTEX);
	float relief = ${height};
	${rest}
	NORMAL = normalize(NORMAL - normalize(dx) * dFdx(relief));
}`;

test("a normal bent by the screen slope of noise or a picture is found", () => {
  assert.deepEqual(screenSlopes(bend("world_noise(UV * 4.0)")), [5]);
  assert.deepEqual(screenSlopes(bend("texture(albedo, UV).r")), [5]);
  assert.deepEqual(
    screenSlopes(bend("lift", "float lift = hash(UV);\n\trelief = lift * 2.0;")),
    [6],
  );
});

test("slopes of positions, footprints and unlit values are left alone", () => {
  assert.deepEqual(screenSlopes(bend("world_at.y")), []);
  assert.deepEqual(screenSlopes(bend("float(textureSize(albedo, 0).x) * UV.x")), []);
  const unlit =
    "void fragment() {\n\tfloat n = hash(UV);\n\tALBEDO = vec3(fwidth(n), dFdx(n), n);\n}";
  assert.deepEqual(screenSlopes(unlit), []);
});

test("only shader files are read and each finding says what a player sees", () => {
  const read = () => patch("cell + 1.0");
  assert.deepEqual(lintShaderText(["a.gd"], read), []);
  const [found] = lintShaderText(["a.gdshaderinc"], read);
  assert.equal(found.rule, "L42");
  assert.match(found.message, /player sees/);
});

test("a literal zero as clip depth is found, in shader files and in script strings", () => {
  assert.deepEqual(zeroDepths("POSITION = vec4(seen.xy, 0.0, seen.w);\nPOSITION.z = 0.0;"), [1, 2]);
  const fine = [
    "POSITION = vec4(VERTEX.xy, 1.0, 1.0);",
    "POSITION = vec4(2.0, 2.0, 2.0, 1.0);",
    "POSITION = vec4(seen.xy, CLIP_SPACE_FAR * seen.w, seen.w);",
  ];
  assert.deepEqual(zeroDepths(fine.join("\n")), []);
  const [found] = lintShaderText(["a.gd"], () => 'const CODE := """\nPOSITION.z = 0.0;\n"""');
  assert.deepEqual([found.rule, found.line], ["L74", 2]);
});
