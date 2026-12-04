import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { diffTokenStreams, lexGd, lexJsLike, parseTokenDiffArgs } from "./token-diff.mjs";
import { git as runGit } from "./lib/git.mjs";

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const scriptPath = path.join(repoRoot, "scripts", "token-diff.mjs");

function git(cwd, ...args) {
  return runGit(["-c", "user.name=Test", "-c", "user.email=test@example.invalid", ...args], {
    cwd,
  });
}

test("lexGd strips comments, keeps # smoke: (column 0 of lines 1-5) and # lint: pragmas, and emits INDENT/DEDENT/NEWLINE", () => {
  const a = [
    "# smoke: solo  timeout=60s",
    "# regular header comment",
    "func f(x):",
    "\t# body comment",
    '\tvar s := r"raw" + &\'name\' + ^"Node/Path" + """multi',
    "line\"\"\" + '''single''' # lint:   route seed",
    "\treturn x",
    "",
  ].join("\n");

  const b = [
    "# smoke: solo timeout=60s",
    "func f(x):",
    '\tvar s := r"raw" + &\'name\' + ^"Node/Path" + """multi',
    "line\"\"\" + '''single''' # lint: route seed",
    "\treturn x # trailing comment",
  ].join("\n");

  assert.equal(diffTokenStreams(lexGd(a), lexGd(b)).changed, false);

  const smokeBeyond5 = [
    "var a = 1",
    "var b = 2",
    "var c = 3",
    "var d = 4",
    "var e = 5",
    "# smoke: solo",
  ].join("\n");
  const smokeRemovedBeyond5 = [
    "var a = 1",
    "var b = 2",
    "var c = 3",
    "var d = 4",
    "var e = 5",
  ].join("\n");
  assert.equal(diffTokenStreams(lexGd(smokeBeyond5), lexGd(smokeRemovedBeyond5)).changed, false);

  for (const offColumn of ["var x := 1 # smoke: solo\n", "extends SceneTree\n\t# smoke: solo\n"])
    assert.equal(
      diffTokenStreams(lexGd(offColumn), lexGd(offColumn.replace(/\s*# smoke: solo/, ""))).changed,
      false,
      offColumn,
    );
  for (const atColumn0 of [
    "# smoke: solo\nvar a = 1\n",
    "var a = 1\nvar b = 2\nvar c = 3\nvar d = 4\n# smoke: solo\n",
  ])
    assert.equal(
      diffTokenStreams(lexGd(atColumn0), lexGd(atColumn0.replace("# smoke: solo\n", ""))).changed,
      true,
      atColumn0,
    );

  const missingPragma = b.replace("# lint: route seed", "");
  assert.equal(diffTokenStreams(lexGd(b), lexGd(missingPragma)).changed, true);

  const badIndent = b.replace("\treturn x", "return x");
  const indentDiff = diffTokenStreams(lexGd(b), lexGd(badIndent));
  assert.equal(indentDiff.changed, true);
});

test("parseTokenDiffArgs reads --base and --root and refuses a missing, empty or flag-shaped value", () => {
  for (const argv of [["--base"], ["--base", "--staged"], ["--base", ""]])
    assert.throws(() => parseTokenDiffArgs(argv), /^Error: --base requires a ref$/, argv.join(" "));
  for (const argv of [["--root"], ["--root", "-x"]])
    assert.throws(
      () => parseTokenDiffArgs(argv),
      /^Error: --root requires a directory$/,
      argv.join(" "),
    );
  assert.throws(() => parseTokenDiffArgs(["-x"]), /^Error: unknown argument: -x$/);
  assert.deepEqual(parseTokenDiffArgs(["--base", "main", "--root", "/tmp/x"]), {
    base: "main",
    staged: false,
    root: path.resolve("/tmp/x"),
  });
});

test("lexJsLike handles templates, regex vs division, and strips // and /* */, // lint: among them", () => {
  const a = [
    "// top comment",
    "/* block",
    "   comment */",
    "const x = `hello ${/* inner */ a / 2} world`;",
    "const re = /foo\\/bar[0-9]/gi;",
    "if (ok) /baz/.test(s); // lint:   keep this",
    "const div = (a + b) / 2;",
  ].join("\n");

  const b = [
    "const x = `hello ${a / 2} world`;",
    "const re = /foo\\/bar[0-9]/gi;",
    "if (ok) /baz/.test(s); // lint: keep this",
    "const div = (a + b) / 2;",
  ].join("\n");

  assert.equal(diffTokenStreams(lexJsLike(a), lexJsLike(b)).changed, false);

  const changedTemplate = b.replace("a / 2", "a / 3");
  const diff = diffTokenStreams(lexJsLike(b), lexJsLike(changedTemplate));
  assert.equal(diff.changed, true);
  assert.equal(diff.baseLine, 1);
  assert.equal(diff.headLine, 1);

  const removedLint = b.replace("// lint: keep this", "");
  assert.equal(diffTokenStreams(lexJsLike(b), lexJsLike(removedLint)).changed, false);
  assert.equal(
    lexJsLike(b).some((token) => token.kind === "PRAGMA"),
    false,
  );

  const shaderLint = "shader_type spatial;\nuniform float f; // lint: keep\n";
  const shaderBare = "shader_type spatial;\nuniform float f;\n";
  assert.equal(
    diffTokenStreams(
      lexJsLike(shaderLint, { allowRegex: false }),
      lexJsLike(shaderBare, { allowRegex: false }),
    ).changed,
    false,
  );

  const shaderA =
    "shader_type spatial;\n// comment\nvoid fragment() { ALBEDO = vec3(1.0) / 2.0; }\n";
  const shaderB = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(1.0) / 2.0; }\n";
  assert.equal(
    diffTokenStreams(
      lexJsLike(shaderA, { allowRegex: false }),
      lexJsLike(shaderB, { allowRegex: false }),
    ).changed,
    false,
  );
});

test("token-diff CLI exits 0 on comment-only edits, 1 with file:baseLine:headLine on code edits, and 2 on error", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "token-diff-cli-"));
  try {
    mkdirSync(path.join(tmp, "src"), { recursive: true });
    git(tmp, "init", "-q");
    writeFileSync(path.join(tmp, "src", "a.mjs"), "// header\nexport const v = 1;\n");
    writeFileSync(path.join(tmp, "src", "b.gd"), "# comment\nfunc run():\n\treturn 2\n");
    git(tmp, "add", ".");
    git(tmp, "commit", "-q", "-m", "base");

    writeFileSync(path.join(tmp, "src", "a.mjs"), "export const v = 1;\n");
    writeFileSync(path.join(tmp, "src", "b.gd"), "func run():\n\treturn 2\n");

    const clean = spawnSync(process.execPath, [scriptPath, "--root", tmp], { encoding: "utf8" });
    assert.equal(clean.status, 0, clean.stderr);

    writeFileSync(path.join(tmp, "src", "a.mjs"), "export const v = 2;\n");
    const dirty = spawnSync(process.execPath, [scriptPath, "--root", tmp], { encoding: "utf8" });
    assert.equal(dirty.status, 1);
    assert.match(dirty.stdout, /^src\/a\.mjs:2:1 /m);

    git(tmp, "add", "src/b.gd");
    const stagedClean = spawnSync(process.execPath, [scriptPath, "--root", tmp, "--staged"], {
      encoding: "utf8",
    });
    assert.equal(stagedClean.status, 0, stagedClean.stderr);

    git(tmp, "add", "src/a.mjs");
    const stagedDirty = spawnSync(process.execPath, [scriptPath, "--root", tmp, "--staged"], {
      encoding: "utf8",
    });
    assert.equal(stagedDirty.status, 1);
    assert.match(stagedDirty.stdout, /^src\/a\.mjs:2:1 /m);

    const errRun = spawnSync(process.execPath, [scriptPath, "--root", tmp, "nonexistent-ref"], {
      encoding: "utf8",
    });
    assert.equal(errRun.status, 2);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("token-diff CLI reads a shader include: a comment edit passes and a code edit fails", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "token-diff-include-"));
  try {
    mkdirSync(path.join(tmp, "src"), { recursive: true });
    git(tmp, "init", "-q");
    writeFileSync(
      path.join(tmp, "src", "mark.gdshaderinc"),
      "// header\nfloat mark() { return 1.0; }\n",
    );
    git(tmp, "add", ".");
    git(tmp, "commit", "-q", "-m", "base");

    writeFileSync(path.join(tmp, "src", "mark.gdshaderinc"), "float mark() { return 1.0; }\n");
    const clean = spawnSync(process.execPath, [scriptPath, "--root", tmp], { encoding: "utf8" });
    assert.equal(clean.status, 0, clean.stderr);

    writeFileSync(path.join(tmp, "src", "mark.gdshaderinc"), "float mark() { return 2.0; }\n");
    const dirty = spawnSync(process.execPath, [scriptPath, "--root", tmp], { encoding: "utf8" });
    assert.equal(dirty.status, 1, dirty.stdout + dirty.stderr);
    assert.match(dirty.stdout, /^src\/mark\.gdshaderinc:2:1 /m);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
