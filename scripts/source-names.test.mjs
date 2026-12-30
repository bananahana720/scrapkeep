import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  checkSourceNames,
  hiddenByUniform,
  lintNames,
  shaderNames,
  sketchSources,
  stagedBlobs,
  twiceDeclared,
} from "./source-names.mjs";

const SKETCH = "sketches/core-loop";

function withGitRepo(initialFiles, run) {
  const root = mkdtempSync(path.join(os.tmpdir(), "source-names-"));
  const env = { ...process.env };
  for (const key of Object.keys(env)) if (key.startsWith("GIT_")) delete env[key];
  const git = (...args) => {
    const ran = spawnSync("git", args, { cwd: root, env, encoding: "utf8" });
    assert.equal(ran.status, 0, ran.stderr);
    return ran.stdout;
  };
  const writeRaw = (files) => {
    for (const [rel, body] of Object.entries(files)) {
      const at = path.join(root, rel);
      mkdirSync(path.dirname(at), { recursive: true });
      writeFileSync(at, body, "utf8");
    }
  };
  const stage = (files) => {
    writeRaw(files);
    git("add", "--", ...Object.keys(files));
  };
  try {
    git("init", "-q");
    if (Object.keys(initialFiles).length > 0) {
      stage(initialFiles);
      git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init");
    }
    return run({ root, git, writeRaw, stage });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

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

test("L41 finds a local variable of an include that the shader also has as a uniform", () => {
  assert.deepEqual(found("uniform float chop : hint_range(0.0, 1.5) = 0.35;"), [
    { file: "res://body.gdshaderinc", line: 8, name: "chop", shader: "res://pool.gdshader" },
  ]);
});

test("L41 finds global and instance uniforms", () => {
  for (const kind of ["global uniform", "instance uniform"])
    assert.deepEqual(
      found(`${kind} vec3 chop;`).map((item) => item.line),
      [8],
    );
});

test("L41 passes other names, arguments, struct members and comments", () => {
  assert.deepEqual(
    found("uniform float choppy;\nuniform float cover;\nuniform vec2 at;\n// uniform float chop;"),
    [],
  );
  assert.deepEqual(shaderNames(include).uniforms, ["foam_map"]);
});

test("L40b finds a second declaration and leaves inner classes alone", () => {
  const twice =
    "func a() -> void:\n\tpass\nclass B:\n\tfunc a() -> void:\n\t\tpass\nstatic func a() -> void:\n\tpass\n";
  assert.deepEqual(twiceDeclared(twice), [{ line: 6, name: "a", first: 1 }]);
  assert.deepEqual(
    lintNames(["src/x.gd"], () => twice).map((item) => [item.rule, item.rel, item.line]),
    [["L40b", "src/x.gd", 6]],
  );
});

test("L40b finds a name declared twice whatever it names, as two merged branches leave it", () => {
  const names = (text) => twiceDeclared(text).map(({ line, name }) => `${name} ${line}`);
  assert.deepEqual(names('var landed_attack := ""\nvar hp := 1\nvar landed_attack := ""\n'), [
    "landed_attack 3",
  ]);
  assert.deepEqual(names("signal hit\n@onready var hit := 1\n"), ["hit 2"]);
  assert.deepEqual(names("const A := 1\n@export_range(0, 1) var A := 2\nenum A { X }\n"), [
    "A 2",
    "A 3",
  ]);
  assert.deepEqual(names("var a := 1\nfunc f():\n\tvar a := 2\n# var a\nenum { a1 }\n"), []);
});

test("L40b looks past a bracket in a long string of an annotation", () => {
  const text = '@export_custom(0, """a)b""") var x := 1\nvar x := 2\n';
  assert.deepEqual(twiceDeclared(text), [{ line: 2, name: "x", first: 1 }]);
});

test("--staged fast path returns empty without walking sketch or reading baseline", () => {
  withGitRepo({ [`${SKETCH}/src/base.gd`]: "var ok := 1\n" }, ({ root, stage }) => {
    const failWalk = () => {
      throw new Error("sketchSources must not run when no sketch source is staged");
    };
    assert.deepEqual(checkSourceNames({ root, staged: true, walk: failWalk }), {
      findings: [],
      rels: [],
    });
    stage({
      "README.md": "# docs\n",
      [`${SKETCH}/assets/data.json`]: '{"ok": true}\n',
    });
    assert.deepEqual(checkSourceNames({ root, staged: true, walk: failWalk }), {
      findings: [],
      rels: [],
    });
  });
});

test("--staged checks multiple staged .gd files via batched blobs without walking sketch", () => {
  withGitRepo({ [`${SKETCH}/src/init.gd`]: "var init := 1\n" }, ({ root, stage, writeRaw }) => {
    const failWalk = () => {
      throw new Error("sketchSources must not run when only .gd files are staged");
    };
    stage({
      [`${SKETCH}/src/clean_a.gd`]: "var alpha := 1\n",
      [`${SKETCH}/src/clean_no_nl.gd`]: "var beta := 2",
      [`${SKETCH}/src/clean_empty.gd`]: "",
      [`${SKETCH}/src/clean_utf8.gd`]: "# café ☃\nvar gamma := 3\n",
    });
    writeRaw({
      [`${SKETCH}/src/clean_a.gd`]: "var dup := 1\nvar dup := 2\n",
    });
    const clean = checkSourceNames({ root, staged: true, walk: failWalk });
    assert.deepEqual(clean.findings, []);
    assert.equal(clean.rels.length, 4);

    stage({
      [`${SKETCH}/src/broken.gd`]: "# résumé ⚙\nvar hit := 1\nvar ok := 2\nvar hit := 3",
    });
    writeRaw({
      [`${SKETCH}/src/broken.gd`]: "var fixed_only_in_worktree := 1\n",
    });
    const broken = checkSourceNames({ root, staged: true, walk: failWalk });
    assert.deepEqual(
      broken.findings.map(({ rule, rel, line }) => [rule, rel, line]),
      [["L40b", "src/broken.gd", 4]],
    );
    assert.equal(broken.rels.length, 5);
  });
});

test("stagedBlobs preserves exact bytes and throws on missing staged specs", () => {
  withGitRepo({ [`${SKETCH}/src/init.gd`]: "var a := 1\n" }, ({ root, stage }) => {
    const withNl = "var a := 1\nvar b := 2\n";
    const noNl = "var no_trailing_nl := 3";
    const empty = "";
    const utf8 = "# naïve — 🎲\nvar u := 4\n";
    stage({
      [`${SKETCH}/src/with_nl.gd`]: withNl,
      [`${SKETCH}/src/no_nl.gd`]: noNl,
      [`${SKETCH}/src/empty.gd`]: empty,
      [`${SKETCH}/src/utf8.gd`]: utf8,
    });
    assert.deepEqual(stagedBlobs(root, []), new Map());
    const specs = [
      `:${SKETCH}/src/with_nl.gd`,
      `:${SKETCH}/src/no_nl.gd`,
      `:${SKETCH}/src/empty.gd`,
      `:${SKETCH}/src/utf8.gd`,
    ];
    const got = stagedBlobs(root, specs);
    assert.equal(got.get(specs[0]), withNl);
    assert.equal(got.get(specs[1]), noNl);
    assert.equal(got.get(specs[2]), empty);
    assert.equal(got.get(specs[3]), utf8);

    assert.throws(
      () => stagedBlobs(root, [specs[0], `:${SKETCH}/src/missing.gd`]),
      /missing staged blob/,
    );
  });
});

test("--staged walks sketchSources when a shader or shader include is staged", () => {
  const assetInclude = `vec3 face() {\n\tvec3 chop = vec3(0.0);\n\treturn chop;\n}\n`;
  const assetShader = (uniformLine) =>
    `shader_type spatial;\n#include "res://assets/body.gdshaderinc"\n${uniformLine}\nvoid fragment() { ALBEDO = face(); }\n`;

  withGitRepo(
    {
      [`${SKETCH}/assets/body.gdshaderinc`]: assetInclude,
      [`${SKETCH}/assets/pool.gdshader`]: assetShader("uniform float safe_val;"),
      "scripts/sketch-lint.baseline.json": JSON.stringify({ L41: {} }),
    },
    ({ root, stage }) => {
      let walkCalls = 0;
      const spyWalk = (dir) => {
        walkCalls += 1;
        return sketchSources(dir);
      };

      stage({ [`${SKETCH}/assets/pool.gdshader`]: assetShader("uniform float chop;") });
      const fromShader = checkSourceNames({ root, staged: true, walk: spyWalk });
      assert.equal(walkCalls, 1);
      assert.deepEqual(
        fromShader.findings.map(({ rule, rel, line }) => [rule, rel, line]),
        [["L41", "assets/body.gdshaderinc", 2]],
      );
    },
  );

  withGitRepo(
    {
      [`${SKETCH}/assets/body.gdshaderinc`]: `vec3 face() {\n\tvec3 calm = vec3(0.0);\n\treturn calm;\n}\n`,
      [`${SKETCH}/assets/pool.gdshader`]: assetShader("uniform float chop;"),
      "scripts/sketch-lint.baseline.json": JSON.stringify({ L41: {} }),
    },
    ({ root, stage }) => {
      let walkCalls = 0;
      const spyWalk = (dir) => {
        walkCalls += 1;
        return sketchSources(dir);
      };

      stage({ [`${SKETCH}/assets/body.gdshaderinc`]: assetInclude });
      const fromInclude = checkSourceNames({ root, staged: true, walk: spyWalk });
      assert.equal(walkCalls, 1);
      assert.deepEqual(
        fromInclude.findings.map(({ rule, rel, line }) => [rule, rel, line]),
        [["L41", "assets/body.gdshaderinc", 2]],
      );
    },
  );
});

test("L41 baseline suppresses baselined counts, reports excess or new files, and leaves L40b alone", () => {
  const oneHitInclude = `vec3 face() {\n\tvec3 chop = vec3(0.0);\n\treturn chop;\n}\n`;
  const twoHitInclude = `vec3 face() {\n\tvec3 chop = vec3(0.0);\n\tfloat tide = 1.0;\n\treturn chop + tide;\n}\n`;
  const poolShader = (inc) =>
    `shader_type spatial;\n#include "res://${inc}"\nuniform float chop;\nuniform float tide;\nvoid fragment() { ALBEDO = face(); }\n`;

  withGitRepo(
    {
      [`${SKETCH}/assets/base.gdshaderinc`]: oneHitInclude,
      [`${SKETCH}/assets/base.gdshader`]: poolShader("assets/base.gdshaderinc"),
      [`${SKETCH}/assets/other.gdshaderinc`]: oneHitInclude,
      [`${SKETCH}/assets/other.gdshader`]: poolShader("assets/other.gdshaderinc"),
      "scripts/sketch-lint.baseline.json": JSON.stringify({
        L41: { [`${SKETCH}/assets/base.gdshaderinc`]: 1 },
      }),
    },
    ({ root, stage }) => {
      stage({
        [`${SKETCH}/assets/base.gdshader`]: poolShader("assets/base.gdshaderinc") + "\n",
      });
      const onlyOther = checkSourceNames({ root, staged: true });
      assert.deepEqual(
        onlyOther.findings.map(({ rule, rel, line }) => [rule, rel, line]),
        [["L41", "assets/other.gdshaderinc", 2]],
      );

      stage({
        [`${SKETCH}/assets/other.gdshaderinc`]: `vec3 face() {\n\treturn vec3(0.0);\n}\n`,
      });
      const baselinedOnly = checkSourceNames({ root, staged: true });
      assert.deepEqual(baselinedOnly.findings, []);

      stage({
        [`${SKETCH}/src/dup.gd`]: "var x := 1\nvar x := 2\n",
      });
      const withL40 = checkSourceNames({ root, staged: true });
      assert.deepEqual(
        withL40.findings.map(({ rule, rel, line }) => [rule, rel, line]),
        [["L40b", "src/dup.gd", 2]],
      );

      stage({
        [`${SKETCH}/assets/base.gdshaderinc`]: twoHitInclude,
      });
      const exceeded = checkSourceNames({ root, staged: true });
      assert.deepEqual(
        exceeded.findings.map(({ rule, rel, line }) => [rule, rel, line]),
        [
          ["L40b", "src/dup.gd", 2],
          ["L41", "assets/base.gdshaderinc", 2],
          ["L41", "assets/base.gdshaderinc", 3],
        ],
      );
    },
  );
});
