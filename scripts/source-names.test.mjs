import assert from "node:assert/strict";
import test from "node:test";
import { hiddenByUniform, lintNames, shaderNames, twiceDeclared } from "./source-names.mjs";

const include = `// The body of the water.
uniform sampler2D foam_map;
struct Run { float cover; vec2 at; };
float white(float rank, float cover) {
	return rank * cover;
}
vec3 face(Run w) {
	vec3 chop = vec3(w.at, 0.0);
	for (int i = 0; i < 3; i++) { chop += 0.1; }
	return chop;
}
`;
const shader = (uniforms) => `shader_type spatial;
#include "res://body.gdshaderinc"
${uniforms}
void fragment() { ALBEDO = face(Run(1.0, UV)); }
`;
const found = (uniforms) =>
  hiddenByUniform(
    new Map([
      ["res://body.gdshaderinc", include],
      ["res://pool.gdshader", shader(uniforms)],
    ]),
  );

test("L39 finds a local variable of an include that the shader also has as a uniform", () => {
  assert.deepEqual(found("uniform float chop : hint_range(0.0, 1.5) = 0.35;"), [
    { file: "res://body.gdshaderinc", line: 8, name: "chop", shader: "res://pool.gdshader" },
  ]);
});

test("L39 finds global and instance uniforms", () => {
  for (const kind of ["global uniform", "instance uniform"])
    assert.deepEqual(
      found(`${kind} vec3 chop;`).map((item) => item.line),
      [8],
    );
});

test("L39 passes other names, arguments, struct members and comments", () => {
  assert.deepEqual(
    found("uniform float choppy;\nuniform float cover;\nuniform vec2 at;\n// uniform float chop;"),
    [],
  );
  assert.deepEqual(shaderNames(include).uniforms, ["foam_map"]);
});

test("L40 finds a second declaration and leaves inner classes alone", () => {
  const twice =
    "func a() -> void:\n\tpass\nclass B:\n\tfunc a() -> void:\n\t\tpass\nstatic func a() -> void:\n\tpass\n";
  assert.deepEqual(twiceDeclared(twice), [{ line: 6, name: "a", first: 1 }]);
  assert.deepEqual(
    lintNames(["src/x.gd"], () => twice).map((item) => [item.rule, item.rel, item.line]),
    [["L40", "src/x.gd", 6]],
  );
});
