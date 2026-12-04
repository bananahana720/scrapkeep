import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { readComments } from "./lib/comment-lines.mjs";
import { collectFiles, namesOutside, parseArgs, run, stripComments } from "./strip-comments.mjs";

const SCRIPT = path.join(path.dirname(fileURLToPath(import.meta.url)), "strip-comments.mjs");

function strip(text, kind) {
  const judged = readComments(text, kind);
  assert.equal(judged.refused, null, judged.refused);
  return stripComments(text, judged.comments);
}

function withDir(body) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-strip-comments-"));
  try {
    return body(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function runIn(dir, argv) {
  const lines = [];
  const code = run(argv, { cwd: dir, log: (line) => lines.push(line) });
  return { code, lines };
}

test("other comments go; machine lines, quirk notes and hashes in strings stay byte for byte", () => {
  const source = [
    "extends SceneTree",
    "# smoke: solo",
    "",
    "# narration about the test",
    'const COLOUR := Color("#ff0000") # the red',
    "var x := 1\t# tabbed trailing",
    'var s := "# not a comment"',
    "# quirk: Godot 4.7.2 frees the light with its stage",
    "# and the next boss entry crashes.",
    "var seed := randi() # lint: session seed",
    "",
  ].join("\n");
  assert.equal(
    strip(source, ".gd"),
    [
      "extends SceneTree",
      "# smoke: solo",
      "",
      'const COLOUR := Color("#ff0000")',
      "var x := 1",
      'var s := "# not a comment"',
      "# quirk: Godot 4.7.2 frees the light with its stage",
      "# and the next boss entry crashes.",
      "var seed := randi() # lint: session seed",
      "",
    ].join("\n"),
  );
});

test("removed lines never leave more than two blank lines, nor more than the gaps they joined", () => {
  const twoBlanksEachSide = [
    "func a():",
    "\tpass",
    "",
    "",
    "# about b",
    "",
    "",
    "func b():",
    "\tpass",
    "",
  ];
  assert.equal(
    strip(twoBlanksEachSide.join("\n"), ".gd"),
    ["func a():", "\tpass", "", "", "func b():", "\tpass", ""].join("\n"),
  );
  const paragraph = ["\tx = 1", "", "\t# note", "", "\ty = 2", ""];
  assert.equal(strip(paragraph.join("\n"), ".gd"), ["\tx = 1", "", "\ty = 2", ""].join("\n"));
  const separated = ["a()", "", "# one", "", "", "# two", "", "b()", ""];
  assert.equal(strip(separated.join("\n"), ".gd"), ["a()", "", "", "b()", ""].join("\n"));
  const untouched = ["a()", "", "", "", "b() # tail", ""];
  assert.equal(strip(untouched.join("\n"), ".gd"), ["a()", "", "", "", "b()", ""].join("\n"));
});

test("a removed line never leaves a run of more than two blank lines, however long the runs it joined", () => {
  const threeBefore = ["a()", "", "", "", "# about b", "b()", ""];
  assert.equal(strip(threeBefore.join("\n"), ".gd"), ["a()", "", "", "b()", ""].join("\n"));
  const fourAfter = ["a()", "# about b", "", "", "", "", "b()", ""];
  assert.equal(strip(fourAfter.join("\n"), ".gd"), ["a()", "", "", "b()", ""].join("\n"));
  const js = ["a();", "", "", "", "// note", "", "", "", "b();", ""];
  assert.equal(strip(js.join("\n"), ".mjs"), ["a();", "", "", "b();", ""].join("\n"));
});

test("removed lines never leave a blank line first in a block, first in the file or last in it", () => {
  const block = ["func f():", "\t# why", "", "\tx = 1", ""];
  assert.equal(strip(block.join("\n"), ".gd"), ["func f():", "\tx = 1", ""].join("\n"));
  const jsBlock = ["function f() {", "  // why", "", "  return 1;", "}", ""];
  assert.equal(
    strip(jsBlock.join("\n"), ".mjs"),
    ["function f() {", "  return 1;", "}", ""].join("\n"),
  );
  const header = ["// a header", "// over two lines", "", 'import x from "y";', ""];
  assert.equal(strip(header.join("\n"), ".mjs"), ['import x from "y";', ""].join("\n"));
  const shebang = ["#!/usr/bin/env node", "", "// a header", "", 'import x from "y";', ""];
  assert.equal(
    strip(shebang.join("\n"), ".mjs"),
    ["#!/usr/bin/env node", "", 'import x from "y";', ""].join("\n"),
  );
  const tail = ["x()", "", "# trailing words", ""];
  assert.equal(strip(tail.join("\n"), ".gd"), "x()\n");
  assert.equal(strip("x() # tail", ".gd"), "x()");
  assert.equal(strip("# only a comment\n", ".gd"), "");
});

test("JavaScript block, inline and trailing comments go and the code around them stays", () => {
  const source = [
    "const a = f(/* why */ b, c); // tail",
    "/* a block",
    "   over lines */",
    "const d = `${e /* in */}`;",
    "const g = 1; /* trailing",
    "   block */",
    "const h = /\\/\\//.test(s); // regex with slashes",
    "",
  ].join("\n");
  assert.equal(
    strip(source, ".mjs"),
    [
      "const a = f(b, c);",
      "const d = `${e }`;",
      "const g = 1;",
      "const h = /\\/\\//.test(s);",
      "",
    ].join("\n"),
  );
});

test("a shader keeps its preprocessor lines and include strings", () => {
  const source = [
    "shader_type spatial;",
    '#include "res://assets/shaders/mark.gdshaderinc"',
    "// narration",
    "uniform float a = 1.0; // trailing",
    "",
  ].join("\n");
  assert.equal(
    strip(source, ".gdshader"),
    [
      "shader_type spatial;",
      '#include "res://assets/shaders/mark.gdshaderinc"',
      "uniform float a = 1.0;",
      "",
    ].join("\n"),
  );
});

test("the codemod is idempotent: a second run deletes nothing and leaves every byte", () => {
  withDir((dir) => {
    const file = path.join(dir, "a.gd");
    writeFileSync(
      file,
      "extends Node\n\n# narration\nvar x := 1 # tail\n\n\nfunc f():\n\t# why\n\tpass\n",
    );
    const first = runIn(dir, ["."]);
    assert.equal(first.code, 0);
    assert.deepEqual(first.lines, ["a.gd 3", "total .: deleted 3 in 1 of 1 files"]);
    const once = readFileSync(file, "utf8");
    assert.equal(once, "extends Node\n\nvar x := 1\n\n\nfunc f():\n\tpass\n");
    const second = runIn(dir, ["."]);
    assert.deepEqual(second.lines, ["total .: deleted 0 in 0 of 1 files"]);
    assert.equal(readFileSync(file, "utf8"), once);
  });
});

test("--dry-run and --candidates change nothing and report by file and by top folder", () => {
  withDir((dir) => {
    mkdirSync(path.join(dir, "src/deep"), { recursive: true });
    mkdirSync(path.join(dir, "tools"));
    const files = {
      "src/a.gd": "# Godot 4.7.2 frees the light\nvar x := 1 # plain\n",
      "src/deep/b.gdshader": "shader_type spatial;\n// the Vulkan renderer only\n",
      "tools/c.mjs": "// a header\nexport const c = 1; // on macOS\n",
    };
    for (const [rel, text] of Object.entries(files)) writeFileSync(path.join(dir, rel), text);
    const dry = runIn(dir, ["--dry-run", "src", "tools"]);
    assert.equal(dry.code, 0);
    assert.deepEqual(dry.lines, [
      "src/a.gd 2",
      "src/deep/b.gdshader 1",
      "total src: would delete 3 in 2 of 2 files",
      "tools/c.mjs 2",
      "total tools: would delete 2 in 1 of 1 files",
    ]);
    const candidates = runIn(dir, ["--candidates", "src", "tools"]);
    assert.deepEqual(candidates.lines, [
      "src/a.gd:1: # Godot 4.7.2 frees the light",
      "src/deep/b.gdshader:2: // the Vulkan renderer only",
      "total src: candidates 2 in 2 of 2 files",
      "tools/c.mjs:2: // on macOS",
      "total tools: candidates 1 in 1 of 1 files",
    ]);
    for (const [rel, text] of Object.entries(files))
      assert.equal(readFileSync(path.join(dir, rel), "utf8"), text);
  });
});

test("the outside-word list names engines, platforms and tools, and not game words", () => {
  const outside = [
    "Godot 4.7.2",
    "the engine",
    "the renderer",
    "Forward+ only",
    "a driver bug",
    "Vulkan",
    "Metal",
    "OpenGL",
    "GLES3",
    "Mesa",
    "X11",
    "Wayland",
    "the OS",
    "macOS",
    "Darwin",
    "Linux",
    "Windows",
    "on Arch",
    "headless",
    "not thread-safe",
    "the GPU",
    "per platform",
    "the exported build",
    "export template",
    "codesign",
    "ffmpeg",
    "MangoHud",
    "JXA",
    "Chromium",
  ];
  for (const words of outside) assert.equal(namesOutside(words), true, words);
  const ours = ["scrap metal", "the archway", "os.path", "a platformer", "a godotish name", "gpus"];
  for (const words of ours) assert.equal(namesOutside(words), false, words);
});

test("a refused file is listed, left untouched, and the run exits 1", () => {
  withDir((dir) => {
    const broken = 'var a := "open\n# narration\n';
    writeFileSync(path.join(dir, "broken.gd"), broken);
    writeFileSync(path.join(dir, "fine.gd"), "# narration\nvar b := 1\n");
    const result = runIn(dir, ["."]);
    assert.equal(result.code, 1);
    assert.deepEqual(result.lines, [
      "refused broken.gd: an unclosed string from line 1",
      "fine.gd 1",
      "total .: deleted 1 in 1 of 2 files",
      "1 files refused and left untouched",
    ]);
    assert.equal(readFileSync(path.join(dir, "broken.gd"), "utf8"), broken);
    assert.equal(readFileSync(path.join(dir, "fine.gd"), "utf8"), "var b := 1\n");
  });
});

test("a strip that would change code tokens, such as dropping a trailing smoke marker token-diff keeps, is refused", () => {
  withDir((dir) => {
    const source = "var x := 1 # smoke: solo\nextends SceneTree\n";
    const file = path.join(dir, "t.gd");
    writeFileSync(file, source);
    const result = runIn(dir, ["."]);
    assert.equal(result.code, 1);
    assert.deepEqual(result.lines, [
      "refused t.gd: stripping would change its code tokens",
      "total .: deleted 0 in 0 of 1 files",
      "1 files refused and left untouched",
    ]);
    assert.equal(readFileSync(file, "utf8"), source);
  });
});

test("a // lint: comment, which no tool reads, goes like any other", () => {
  withDir((dir) => {
    const file = path.join(dir, "pragma.mjs");
    writeFileSync(file, "// a header\nexport const a = 1; // lint: keep\n");
    const result = runIn(dir, ["."]);
    assert.equal(result.code, 0);
    assert.deepEqual(result.lines, ["pragma.mjs 2", "total .: deleted 2 in 1 of 1 files"]);
    assert.equal(readFileSync(file, "utf8"), "export const a = 1;\n");
  });
});

test("a # smoke: marker below line five, which the runner never reads, goes and wakes nothing", () => {
  withDir((dir) => {
    const lines = [
      "extends SceneTree",
      "",
      "# one",
      "# two",
      "# three",
      "# four",
      "# smoke: solo",
      "",
    ];
    const file = path.join(dir, "late_marker_test.gd");
    writeFileSync(file, lines.join("\n"));
    const result = runIn(dir, ["."]);
    assert.equal(result.code, 0);
    assert.deepEqual(result.lines, ["late_marker_test.gd 5", "total .: deleted 5 in 1 of 1 files"]);
    assert.equal(readFileSync(file, "utf8"), "extends SceneTree\n");
  });
});

test("the codemod skips addons/ and reads a shader include as a shader", () => {
  withDir((dir) => {
    mkdirSync(path.join(dir, "addons/kit"), { recursive: true });
    mkdirSync(path.join(dir, "src"));
    const addon = "# an addon's own note\nvar a := 1\n";
    writeFileSync(path.join(dir, "addons/kit/a.gd"), addon);
    writeFileSync(path.join(dir, "src/b.gd"), "# narration\nvar b := 1\n");
    writeFileSync(path.join(dir, "src/c.gdshaderinc"), "// narration\nfloat c() { return 1.0; }\n");
    const result = runIn(dir, ["."]);
    assert.equal(result.code, 0);
    assert.deepEqual(result.lines, [
      "src/b.gd 1",
      "src/c.gdshaderinc 1",
      "total .: deleted 2 in 2 of 2 files",
    ]);
    assert.equal(readFileSync(path.join(dir, "addons/kit/a.gd"), "utf8"), addon);
    assert.equal(
      readFileSync(path.join(dir, "src/c.gdshaderinc"), "utf8"),
      "float c() { return 1.0; }\n",
    );
    assert.throws(() => runIn(dir, ["addons"]), /addons holds no \.gd, .* file outside addons\//);
    assert.throws(() => runIn(dir, ["addons/kit/a.gd"]), /addons\/kit\/a\.gd is under addons\//);
    assert.equal(readFileSync(path.join(dir, "addons/kit/a.gd"), "utf8"), addon);
  });
});

test("a linked folder in a path is resolved, and a file two roots reach is read once", () => {
  withDir((dir) => {
    mkdirSync(path.join(dir, "real/sub"), { recursive: true });
    mkdirSync(path.join(dir, "given"));
    writeFileSync(path.join(dir, "real/sub/a.gd"), "# narration\nvar a := 1\n");
    writeFileSync(path.join(dir, "real/b.gd"), "# narration\nvar b := 1\n");
    symlinkSync(path.join(dir, "real"), path.join(dir, "given/link"));
    const through = runIn(dir, ["--dry-run", "given/link/sub"]);
    assert.deepEqual(through.lines, [
      "real/sub/a.gd 1",
      "total given/link/sub: would delete 1 in 1 of 1 files",
    ]);
    const twice = runIn(dir, ["real", "given/link/sub", "real/sub"]);
    assert.equal(twice.code, 0);
    assert.deepEqual(twice.lines, [
      "real/b.gd 1",
      "real/sub/a.gd 1",
      "total real: deleted 2 in 2 of 2 files",
      "total given/link/sub: deleted 0 in 0 of 0 files",
      "total real/sub: deleted 0 in 0 of 0 files",
    ]);
    assert.equal(readFileSync(path.join(dir, "real/sub/a.gd"), "utf8"), "var a := 1\n");
    assert.throws(() => runIn(dir, ["given/link"]), /is a symbolic link/);
  });
});

test("the codemod touches only the kinds it judges inside the paths it is given, never through a link", () => {
  withDir((dir) => {
    mkdirSync(path.join(dir, "given"));
    mkdirSync(path.join(dir, "outside"));
    const outsideFile = path.join(dir, "outside/o.gd");
    const otherKind = path.join(dir, "given/notes.py");
    writeFileSync(outsideFile, "# outside\nvar o := 1\n");
    writeFileSync(otherKind, "# python\nx = 1\n");
    writeFileSync(path.join(dir, "given/g.gd"), "# inside\nvar g := 1\n");
    symlinkSync(outsideFile, path.join(dir, "given/linked.gd"));
    const result = runIn(dir, ["given"]);
    assert.equal(result.code, 0);
    assert.deepEqual(result.lines, ["given/g.gd 1", "total given: deleted 1 in 1 of 1 files"]);
    assert.equal(readFileSync(outsideFile, "utf8"), "# outside\nvar o := 1\n");
    assert.equal(readFileSync(otherKind, "utf8"), "# python\nx = 1\n");
    assert.throws(() => runIn(dir, ["given/linked.gd"]), /is a symbolic link/);
  });
});

test("the codemod fails when it cannot find or read its input", () => {
  withDir((dir) => {
    mkdirSync(path.join(dir, "empty"));
    mkdirSync(path.join(dir, "locked"));
    writeFileSync(path.join(dir, "locked/l.gd"), "# x\n");
    writeFileSync(path.join(dir, "readme.md"), "# x\n");
    writeFileSync(path.join(dir, "blank.gd"), "");
    assert.throws(() => collectFiles([], dir), /no paths given/);
    assert.throws(() => runIn(dir, ["missing"]), /missing does not exist/);
    assert.throws(
      () => runIn(dir, ["empty"]),
      /empty holds no \.gd, \.gdshader, \.gdshaderinc, \.mjs file/,
    );
    assert.throws(
      () => runIn(dir, ["readme.md"]),
      /readme\.md is not a \.gd, \.gdshader, \.gdshaderinc, \.mjs file/,
    );
    const blank = runIn(dir, ["blank.gd"]);
    assert.equal(blank.code, 1);
    assert.equal(blank.lines[0], "refused blank.gd: the file is empty");
    if (process.getuid?.() !== 0) {
      chmodSync(path.join(dir, "locked"), 0o000);
      try {
        assert.throws(() => runIn(dir, ["locked"]), /EACCES/);
      } finally {
        chmodSync(path.join(dir, "locked"), 0o755);
      }
    }
  });
});

test("the arguments take one mode at most and no unknown flag", () => {
  assert.deepEqual(parseArgs(["a", "b"]), { mode: "strip", roots: ["a", "b"] });
  assert.deepEqual(parseArgs(["--dry-run", "a"]), { mode: "dry-run", roots: ["a"] });
  assert.deepEqual(parseArgs(["a", "--candidates"]), { mode: "candidates", roots: ["a"] });
  assert.throws(() => parseArgs(["--dry-run", "--candidates", "a"]), /one mode at most/);
  assert.throws(() => parseArgs(["--write", "a"]), /unknown argument --write/);
});

test("the command exits 2 with a reason on bad input", () => {
  const none = spawnSync(process.execPath, [SCRIPT], { encoding: "utf8" });
  assert.equal(none.status, 2);
  assert.match(none.stderr, /strip-comments: no paths given/);
  const missing = spawnSync(process.execPath, [SCRIPT, "--dry-run", "no/such/folder"], {
    encoding: "utf8",
  });
  assert.equal(missing.status, 2);
  assert.match(missing.stderr, /no\/such\/folder does not exist/);
});
